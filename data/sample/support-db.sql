-- Source database for lab 10. Loaded with "gcloud sql import sql", because the database has no public address.
CREATE TABLE customers (
  customer_id BIGINT PRIMARY KEY,
  full_name   TEXT NOT NULL,
  email       TEXT NOT NULL,
  country     CHAR(2) NOT NULL,
  updated_at  TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE TABLE tickets (
  ticket_id    BIGINT PRIMARY KEY,
  customer_id  BIGINT NOT NULL REFERENCES customers,
  product_code TEXT,
  message      TEXT NOT NULL,
  created_at   TIMESTAMPTZ NOT NULL,
  updated_at   TIMESTAMPTZ NOT NULL DEFAULT now()
);
-- Invented people at example.com.
INSERT INTO customers (customer_id, full_name, email, country)
SELECT i, 'Customer ' || i, 'customer' || i || '@example.com', (ARRAY['DE','FR','RO','NL'])[1 + i % 4]
FROM generate_series(1, 200) i;
INSERT INTO tickets (ticket_id, customer_id, product_code, message, created_at)
SELECT i, 1 + i % 200, (ARRAY['KET-1','LMP-2','SPK-3',NULL])[1 + i % 4],
       (ARRAY['I was charged twice for my order.','My parcel has not arrived yet.','It stopped working after two days.',
              'How do I reset it? Write to me at customer' || i || '@example.com','Just wanted to say thank you.'])[1 + i % 5],
       now() - (i % 720) * interval '1 hour'
FROM generate_series(1, 2000) i;

-- What Datastream needs: a list of tables, and a bookmark in the change log.
CREATE PUBLICATION datastream FOR TABLE customers, tickets;
GRANT USAGE ON SCHEMA public TO datastream;
GRANT SELECT ON customers, tickets TO datastream;
ALTER USER datastream WITH REPLICATION;
