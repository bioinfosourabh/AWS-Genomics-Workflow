# Two managed compute environments that scale to zero when idle:
#   spot      Spot instances, for task jobs (interrupted tasks are retried)
#   ondemand  On-Demand instances, for the Nextflow head job and for tasks
#             that must not be interrupted
# and one job queue for each.

locals {
  compute_tags = { Name = "${var.name}-batch" }
}

resource "aws_batch_compute_environment" "spot" {
  name_prefix = "${var.name}-spot-"
  type        = "MANAGED"

  compute_resources {
    type                = "SPOT"
    allocation_strategy = "SPOT_PRICE_CAPACITY_OPTIMIZED"
    min_vcpus           = 0
    desired_vcpus       = 0
    max_vcpus           = var.spot_max_vcpus
    instance_type       = var.instance_types
    subnets             = local.subnet_ids
    security_group_ids  = [aws_security_group.batch.id]
    instance_role       = aws_iam_instance_profile.batch_instance.arn
    tags                = local.compute_tags

    ec2_configuration {
      image_type = "ECS_AL2023"
    }

    launch_template {
      launch_template_id = aws_launch_template.batch.id
      version            = aws_launch_template.batch.latest_version
    }
  }

  lifecycle {
    create_before_destroy = true
    ignore_changes        = [compute_resources[0].desired_vcpus]
  }
}

resource "aws_batch_compute_environment" "ondemand" {
  name_prefix = "${var.name}-ondemand-"
  type        = "MANAGED"

  compute_resources {
    type                = "EC2"
    allocation_strategy = "BEST_FIT_PROGRESSIVE"
    min_vcpus           = 0
    desired_vcpus       = 0
    max_vcpus           = var.ondemand_max_vcpus
    instance_type       = var.instance_types
    subnets             = local.subnet_ids
    security_group_ids  = [aws_security_group.batch.id]
    instance_role       = aws_iam_instance_profile.batch_instance.arn
    tags                = local.compute_tags

    ec2_configuration {
      image_type = "ECS_AL2023"
    }

    launch_template {
      launch_template_id = aws_launch_template.batch.id
      version            = aws_launch_template.batch.latest_version
    }
  }

  lifecycle {
    create_before_destroy = true
    ignore_changes        = [compute_resources[0].desired_vcpus]
  }
}

resource "aws_batch_job_queue" "spot" {
  name     = "${var.name}-spot"
  state    = "ENABLED"
  priority = 10

  compute_environment_order {
    order               = 1
    compute_environment = aws_batch_compute_environment.spot.arn
  }
}

resource "aws_batch_job_queue" "ondemand" {
  name     = "${var.name}-ondemand"
  state    = "ENABLED"
  priority = 20

  compute_environment_order {
    order               = 1
    compute_environment = aws_batch_compute_environment.ondemand.arn
  }
}

# Job definition for running the Nextflow head process itself on Batch
# (scripts/submit_head_job.sh). The command is supplied at submission.
resource "aws_batch_job_definition" "nextflow_head" {
  name = "${var.name}-nextflow-head"
  type = "container"

  container_properties = jsonencode({
    image      = var.nextflow_image
    jobRoleArn = aws_iam_role.nextflow_head.arn
    command    = ["nextflow", "-version"]
    resourceRequirements = [
      { type = "VCPU", value = "2" },
      { type = "MEMORY", value = "4096" },
    ]
    environment = [
      { name = "NXF_ANSI_LOG", value = "false" },
      { name = "NXF_OPTS", value = "-Xms1g -Xmx3g" },
    ]
  })

  retry_strategy {
    attempts = 1
  }

  timeout {
    attempt_duration_seconds = 7 * 24 * 3600
  }
}

resource "aws_cloudwatch_log_group" "batch" {
  count             = var.manage_batch_log_group ? 1 : 0
  name              = "/aws/batch/job"
  retention_in_days = var.log_retention_days
}
