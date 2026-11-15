# Permissions and security

## Roles and policies

| Principal | Can do | Cannot do |
|---|---|---|
| Batch instance role | pull images and run ECS tasks (AWS managed `AmazonEC2ContainerServiceforEC2Role`); read/write objects in the work bucket; read objects in `input_bucket_arns` | write to input buckets; access any other bucket; manage IAM or Batch |
| Head-job role / launcher policy | submit, describe, cancel and terminate Batch jobs on the two queues; register job definitions; read `/aws/batch/job` logs; the same S3 access as the instances | create or change compute environments, queues or IAM; delete the bucket |
| AWS Batch | its service-linked role (`AWSServiceRoleForBatch`), created by AWS | |

`batch:Describe*`, `batch:ListJobs` and `batch:RegisterJobDefinition` do not support resource-level permissions in IAM and are granted on `*`; `SubmitJob` is limited to the two queues of this deployment.

## Data

- The bucket blocks all public access, enforces bucket-owner object ownership, encrypts objects at rest (SSE-S3) and denies requests not using TLS.
- Instances require IMDSv2, and their root volumes are encrypted.
- With the default VPC, instances have public IP addresses so they can reach container registries without a NAT gateway, but the security group allows no inbound connections and there is no SSH key. Use `enable_ssm = true` for shell access through Session Manager. To keep instances off the internet, pass private subnets with a NAT gateway (`vpc_id`, `subnet_ids`); add interface endpoints for ECR, ECS and CloudWatch Logs if there is no NAT.
- Human data: confirm that the region, retention and access settings meet your data-protection obligations before uploading identifiable data.

## Credentials

Nothing in this repository contains credentials. Terraform and the scripts use the standard AWS credential chain (`AWS_PROFILE`, IAM Identity Center/SSO sessions, or an instance role). Do not commit `terraform.tfvars`, state files or `aws.config` files with account-specific values; `.gitignore` excludes them.
