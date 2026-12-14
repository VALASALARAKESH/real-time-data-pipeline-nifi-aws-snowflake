USE SCHEMA SCD_DEMO.SCD2;
-- Provision COMPUTE_WH or replace the name; grant task owner EXECUTE TASK and warehouse USAGE.
-- New deployment only. Suspend the root and wait for running executions before changing graph.
CREATE TASK IF NOT EXISTS tsk_scd_raw WAREHOUSE = COMPUTE_WH SCHEDULE = '1 MINUTE'
  ERROR_ON_NONDETERMINISTIC_MERGE = TRUE
  AS CALL apply_customer_current();
CREATE TASK IF NOT EXISTS tsk_scd_hist WAREHOUSE = COMPUTE_WH
  AFTER tsk_scd_raw WHEN SYSTEM$STREAM_HAS_DATA('SCD_DEMO.SCD2.CUSTOMER_TABLE_CHANGES')
  AS CALL apply_customer_history();
ALTER TASK tsk_scd_hist RESUME;
ALTER TASK tsk_scd_raw RESUME;
-- To stop: ALTER TASK tsk_scd_raw SUSPEND; then wait for active runs; suspend child.
