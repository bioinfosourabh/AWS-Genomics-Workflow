# Three roles, each limited to what it needs:
#   batch_instance  EC2 instances of the compute environments: ECS agent,
#                   read/write on the work bucket, read-only on input buckets
#   nextflow_head   the Nextflow head job when it runs on Batch: submit and
#                   track jobs, read their logs, read/write the work bucket
# The same "launcher" policy as the head job is exported for the IAM users or
# roles that start pipelines from a workstation or EC2 instance.
# AWS Batch itself uses its service-linked role (created by AWS on first use).

locals {
  partition   = data.aws_partition.current.partition
  account_id  = data.aws_caller_identity.current.account_id
  input_reads = [for arn in var.input_bucket_arns : "${arn}/*"]
}

# ------------------------------------------------------------ S3 access

data "aws_iam_policy_document" "s3_access" {
  statement {
    sid       = "ListBuckets"
    actions   = ["s3:ListBucket", "s3:GetBucketLocation"]
    resources = concat([aws_s3_bucket.work.arn], var.input_bucket_arns)
  }

  statement {
    sid = "ReadWriteWorkBucket"
    actions = [
      "s3:GetObject",
      "s3:PutObject",
      "s3:DeleteObject",
      "s3:AbortMultipartUpload",
      "s3:ListMultipartUploadParts",
    ]
    resources = ["${aws_s3_bucket.work.arn}/*"]
  }

  dynamic "statement" {
    for_each = length(local.input_reads) > 0 ? [1] : []
    content {
      sid       = "ReadInputBuckets"
      actions   = ["s3:GetObject"]
      resources = local.input_reads
    }
  }
}

# ------------------------------------------------------------ instance role

data "aws_iam_policy_document" "ec2_assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["ec2.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "batch_instance" {
  name               = "${var.name}-batch-instance"
  assume_role_policy = data.aws_iam_policy_document.ec2_assume.json
}

resource "aws_iam_role_policy_attachment" "batch_instance_ecs" {
  role       = aws_iam_role.batch_instance.name
  policy_arn = "arn:${local.partition}:iam::aws:policy/service-role/AmazonEC2ContainerServiceforEC2Role"
}

resource "aws_iam_role_policy_attachment" "batch_instance_ssm" {
  count      = var.enable_ssm ? 1 : 0
  role       = aws_iam_role.batch_instance.name
  policy_arn = "arn:${local.partition}:iam::aws:policy/AmazonSSMManagedInstanceCore"
}

resource "aws_iam_role_policy" "batch_instance_s3" {
  name   = "s3-access"
  role   = aws_iam_role.batch_instance.id
  policy = data.aws_iam_policy_document.s3_access.json
}

resource "aws_iam_instance_profile" "batch_instance" {
  name = "${var.name}-batch-instance"
  role = aws_iam_role.batch_instance.name
}

# ------------------------------------------------------------ launcher policy

data "aws_iam_policy_document" "launcher" {
  source_policy_documents = [data.aws_iam_policy_document.s3_access.json]

  statement {
    sid = "BatchRead"
    actions = [
      "batch:DescribeJobQueues",
      "batch:DescribeComputeEnvironments",
      "batch:DescribeJobDefinitions",
      "batch:DescribeJobs",
      "batch:ListJobs",
      "batch:RegisterJobDefinition",
      "ecs:DescribeTasks",
      "ecs:DescribeContainerInstances",
      "ec2:DescribeInstances",
      "ec2:DescribeInstanceTypes",
      "ec2:DescribeInstanceAttribute",
    ]
    resources = ["*"]
  }

  statement {
    sid     = "BatchSubmit"
    actions = ["batch:SubmitJob", "batch:TagResource"]
    resources = [
      aws_batch_job_queue.spot.arn,
      aws_batch_job_queue.ondemand.arn,
      "arn:${local.partition}:batch:${var.region}:${local.account_id}:job-definition/*",
      "arn:${local.partition}:batch:${var.region}:${local.account_id}:job/*",
    ]
  }

  statement {
    sid       = "BatchCancel"
    actions   = ["batch:TerminateJob", "batch:CancelJob"]
    resources = ["arn:${local.partition}:batch:${var.region}:${local.account_id}:job/*"]
  }

  statement {
    sid       = "ReadJobLogs"
    actions   = ["logs:GetLogEvents", "logs:DescribeLogStreams"]
    resources = ["arn:${local.partition}:logs:${var.region}:${local.account_id}:log-group:/aws/batch/job:*"]
  }
}

resource "aws_iam_policy" "launcher" {
  name        = "${var.name}-nextflow-launcher"
  description = "Run Nextflow pipelines on the ${var.name} Batch queues and work bucket"
  policy      = data.aws_iam_policy_document.launcher.json
}

# ------------------------------------------------------------ head job role

data "aws_iam_policy_document" "ecs_tasks_assume" {
  statement {
    actions = ["sts:AssumeRole"]
    principals {
      type        = "Service"
      identifiers = ["ecs-tasks.amazonaws.com"]
    }
  }
}

resource "aws_iam_role" "nextflow_head" {
  name               = "${var.name}-nextflow-head"
  assume_role_policy = data.aws_iam_policy_document.ecs_tasks_assume.json
}

resource "aws_iam_role_policy_attachment" "nextflow_head" {
  role       = aws_iam_role.nextflow_head.name
  policy_arn = aws_iam_policy.launcher.arn
}
