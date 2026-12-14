# Real-Time Data Pipeline with Apache NiFi, AWS & Snowflake

An end-to-end, near-real-time customer-data engineering project demonstrating file ingestion, incremental change capture, SCD Type 1 current state and SCD Type 2 history. The supplied course implementation uses Python Faker, JupyterLab, Docker on EC2, NiFi, S3, Snowpipe, Snowflake Streams and Tasks. This repository includes sanitized reference files and an adapted, safer demo implementation; cloud execution has not been verified.

## Architecture

![Original architecture](assets/architecture.png)

The original diagram abstracts the two Snowflake targets. The refined data flow below identifies them and includes the extra raw stream used to avoid truncation races.

```mermaid
flowchart LR
  A[Python Faker] --> B[NiFi on EC2 Docker]
  B --> C[(S3 immutable CSV)]
  C --> D[Snowpipe auto-ingest]
  D --> E[(customer_raw)]
  E --> F[Append-only raw stream]
  F --> G[Task 1: MERGE]
  G --> H[(customer SCD1)]
  H --> I[Standard stream]
  I --> J[Task 2: history MERGE]
  J --> K[(customer_history SCD2)]
  G -. task dependency .-> J
```

## Business problem

Customer addresses, names and other attributes change over time. Operational reporting needs the latest known record; historical analysis needs the versions observed during processing. Overwriting every row loses history, whereas appending every incoming file without a business key creates duplicates. The two-table design addresses both requirements.

## Technology stack and data lifecycle

| Stage | Technology | Responsibility |
|---|---|---|
| Generation | Python Faker / optional JupyterLab | Synthetic customer records, controlled updates |
| Hosting | AWS EC2 / Docker Compose | NiFi runtime; original reference also uses ZooKeeper |
| Ingestion | Apache NiFi | List files, fetch, upload, retries, provenance |
| Storage | Amazon S3 | Immutable raw CSV archive |
| Loading | Snowpipe | S3 event notification triggers file loads |
| Incremental processing | Snowflake Streams | Capture append-only raw records and net changes to current state |
| Transformation | Snowflake SQL MERGE / procedures | SCD1 and SCD2 |
| Orchestration | Snowflake Tasks | One-minute scheduled root and dependent child |
| Serving | Snowflake tables | Latest customer and historical version queries |
| Security | IAM, RBAC, encryption | Restricted access, protected credentials |

## Data contract and model

The original CSV has eight fields: customer_id, first_name, last_name, email, street, city, state, country. The adapted CSV adds `source_version`, a positive monotonically increasing integer per customer. The same customer/version must always represent the same payload. The generator uses stable identities across versions and changes a subset of cities. It generates 10,000 records by default, not a measured throughput target. Source file and row metadata provide traceability.

| Table | Grain | Notes |
|---|---|---|
| customer_raw | One landed source record | Append-only; retains duplicates for audit |
| customer | One current record per customer_id | Latest accepted version; reject older versions by merge predicate |
| customer_history | One observed customer attribute version per validity interval | Half-open processing-time interval [start_time,end_time); NULL end denotes current |

Snowflake standard table primary/unique constraints are generally informational; use single writer, data checks, and appropriate permissions. This demo assumes trusted source versions, no concurrent direct edits, and a clean starting schema. The source version conflict check is diagnostic, not an automated quarantine; for production fail closed on conflicting events before applying them, and keep a durable event ledger. The SQL selects the latest version per batch; a lower version arriving later is ignored. Multiple updates for the same customer in a single batch are intentionally coalesced. Raw records remain available for full audit/reconstruction. A standard stream exposes net table changes between offsets rather than every intermediate change.

## SCD Type 1 — latest customer state

Task 1 consumes `customer_raw_changes` with a MERGE. It inserts new customer IDs, updates existing customers only when the source version increases, and does not truncate staging. Repeated deliveries of the same source version or older versions do not overwrite newer state. The raw stream advances when the DML commits; reads alone do not consume it. Task 1 checks whether current-state history is pending before applying a new batch. The scheduled root remains unconditional so a failed child can be retried on a subsequent run even without new raw records.

## SCD Type 2 — observed history

Task 2 follows Task 1 and reads the standard stream. Snowflake represents updates as DELETE/INSERT pairs with METADATA$ISUPDATE. Use the INSERT after-image for updates, and genuine DELETE records for closing history. The procedure generates CLOSE and OPEN actions and performs one atomic MERGE, comparing attributes with null-safe IS DISTINCT FROM. Unchanged attributes with newer source versions do not create redundant history. The history source_version reflects the version that opened the interval, not necessarily the latest no-op version.

Example (illustrative processing timestamps):

| Table | Customer | City | Start | End | Current |
|---|---|---|---|---|---|
| customer | 3 | Denver | — | — | Latest |
| customer_history | 3 | Austin | 10:00 | 10:02 | false |
| customer_history | 3 | Denver | 10:02 | NULL | true |

The input pipeline supports upserts, not source delete events. A controlled genuine DELETE from customer can be reflected in history; do not manually modify the demo while tasks are active. A production delete contract needs tombstones and retained version high-water marks to prevent old events resurrecting deleted customers. A production event-level SCD2 system should use immutable source events with effective timestamps and sequence numbers, rather than rely solely on current-table net deltas.

## Run locally

Requires Python 3.10+; Docker and cloud access are needed only for the full integration. From the repo root:

```bash
python -m venv .venv
source .venv/bin/activate
pip install -r requirements.txt
python -m unittest discover -s tests -v
python src/generate_customers.py --count 10 --version 1
```

After the first file is successfully loaded and both tasks finish, generate version 2 with the same command and `--version 2`. To demonstrate a real SCD2 transition, wait for the first task graph to complete before sending the second file. The original eight-column notebook is kept as a reference and is not compatible with the adapted nine-column pipe without modification.

## Deploy to AWS and Snowflake

1. Follow [NiFi and AWS setup](docs/nifi-setup.md). Configure NiFi processors manually; no exported flow was provided. Generate files on EC2 in the shared workspace or transfer them atomically. Keep original files until verified and use S3 immutable keys.
2. In an isolated Snowflake environment, run `sql/01_tables.sql`. The scripts target SCD_DEMO.SCD2. Do not reuse an existing incompatible schema; these are new-demo scripts, not production migrations.
3. Replace IAM and bucket placeholders in `sql/02_snowpipe.sql`. Create an AWS role for Snowflake S3 reads. Use `DESC INTEGRATION` and configure trust using Snowflake's IAM principal and external ID; grant the deployment role necessary integration/stage/pipe privileges. Create the stage and pipe only after trust is configured. Configure S3 ObjectCreated notifications using SHOW PIPES notification_channel; use the correct prefix and avoid overlapping notification rules. Test loading and inspect COPY_HISTORY for failures. Existing files require a controlled backfill rather than relying on a new-object notification.
4. Run `sql/03_scd1.sql` and `sql/04_scd2.sql` under the intended task owner. Grant USAGE and required object permissions, warehouse USAGE and account EXECUTE TASK. Provision COMPUTE_WH or change the name. Use UTC sessions/reporting and restrict direct edits.
5. Run `sql/05_tasks.sql` to enable the graph. Verify the root and child using task history. Run `sql/06_validation.sql` after each completed batch.
6. To test manually, suspend the root, wait for active graph runs to finish, then invoke procedures in sequence. Restore the graph only after validating results. Avoid re-creating streams/tables or truncating raw records during normal operation; doing so can invalidate offsets or destroy history.

## Reliability, latency and operations

File-based ingestion is near-real-time rather than per-event streaming. End-to-end latency includes generator cadence, NiFi polling/upload, S3 notification, Snowpipe queue/load, root scheduling and execution, and child task runtime. The reference suggests around two minutes, but no hard latency SLA is demonstrated. Instrument ingest-to-current and ingest-to-history separately, plus backlog size, stream STALE_AFTER, task failures, file load errors, duplicates, missing keys and history overlap.

Use persistent NiFi repositories and bounded retry queues; retry same object with identical content only. Snowpipe file load metadata is not a permanent business idempotency guarantee. The version-based merge protects current state on replay under the stated source contract. Investigate conflicting source versions and invalid files; replay from raw S3 using a controlled new staging path and validation. If a stream becomes stale, reconstruct from retained raw records and known checkpoints rather than blindly replacing it. Recovery of every intermediate history version requires source event history and an event-level design.

SCD2 is intended to process each current-state batch before the next one; the root guard and task dependency reduce lag-related coalescing but are not a substitute for a production event ledger or full recovery plan. Disable scheduled tasks before changing the graph. Keep the history boundary timestamp consistent inside each merge. For production consider explicit event sequence, stronger conflicting-version enforcement, workload-specific retention, separate quarantine, automated deployment, and integration tests.

## Security and cost

Do not expose NiFi/JupyterLab to public networks, grant broad IAM privileges, embed cloud credentials, or use legacy unauthenticated cluster settings. The active compose file is a standalone HTTPS demo with loopback binding and user-supplied secrets/image tag; it has not been run. Review image-specific options, persistence and certificates. Use private S3, encrypted EBS/S3, scoped IAM roles, Snowflake RBAC, and restricted customer attribute access. Use only synthetic personal data. Suspend the root task and then child after active executions complete, pause the pipe if needed, and stop EC2 when finished. Warehouses and Snowpipe consume credits; monitor actual spend. Do not delete raw data without a retention policy.

## What changed from the reference?

- Added explicit versioned source contract and append-only raw stream instead of MERGE plus TRUNCATE.
- Kept nondeterministic MERGE protection; select one deterministic row per customer and diagnose conflicting versions.
- Used null-safe comparisons and a dependent history task rather than independent schedules.
- Replaced static AWS credentials with storage integration placeholders; removed example public endpoints and hardcoded sensitive key from reference files.
- Retained original architecture and notebook as references; replaced legacy cluster compose with a configurable standalone HTTPS demo.
- Added local tests, validation SQL and a deployment guide. These improvements are proposed code, not proof of live production behavior.

## Validation and limitations

See [validation report](docs/validation.md). Local Python tests demonstrate synthetic generation and reference SCD semantics, not Snowflake SQL, NiFi, Docker, IAM, or Snowpipe integration. No real customer data or cloud resources were created. The historical source scripts are not intended to be run directly.

## Attribution and references

Learning project based on the supplied walkthrough **Real-Time Streaming with Apache NiFi & Snowflake** (Kevin Lin, Abdullah Khan, Manoj Pal, as credited in the supplied material). Original diagram and sanitized reference scripts were supplied with the project. Confirm permission to redistribute them before making this repository public; no license is asserted over third-party material.

- [Snowpipe auto-ingest on S3](https://docs.snowflake.com/en/user-guide/data-load-snowpipe-auto-s3)
- [Snowflake Streams](https://docs.snowflake.com/en/user-guide/streams-intro)
- [Snowflake task graphs](https://docs.snowflake.com/en/user-guide/tasks-graphs)
- [Apache NiFi PutS3Object](https://nifi.apache.org/components/org.apache.nifi.processors.aws.s3.PutS3Object/)

**Project status:** local demo source and architecture documentation; live deployment not verified.
