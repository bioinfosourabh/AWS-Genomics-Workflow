# aws-genomics-workflow

[![CI](https://github.com/bioinfosourabh/aws-genomics-workflow/actions/workflows/ci.yml/badge.svg)](https://github.com/bioinfosourabh/aws-genomics-workflow/actions/workflows/ci.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)

Infrastructure and launch scripts for running Nextflow genomics pipelines on AWS Batch. Terraform creates the S3 work bucket, AWS Batch compute environments (Spot and On-Demand, both scaling to zero), job queues, least-privilege IAM roles and a launch template with a larger EBS volume. A generated Nextflow config connects any pipeline to these resources.

The worked example runs [ngs-automation-nextflow](https://github.com/bioinfosourabh/ngs-automation-nextflow) on FASTQ files in S3; the same setup works for [mito-variant-calling](https://github.com/bioinfosourabh/mito-variant-calling), [cnv-controlfreec-batch](https://github.com/bioinfosourabh/cnv-controlfreec-batch) and nf-core pipelines.

## Overview

```mermaid
flowchart LR
    U[nextflow run<br/>launch_pipeline.sh] --> QS[Batch queue: spot]
    U --> QO[Batch queue: on-demand]
    QS --> CS[Spot compute environment<br/>0..256 vCPU]
    QO --> CO[On-Demand compute environment<br/>0..64 vCPU]
    CS --> I[EC2 instances<br/>gp3 root volume, AWS CLI]
    CO --> I
    I <--> S3[(S3: work/ and results/)]
    I --> R[(input and reference buckets, read only)]
```

More detail in [docs/architecture.md](docs/architecture.md).

## Repository layout

```
terraform/            VPC (optional), S3, IAM, launch template, Batch, budget
nextflow/             aws.config.tftpl, rendered by terraform into aws.config
scripts/
  launch_pipeline.sh  run a pipeline with the head process on this machine
  submit_head_job.sh  run the head process itself as a Batch job
  stage_references.sh check / copy the GRCh38 GATK bundle from s3://broad-references
examples/ngs-automation-nextflow/   sample sheet, params file and walkthrough
docs/                 architecture, permissions, cost control
```

## Quick start

Requirements: Terraform >= 1.5 (or OpenTofu), AWS CLI v2, Nextflow >= 24.10, Java 17+, and AWS credentials for an account where you can create IAM roles.

```bash
export AWS_PROFILE=my-profile                       # or: aws sso login

cd terraform
cp terraform.tfvars.example terraform.tfvars        # edit region, buckets, limits, budget
terraform init
terraform apply
terraform output -raw nextflow_config > ../nextflow/aws.config
cd ..

# attach the launcher policy to the people or roles who will run pipelines
terraform -chdir=terraform output launcher_policy_arn

scripts/launch_pipeline.sh -p bioinfosourabh/ngs-automation-nextflow -r 1.0.0 \
    -n test_run -- -profile test
```

The last command runs the pipeline's bundled test data on Batch and writes results to `s3://<bucket>/results/test_run/`.

For a full analysis on S3 inputs, follow [examples/ngs-automation-nextflow](examples/ngs-automation-nextflow/README.md).

## Main settings

| Variable | Default | Description |
|---|---|---|
| `region` | `eu-west-2` | AWS region; keep data and compute in the same region |
| `vpc_id`, `subnet_ids` | create a VPC | use existing subnets (with NAT or IGW, and S3 access) |
| `instance_types` | `c6i, m6i, r6i, c5, m5, r5` | instance families Batch may use |
| `spot_max_vcpus`, `ondemand_max_vcpus` | 256, 64 | upper limits on running capacity |
| `root_volume_size_gb` | 200 | gp3 root volume per instance (images and task scratch) |
| `input_bucket_arns` | `broad-references` | buckets that jobs may read |
| `work_prefix_expiration_days` | 14 | lifetime of Nextflow work files |
| `monthly_budget_usd`, `budget_alert_emails` | off | AWS Budgets alerts |
| `enable_ssm` | false | Session Manager access to instances |

All variables are in [terraform/variables.tf](terraform/variables.tf).

## Cost control and permissions

- Compute scales to zero; tasks run on Spot with automatic retries; work files expire; an optional monthly budget sends alerts. See [docs/cost-control.md](docs/cost-control.md).
- Instances can read only the listed input buckets and read/write only the work bucket; the launcher policy can submit jobs only to the two queues created here. See [docs/security.md](docs/security.md).
- No credentials are stored in the repository; the AWS credential chain is used throughout.

## Validation

- `terraform fmt -check` and `terraform validate` run in CI. Locally, the configuration was validated with OpenTofu 1.10.7 and the AWS provider 6.20.0 (`tofu validate`).
- The Nextflow config template is rendered with `templatefile` and parsed with `nextflow config` in CI.
- `shellcheck` passes for all scripts.
- The configuration has not been applied in a live AWS account as part of this repository's CI; `terraform plan` needs credentials. Review the plan before applying, especially IAM changes.

## Limitations

- One region and one work bucket per deployment; create a second deployment (different `name`) for another region.
- Instances install the AWS CLI at boot from `awscli.amazonaws.com`, which needs outbound internet access. For isolated subnets, build a custom AMI with the CLI in `/opt/aws-cli` and set `image_id_override` in `batch.tf`.
- GPU instances and Fusion/Wave are not configured.
- The budget covers the whole account unless you add cost filters for the `Project` tag.

## License

MIT, see [LICENSE](LICENSE).

## Author

Sourabh Kumar · bioinfosourabh@gmail.com · https://bioinfosourabh.netlify.app · ORCID https://orcid.org/0009-0009-5840-9830
