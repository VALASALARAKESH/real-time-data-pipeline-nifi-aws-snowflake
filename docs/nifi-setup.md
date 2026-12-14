# NiFi and AWS setup

1. Choose a supported official Apache NiFi image (pin reviewed tag/digest), an EC2 host sized for workload, and encrypted EBS. The reference walkthrough uses t2.xlarge and 32 GB; these are demo assumptions, not production sizing. Install Docker Engine and Compose v2 from the supported distribution instructions. Copy `.env.example` to `.env`, replace all placeholders. Do not open the NiFi port to the internet. Set permissions on workspace so the container can read the generated files. Start `docker compose up -d`.
2. Use AWS Systems Manager port forwarding or SSH forwarding (`ssh -L 8443:127.0.0.1:8443 ec2-user@YOUR_HOST`), then access `https://localhost:8443/nifi`. Trust the local demo certificate only after verifying it. Use managed TLS for production. JupyterLab is optional: run the reference notebook locally or use the CLI generator. ZooKeeper is not needed for the standalone demo; the historical compose file is provided only for comparison.
3. Create a private S3 bucket, block public access, enable encryption and versioning, set retention/lifecycle. Assign EC2 an IAM instance role allowing the required S3 PutObject and multipart operations only in `stream_data/` (plus KMS grants if using SSE-KMS). Configure NiFi's AWS credentials provider to use the default chain/instance profile. Verify container access to IMDSv2; prefer an approved credential mechanism over long-lived keys. No credentials in flow exports.
4. Configure the NiFi processors manually (no exported flow was supplied):

| Processor | Configuration |
|---|---|
| ListFile | Input directory `/opt/workspace/FakeDataset`, file filter `.*\.csv`, persistent listing state, nonrecursive |
| FetchFile | File to fetch from listing attributes; keep original file until verified |
| PutS3Object | Bucket and region from deployment; object key `stream_data/${filename}`; AWS credentials provider; content type `text/csv` |
| Success | Auto-terminate only after S3 upload success; use provenance and archive source independently |
| Failure | Bounded retries with backoff, then persistent failure queue/alert; retain source files |

Processor settings depend on NiFi release. Configure queue backpressure by object count/size and verify persistent repositories, restart recovery, and retry behavior. Use unique immutable filenames; never rewrite an S3 key with different content. Limit provenance retention because payloads contain customer attributes. Verify a test file lands before enabling scheduled generation.

5. Use the Snowflake storage integration guide in the README to configure a separate read role and S3 notification for the pipe. Ensure both IAM roles have only necessary access. Use Snowflake task history for transformation monitoring; CloudWatch is optional for EC2/S3, not an automatically integrated Snowflake monitor.

Reference links: https://nifi.apache.org/components/org.apache.nifi.processors.standard.ListFile/ ; https://nifi.apache.org/components/org.apache.nifi.processors.aws.s3.PutS3Object/ .
