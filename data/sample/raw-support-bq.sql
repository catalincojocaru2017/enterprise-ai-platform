-- Stand-in for the Datastream copy, so that labs 8 and 11 work without a database.
-- Same names and columns as the real copy, without its metadata column. Drop both tables before lab 10.
CREATE OR REPLACE TABLE raw_support.public_customers AS
SELECT i AS customer_id, CONCAT('Customer ', i) AS full_name, CONCAT('customer', i, '@example.com') AS email,
       ['DE','FR','RO','NL'][OFFSET(MOD(i, 4))] AS country, CURRENT_TIMESTAMP() AS updated_at
FROM UNNEST(GENERATE_ARRAY(1, 200)) AS i;

CREATE OR REPLACE TABLE raw_support.public_tickets AS
SELECT i AS ticket_id, 1 + MOD(i, 200) AS customer_id, ['KET-1','LMP-2','SPK-3',NULL][OFFSET(MOD(i, 4))] AS product_code,
       ['I was charged twice for my order.','My parcel has not arrived yet.','It stopped working after two days.',
        CONCAT('How do I reset it? Write to me at customer', i, '@example.com'),'Just wanted to say thank you.'][OFFSET(MOD(i, 5))] AS message,
       TIMESTAMP_SUB(CURRENT_TIMESTAMP(), INTERVAL MOD(i, 720) HOUR) AS created_at, CURRENT_TIMESTAMP() AS updated_at
FROM UNNEST(GENERATE_ARRAY(1, 2000)) AS i;
