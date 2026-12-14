USE SCHEMA SCD_DEMO.SCD2;
-- All defect queries should return no rows, once the task graph is caught up.
SELECT customer_id, COUNT(*) FROM customer GROUP BY 1 HAVING COUNT(*) > 1;
SELECT customer_id, COUNT(*) FROM customer_history WHERE is_current GROUP BY 1 HAVING COUNT(*) > 1;
SELECT * FROM customer_history WHERE (is_current AND end_time IS NOT NULL)
 OR (NOT is_current AND (end_time IS NULL OR end_time <= start_time));
SELECT customer_id, start_time, end_time FROM (
 SELECT *, LEAD(start_time) OVER (PARTITION BY customer_id ORDER BY start_time) AS next_start FROM customer_history
) WHERE next_start IS NOT NULL AND (end_time IS NULL OR end_time > next_start);
SELECT COALESCE(c.customer_id,h.customer_id) AS customer_id
FROM customer c FULL JOIN (SELECT * FROM customer_history WHERE is_current) h ON c.customer_id=h.customer_id
WHERE c.customer_id IS NULL OR h.customer_id IS NULL OR c.first_name IS DISTINCT FROM h.first_name OR c.last_name IS DISTINCT FROM h.last_name OR c.email IS DISTINCT FROM h.email OR c.street IS DISTINCT FROM h.street OR c.city IS DISTINCT FROM h.city OR c.state IS DISTINCT FROM h.state OR c.country IS DISTINCT FROM h.country;
-- Identical version numbers must represent identical payloads (source contract).
SELECT customer_id, source_version FROM customer_raw GROUP BY 1,2
 HAVING COUNT(DISTINCT HASH(first_name, last_name, email, street, city, state, country)) > 1;
-- Operational visibility (not defect queries).
SHOW STREAMS;
SHOW TASKS;
SELECT SYSTEM$PIPE_STATUS('SCD_DEMO.SCD2.CUSTOMER_S3_PIPE');
SELECT * FROM TABLE(INFORMATION_SCHEMA.TASK_HISTORY()) ORDER BY SCHEDULED_TIME DESC LIMIT 20;
SELECT * FROM customer_history WHERE customer_id=3 ORDER BY start_time;
