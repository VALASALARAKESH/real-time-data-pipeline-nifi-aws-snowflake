USE SCHEMA SCD_DEMO.SCD2;
-- A single MERGE consumes the standard stream and changes history atomically.
-- This is history of observed current-state changes, not every source event.
CREATE OR REPLACE PROCEDURE apply_customer_history()
RETURNS VARCHAR LANGUAGE SQL EXECUTE AS OWNER AS
$$
BEGIN
    MERGE INTO customer_history h USING (
      WITH delta AS (
        SELECT customer_id, first_name, last_name, email, street, city, state, country, source_version,
          METADATA$ACTION AS action, METADATA$ISUPDATE AS is_update,
          CURRENT_TIMESTAMP()::TIMESTAMP_NTZ AS boundary
        FROM customer_table_changes
        WHERE METADATA$ACTION = 'INSERT' OR (METADATA$ACTION = 'DELETE' AND NOT METADATA$ISUPDATE)
      ), changed AS (
        SELECT d.* FROM delta d LEFT JOIN customer_history h0
          ON d.customer_id = h0.customer_id AND h0.is_current
        WHERE (d.action = 'DELETE' AND h0.customer_id IS NOT NULL)
           OR (d.action = 'INSERT' AND (h0.customer_id IS NULL OR
              d.first_name IS DISTINCT FROM h0.first_name OR d.last_name IS DISTINCT FROM h0.last_name OR d.email IS DISTINCT FROM h0.email OR d.street IS DISTINCT FROM h0.street OR d.city IS DISTINCT FROM h0.city OR d.state IS DISTINCT FROM h0.state OR d.country IS DISTINCT FROM h0.country))
      ), actions AS (
        SELECT *, 'CLOSE' AS operation FROM changed
        UNION ALL
        SELECT *, 'OPEN' AS operation FROM changed WHERE action = 'INSERT'
      )
      SELECT * FROM actions
    ) d ON h.customer_id = d.customer_id AND h.is_current AND d.operation = 'CLOSE'
    WHEN MATCHED THEN UPDATE SET h.end_time = d.boundary, h.is_current = FALSE
    WHEN NOT MATCHED AND d.operation = 'OPEN' THEN INSERT
      (customer_id, first_name, last_name, email, street, city, state, country, source_version, start_time, end_time, is_current)
      VALUES (d.customer_id, d.first_name, d.last_name, d.email, d.street, d.city, d.state, d.country, d.source_version, d.boundary, NULL, TRUE);
    RETURN 'History applied';
END;
$$;
