# Cost control

Most of the cost of a genomics run on AWS comes from EC2 instance hours, EBS volumes attached to those instances, and S3 storage of intermediate files. The settings below address each.

| Measure | Where | Effect |
|---|---|---|
| Compute environments scale to zero (`min_vcpus = 0`) | `batch.tf` | no instance charges when no jobs are queued |
| Spot queue for tasks, `SPOT_PRICE_CAPACITY_OPTIMIZED` | `batch.tf` | Spot is typically well below On-Demand price; Nextflow retries interrupted tasks (`maxRetries`, `aws.batch.maxSpotAttempts`) |
| On-Demand only for the head job and `process_long` tasks | `nextflow/aws.config.tftpl` | avoids repeating long tasks after interruptions |
| `max_vcpus` per compute environment | `variables.tf` | caps how many instances a runaway run can start |
| `work/` expiry (`work_prefix_expiration_days`) | `s3.tf` | intermediate files are deleted automatically; `-resume` works only within this window |
| Abort incomplete multipart uploads after 7 days | `s3.tf` | removes invisible partial uploads |
| `results/` to Intelligent-Tiering after 30 days | `s3.tf` | lower storage price for results that are rarely read |
| S3 gateway endpoint | `network.tf` | no NAT data-processing charges for S3 traffic |
| CloudWatch log retention | `batch.tf` | job logs do not accumulate indefinitely |
| Monthly budget with alerts | `budget.tf` | e-mail at 80 % forecast and 100 % actual spend |
| Cost allocation tags (`Project`, plus `tags`) | `versions.tf` | activate them in the Billing console to split costs by project |

Practical points:

- Keep data, compute and the bucket in one region; cross-region transfer is charged.
- Set `process.resourceLimits` and per-process resources in the pipeline so jobs request what they use; Batch packs jobs onto instances by requested vCPU and memory.
- Pre-build large indexes (BWA-MEM2, VEP cache) once and reuse them from S3.
- Delete `work/` manually after a project ends if you set a long expiry: `aws s3 rm --recursive s3://<bucket>/work/`.
- `terraform destroy` removes the compute environments, queues, roles and VPC. The bucket is kept unless it is empty or `force_destroy_bucket = true`.
