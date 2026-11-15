variable "name" {
  description = "Prefix for all resource names."
  type        = string
  default     = "genomics"

  validation {
    condition     = can(regex("^[a-z][a-z0-9-]{1,30}$", var.name))
    error_message = "name must be 2-31 characters: lower-case letters, digits and hyphens, starting with a letter."
  }
}

variable "region" {
  description = "AWS region."
  type        = string
  default     = "eu-west-2"
}

variable "tags" {
  description = "Extra tags for all resources (e.g. CostCentre, Owner)."
  type        = map(string)
  default     = {}
}

# ----------------------------------------------------------------- network

variable "vpc_id" {
  description = "Existing VPC to use. Leave empty to create a small VPC with public subnets."
  type        = string
  default     = ""
}

variable "subnet_ids" {
  description = "Existing subnets for Batch instances (required when vpc_id is set). They need a route to the internet (NAT or IGW) and to S3."
  type        = list(string)
  default     = []
}

variable "vpc_cidr" {
  description = "CIDR block of the VPC created when vpc_id is empty."
  type        = string
  default     = "10.20.0.0/16"
}

variable "az_count" {
  description = "Number of availability zones (one public subnet each) in the created VPC."
  type        = number
  default     = 3
}

# ----------------------------------------------------------------- storage

variable "bucket_name" {
  description = "Name of the S3 bucket for work files and results. Default: <name>-<account id>-<region>."
  type        = string
  default     = ""
}

variable "work_prefix_expiration_days" {
  description = "Objects under work/ (Nextflow intermediate files) are deleted after this many days. 0 disables the rule."
  type        = number
  default     = 14
}

variable "force_destroy_bucket" {
  description = "Allow terraform destroy to delete a non-empty bucket. Leave false for buckets holding results."
  type        = bool
  default     = false
}

variable "input_bucket_arns" {
  description = "Buckets that Batch jobs may read from (inputs, reference bundles). The default is the public Broad references bucket."
  type        = list(string)
  default     = ["arn:aws:s3:::broad-references"]
}

# ----------------------------------------------------------------- compute

variable "instance_types" {
  description = "EC2 instance types or families for Batch. 'optimal' lets Batch choose from C, M and R families."
  type        = list(string)
  default     = ["c6i", "m6i", "r6i", "c5", "m5", "r5"]
}

variable "spot_max_vcpus" {
  description = "Maximum vCPUs of the Spot compute environment."
  type        = number
  default     = 256
}

variable "ondemand_max_vcpus" {
  description = "Maximum vCPUs of the On-Demand compute environment."
  type        = number
  default     = 64
}

variable "root_volume_size_gb" {
  description = "Size of the EBS root volume of each Batch instance; container images and task scratch space live here."
  type        = number
  default     = 200
}

variable "root_volume_throughput" {
  description = "gp3 throughput (MiB/s) of the root volume."
  type        = number
  default     = 250
}

variable "enable_ssm" {
  description = "Attach AmazonSSMManagedInstanceCore so instances can be inspected with Session Manager (no SSH)."
  type        = bool
  default     = false
}

variable "nextflow_image" {
  description = "Container image for the Nextflow head job."
  type        = string
  default     = "nextflow/nextflow:25.10.4"
}

# ----------------------------------------------------------------- cost control

variable "monthly_budget_usd" {
  description = "Monthly cost budget for the account in USD. 0 disables the budget."
  type        = number
  default     = 0
}

variable "budget_alert_emails" {
  description = "E-mail addresses that receive budget alerts at 80% (forecast) and 100% (actual)."
  type        = list(string)
  default     = []
}

variable "manage_batch_log_group" {
  description = "Create /aws/batch/job with a retention period. Set false if the log group already exists in the account."
  type        = bool
  default     = true
}

variable "log_retention_days" {
  description = "Retention of Batch job logs in CloudWatch."
  type        = number
  default     = 30
}
