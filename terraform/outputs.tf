output "bucket" {
  description = "S3 bucket for work files and results."
  value       = aws_s3_bucket.work.bucket
}

output "work_dir" {
  description = "Nextflow work directory (-work-dir)."
  value       = "s3://${aws_s3_bucket.work.bucket}/work"
}

output "results_prefix" {
  description = "Prefix for pipeline results (--outdir s3://.../results/<run>)."
  value       = "s3://${aws_s3_bucket.work.bucket}/results"
}

output "spot_queue" {
  description = "Job queue for pipeline tasks."
  value       = aws_batch_job_queue.spot.name
}

output "ondemand_queue" {
  description = "Job queue for the head job and for tasks that must not be interrupted."
  value       = aws_batch_job_queue.ondemand.name
}

output "head_job_definition" {
  description = "Job definition for running Nextflow itself on Batch."
  value       = aws_batch_job_definition.nextflow_head.name
}

output "launcher_policy_arn" {
  description = "Attach this policy to the IAM users or roles that launch pipelines."
  value       = aws_iam_policy.launcher.arn
}

output "region" {
  value = var.region
}

output "nextflow_config" {
  description = "Nextflow configuration for these resources: terraform output -raw nextflow_config > aws.config"
  value = templatefile("${path.module}/../nextflow/aws.config.tftpl", {
    region         = var.region
    spot_queue     = aws_batch_job_queue.spot.name
    ondemand_queue = aws_batch_job_queue.ondemand.name
    work_dir       = "s3://${aws_s3_bucket.work.bucket}/work"
    cli_path       = local.aws_cli_path
  })
}
