"""Run the compiled Dataform SQL on DuckDB, with a few hand-made rows, and compare the result with the contract.

  npx @dataform/cli@3.4.0 compile data/dataform --json > out/dataform.json
  python -m unittest tests.test_sql        (needs duckdb and sqlglot; skipped without them)

DuckDB is not BigQuery. This finds wrong logic and missing columns in seconds; the dev project finds the rest.
"""
import json
import pathlib
import sys
import unittest

ROOT = pathlib.Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT))
COMPILED = ROOT / "out/dataform.json"
try:
    import duckdb
    import sqlglot

    from platformctl import contracts
except ImportError:
    duckdb = None

ORDER = ["stg_tickets", "stg_customers", "stg_ticket_events", "ticket_facts", "daily_volume"]
SEED = """
CREATE SCHEMA raw_support; CREATE SCHEMA raw_events; CREATE SCHEMA raw_files; CREATE SCHEMA enriched; CREATE SCHEMA staging; CREATE SCHEMA dp_support_insights;
CREATE TABLE raw_support.public_customers AS SELECT * FROM (VALUES (1,'Ann','ann@example.com','ro'),(2,'Bob','bob@example.com','DE')) t(customer_id, full_name, email, country);
CREATE TABLE raw_support.public_tickets AS SELECT * FROM (VALUES
  (10,1,'KET-1','Mail me at ann@example.com or +40 721 000 111', TIMESTAMPTZ '2026-12-01 08:00:00+00'),
  (11,2,'',     'charged twice',                                 TIMESTAMPTZ '2026-12-01 09:00:00+00'),
  (12,2,'LMP-2','broken',                                        TIMESTAMPTZ '2026-12-02 09:00:00+00')) t(ticket_id, customer_id, product_code, message, created_at);
CREATE TABLE raw_events.ticket_events AS SELECT *, event_time AS ingested_at FROM (VALUES
  ('a','replied', 10, TIMESTAMPTZ '2026-12-01 09:30:00+00','email'),
  ('a','replied', 10, TIMESTAMPTZ '2026-12-01 09:30:00+00','email'),
  ('b','solved',  10, TIMESTAMPTZ '2026-12-01 10:00:00+00','email'),
  ('c','reopened',10, TIMESTAMPTZ '2026-12-01 11:00:00+00','email'),
  ('d','replied', 12, TIMESTAMPTZ '2026-12-01 09:00:00+00','chat')) t(event_id, event_type, ticket_id, event_time, channel);
CREATE TABLE raw_files.products AS SELECT * FROM (VALUES ('KET-1','Kettle One','kitchen'),('LMP-2','Desk Lamp','home')) t(product_code, product_name, category);
CREATE TABLE enriched.ticket_topics AS SELECT 11 AS ticket_id, 'billing' AS topic;
"""


@unittest.skipUnless(duckdb and COMPILED.exists(), "needs duckdb, sqlglot and out/dataform.json")
class Sql(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.db = duckdb.connect()
        cls.db.execute(SEED)
        graph = json.loads(COMPILED.read_text("utf-8"))
        tables = {t["target"]["name"]: t for t in graph["tables"]}
        assert set(tables) == set(ORDER), f"add new models to ORDER: {set(tables) ^ set(ORDER)}"
        for name in ORDER:
            tree = sqlglot.parse_one(tables[name]["query"], read="bigquery")
            for ref in tree.find_all(sqlglot.exp.Table):
                ref.set("catalog", None)
            cls.db.execute(f'CREATE TABLE {tables[name]["target"]["schema"]}.{name} AS {tree.sql(dialect="duckdb")}')

    def rows(self, sql):
        return self.db.execute(sql).fetchall()

    def test_personal_data_is_gone(self):
        text = self.rows("SELECT message_redacted FROM staging.stg_tickets WHERE ticket_id = 10")[0][0]
        self.assertEqual(text, "Mail me at [email] or [number]")

    def test_duplicate_events_count_once(self):
        self.assertEqual(self.rows("SELECT COUNT(*) FROM staging.stg_ticket_events")[0][0], 4)

    def test_ticket_facts(self):
        got = self.rows("SELECT ticket_id, country, product_name, status, hours_to_first_reply, reopened, topic FROM dp_support_insights.ticket_facts ORDER BY 1")
        self.assertEqual(got, [
            (10, "RO", "Kettle One", "open", 1.5, True, None),
            (11, "DE", None, "open", None, False, "billing"),
            (12, "DE", "Desk Lamp", "pending", None, False, None),      # reply before creation: clock error, so no waiting time
        ])

    def test_columns_match_the_contract(self):
        c = contracts.load((ROOT / "data-products/support-insights.yaml").read_text("utf-8"))
        for t in c["tables"]:
            live = [r[0] for r in self.rows(f"SELECT column_name FROM information_schema.columns WHERE table_name = '{t['name']}'")]
            self.assertEqual(sorted(live), sorted(x["name"] for x in t["columns"]), t["name"])


if __name__ == "__main__":
    unittest.main()
