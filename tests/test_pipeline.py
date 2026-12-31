"""Streaming rules and pipeline. Skipped when apache-beam is not installed: pip install -r data/streaming/requirements.txt"""
import json
import pathlib
import sys
import unittest
from datetime import datetime, timezone

ROOT = pathlib.Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "data/streaming"))
try:
    import apache_beam as beam
    import ticket_events as te
    from apache_beam.testing.test_pipeline import TestPipeline
    from apache_beam.testing.util import assert_that, equal_to
except ImportError:
    beam = None

GOOD = {"event_id": "a", "event_type": "replied", "ticket_id": 7, "event_time": "2026-12-01T10:00:00+02:00"}


@unittest.skipUnless(beam, "apache-beam is not installed")
class Pipeline(unittest.TestCase):
    def reject(self, **change):
        with self.assertRaises(te.Rejected) as e:
            te.parse(json.dumps({**GOOD, **change}).encode(), now=datetime(2026, 12, 2, tzinfo=timezone.utc))
        return str(e.exception)

    def test_time_becomes_utc(self):
        self.assertEqual(te.parse(json.dumps(GOOD).encode())["event_time"], "2026-12-01T08:00:00+00:00")

    def test_reasons(self):
        self.assertEqual(self.reject(event_id=""), "missing event_id")
        self.assertEqual(self.reject(ticket_id=True), "ticket_id is not a whole number")
        self.assertEqual(self.reject(event_time="2027-01-01T00:00:00+00:00"), "event_time is in the future")
        self.assertEqual(self.reject(event_time="2026-12-01T10:00:00"), "event_time has no time zone")

    def test_duplicates_and_rejects_are_separated(self):
        raw = [json.dumps(GOOD).encode()] * 2 + [b"\xff\xfe", json.dumps({**GOOD, "event_id": "b"}).encode()]
        with TestPipeline() as p:
            good, bad = te.build(p | beam.Create(raw))
            assert_that(good | beam.Map(lambda r: r["event_id"]), equal_to(["a", "b"]), "good")
            assert_that(bad | beam.Map(lambda r: r["reason"]), equal_to(["not valid JSON"]), "bad")


if __name__ == "__main__":
    unittest.main()
