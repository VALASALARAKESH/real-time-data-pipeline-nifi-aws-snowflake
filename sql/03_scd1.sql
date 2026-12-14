USE SCHEMA SCD_DEMO.SCD2;
-- Single writer. Leave nondeterministic MERGE protection enabled.
-- Drain pending SCD2 changes before advancing current state again.
CREATE OR REPLACE PROCEDURE apply_customer_current()
RETURNS VARCHAR LANGUAGE SQL EXECUTE AS OWNER AS
$$
BEGIN
    IF (SYSTEM$STREAM_HAS_DATA('SCD_DEMO.SCD2.CUSTOMER_TABLE_CHANGES')) THEN
        RETURN 'History pending; child task will drain it';
    END IF;
    MERGE INTO customer c USING (
        SELECT customer_id, first_name, last_name, email, street, city, state, country, source_version
        FROM customer_raw_changes
        QUALIFY ROW_NUMBER() OVER (PARTITION BY customer_id ORDER BY source_version DESC, source_file DESC, source_row DESC) = 1
    ) r ON c.customer_id = r.customer_id
    WHEN MATCHED AND r.source_version > c.source_version THEN UPDATE SET
        c.first_name = r.first_name, c.last_name = r.last_name, c.email = r.email, c.street = r.street, c.city = r.city, c.state = r.state, c.country = r.country,
        c.source_version = r.source_version, c.update_timestamp = CURRENT_TIMESTAMP()::TIMESTAMP_NTZ
    WHEN NOT MATCHED THEN INSERT (customer_id, first_name, last_name, email, street, city, state, country, source_version, update_timestamp)
      VALUES (r.customer_id, r.first_name, r.last_name, r.email, r.street, r.city, r.state, r.country, r.source_version, CURRENT_TIMESTAMP()::TIMESTAMP_NTZ);
    RETURN 'Current state applied';
END;
$$;
