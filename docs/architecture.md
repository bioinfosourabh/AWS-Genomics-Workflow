# Architecture

```mermaid
flowchart LR
    U[User / CI<br/>launcher IAM policy] -->|nextflow run| H[Nextflow head process<br/>workstation, EC2 or Batch job]
    H -->|SubmitJob| QS[Job queue: spot]
    H -->|SubmitJob| QO[Job queue: on-demand]
    QS --> CS[Compute environment<br/>Spot, 0..N vCPU]
    QO --> CO[Compute environment<br/>On-Demand, 0..M vCPU]
    CS --> I[EC2 instances<br/>ECS-optimised AL2023<br/>launch template: gp3 root, AWS CLI]
    CO --> I
    I <-->|work files, results| S3[(S3 bucket<br/>work/ expires<br/>results/ kept)]
    I -->|read only| R[(Input and reference buckets)]
    I --> L[CloudWatch Logs<br/>/aws/batch/job]
```

| Component | Terraform file | Notes |
|---|---|---|
| VPC, public subnets, IGW, S3 gateway endpoint | `network.tf` | created only if `vpc_id` is empty; security group has no inbound rules |
| S3 bucket | `s3.tf` | private, SSE-S3, TLS-only policy, lifecycle rules for `work/`, incomplete uploads and `results/` |
| IAM | `iam.tf` | instance role, head-job role, launcher policy |
| Launch template | `launch_template.tf` | gp3 root volume size and throughput, IMDSv2 required, AWS CLI v2 in `/opt/aws-cli` |
| Batch | `batch.tf` | Spot and On-Demand compute environments (scale to zero), two queues, head-job definition, log retention |
| Budget | `budget.tf` | optional monthly budget with e-mail alerts |

## How Nextflow uses it

- `workDir` is `s3://<bucket>/work`. Each task's inputs are copied from S3 to the instance's root volume by the AWS CLI that Nextflow mounts from `/opt/aws-cli` (`aws.batch.cliPath`), and outputs are copied back.
- Tasks go to the Spot queue; processes labelled `process_long` go to the On-Demand queue (see `nextflow/aws.config.tftpl`).
- An alternative to the AWS CLI on the host is Fusion with Wave (`fusion.enabled = true`, `wave.enabled = true`), which streams S3 data into the container; it needs the Wave service and is not configured here.
