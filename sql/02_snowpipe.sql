-- Replace both placeholders. Admin must create IAM role and configure trust after DESC INTEGRATION.
CREATE STORAGE INTEGRATION IF NOT EXISTS CUSTOMER_S3_INT
  TYPE = EXTERNAL_STAGE STORAGE_PROVIDER = 'S3' ENABLED = TRUE
  STORAGE_AWS_ROLE_ARN = 'arn:aws:iam::YOUR_ACCOUNT_ID:role/YOUR_SNOWFLAKE_READ_ROLE'
  STORAGE_ALLOWED_LOCATIONS = ('s3://YOUR_BUCKET/stream_data/');
DESC INTEGRATION CUSTOMER_S3_INT;
-- Continue only after completing AWS trust configuration and role grants.
USE SCHEMA SCD_DEMO.SCD2;
CREATE FILE FORMAT IF NOT EXISTS CUSTOMER_CSV TYPE = CSV SKIP_HEADER = 1
  FIELD_OPTIONALLY_ENCLOSED_BY = '"' EMPTY_FIELD_AS_NULL = TRUE;
CREATE STAGE IF NOT EXISTS customer_ext_stage
  URL = 's3://YOUR_BUCKET/stream_data/' STORAGE_INTEGRATION = CUSTOMER_S3_INT
  FILE_FORMAT = CUSTOMER_CSV;
CREATE PIPE IF NOT EXISTS customer_s3_pipe AUTO_INGEST = TRUE AS
  COPY INTO customer_raw (customer_id, first_name, last_name, email, street, city, state, country, source_version, source_file, source_row)
  FROM (SELECT $1::NUMBER,$2,$3,$4,$5,$6,$7,$8,$9::NUMBER,METADATA$FILENAME,METADATA$FILE_ROW_NUMBER FROM @customer_ext_stage)
  FILE_FORMAT = (FORMAT_NAME = CUSTOMER_CSV)
  ON_ERROR = 'SKIP_FILE';
SHOW PIPES;
SELECT SYSTEM$PIPE_STATUS('SCD_DEMO.SCD2.CUSTOMER_S3_PIPE');
-- Configure S3 ObjectCreated notification to the pipe's notification_channel; filter stream_data/ and .csv.
