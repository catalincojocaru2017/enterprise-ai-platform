-- Separate file: PostgreSQL refuses a slot in a transaction that has already written data.
SELECT pg_create_logical_replication_slot('datastream', 'pgoutput');
