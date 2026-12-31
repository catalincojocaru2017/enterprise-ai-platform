"""Ticket events: Pub/Sub -> check -> BigQuery. Bad events go to their own table, with the reason.

Local run, no cloud account needed:
  python data/streaming/ticket_events.py --input data/sample/ticket-events.jsonl --output out/events
"""
import argparse
import json
import logging
from datetime import datetime, timedelta, timezone

import apache_beam as beam
from apache_beam.options.pipeline_options import PipelineOptions, StandardOptions
from apache_beam.transforms.timeutil import TimeDomain
from apache_beam.transforms.userstate import ReadModifyWriteStateSpec, TimerSpec, on_timer
from apache_beam.utils.timestamp import Duration, Timestamp

EVENT_TYPES = {"created", "replied", "solved", "reopened"}
CHANNELS = {"email", "chat", "phone", None}
MAX_FUTURE = timedelta(minutes=10)


class Rejected(ValueError):
    """The event breaks the agreement with the producer."""


def parse(raw, now=None):
    """Bytes in, a row for BigQuery out. Raises Rejected with a reason a person understands."""
    now = now or datetime.now(timezone.utc)
    try:
        event = json.loads(raw)
    except (UnicodeDecodeError, json.JSONDecodeError):
        raise Rejected("not valid JSON") from None
    if not isinstance(event, dict):
        raise Rejected("not a JSON object")
    missing = [k for k in ("event_id", "event_type", "ticket_id", "event_time") if event.get(k) in (None, "")]
    if missing:
        raise Rejected("missing " + ", ".join(missing))
    if event["event_type"] not in EVENT_TYPES:
        raise Rejected("unknown event_type " + str(event["event_type"])[:40])
    if type(event["ticket_id"]) is not int:
        raise Rejected("ticket_id is not a whole number")
    if event.get("channel") not in CHANNELS:
        raise Rejected("unknown channel")
    try:
        at = datetime.fromisoformat(event["event_time"])
    except (TypeError, ValueError):
        raise Rejected("event_time is not a timestamp") from None
    if at.tzinfo is None:
        raise Rejected("event_time has no time zone")
    if at > now + MAX_FUTURE:
        raise Rejected("event_time is in the future")
    return {
        "event_id": str(event["event_id"]),
        "event_type": event["event_type"],
        "ticket_id": event["ticket_id"],
        "event_time": at.astimezone(timezone.utc).isoformat(),
        "channel": event.get("channel"),
        "ingested_at": now.isoformat(),
    }


class Check(beam.DoFn):
    REJECTED = "rejected"

    def __init__(self):
        self.good = beam.metrics.Metrics.counter("ticket_events", "accepted")
        self.bad = beam.metrics.Metrics.counter("ticket_events", "rejected")

    def process(self, raw):
        try:
            row = parse(raw)
        except Rejected as why:
            self.bad.inc()
            text = raw.decode("utf-8", "replace") if isinstance(raw, bytes) else str(raw)
            yield beam.pvalue.TaggedOutput(self.REJECTED, {
                "rejected_at": datetime.now(timezone.utc).isoformat(), "reason": str(why), "payload": text[:10_000]})
        else:
            self.good.inc()
            yield row


class KeepFirst(beam.DoFn):
    """Drop a repeated event id for ten minutes. Dataform removes the rare later copy.

    The state sits in the global window with a timer on the wall clock. With fixed windows,
    events replayed after an incident would count as late, and Beam would drop them silently.
    """
    SEEN = ReadModifyWriteStateSpec("seen", beam.coders.BooleanCoder())
    FORGET = TimerSpec("forget", TimeDomain.REAL_TIME)

    def process(self, item, seen=beam.DoFn.StateParam(SEEN), forget=beam.DoFn.TimerParam(FORGET)):
        if not seen.read():
            seen.write(True)
            forget.set(Timestamp.now() + Duration(seconds=600))
            yield item[1]

    @on_timer(FORGET)
    def expire(self, seen=beam.DoFn.StateParam(SEEN)):
        seen.clear()


def first_of_each(rows):
    return (rows
            | "KeyById" >> beam.Map(lambda r: (r["event_id"], r)).with_output_types(tuple[str, dict])
            | "FirstOnly" >> beam.ParDo(KeepFirst()))


def build(messages):
    checked = messages | "Check" >> beam.ParDo(Check()).with_outputs(Check.REJECTED, main="good")
    return first_of_each(checked.good), checked[Check.REJECTED]


def main(argv=None):
    p = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    p.add_argument("--subscription", help="projects/P/subscriptions/S")
    p.add_argument("--events", help="project:dataset.table for good events")
    p.add_argument("--rejected", help="project:dataset.table for rejected events")
    p.add_argument("--input", help="local file with one event per line, instead of --subscription")
    p.add_argument("--output", help="local path for results, with --input")
    a, rest = p.parse_known_args(argv)
    if bool(a.subscription) == bool(a.input):
        p.error("give either --subscription or --input")
    options = PipelineOptions(rest, save_main_session=True)
    options.view_as(StandardOptions).streaming = bool(a.subscription)

    with beam.Pipeline(options=options) as pipe:
        if a.input:
            good, bad = build(pipe | beam.io.ReadFromText(a.input, coder=beam.coders.BytesCoder()))
            for name, rows in (("good", good), ("rejected", bad)):
                (rows | f"Json {name}" >> beam.Map(json.dumps)
                      | f"File {name}" >> beam.io.WriteToText(f"{a.output}-{name}", shard_name_template="", file_name_suffix=".jsonl"))
            return
        good, bad = build(pipe | beam.io.ReadFromPubSub(subscription=a.subscription))
        # The tables exist already (Terraform), so the pipeline needs no right to create any.
        common = {"create_disposition": beam.io.BigQueryDisposition.CREATE_NEVER,
                  "write_disposition": beam.io.BigQueryDisposition.WRITE_APPEND,
                  "method": beam.io.WriteToBigQuery.Method.STREAMING_INSERTS}
        good | "GoodTable" >> beam.io.WriteToBigQuery(a.events, **common)
        bad | "BadTable" >> beam.io.WriteToBigQuery(a.rejected, **common)


if __name__ == "__main__":
    logging.getLogger().setLevel(logging.INFO)
    main()
