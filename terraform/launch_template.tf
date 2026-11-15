# Larger gp3 root volume (images and task scratch space) and the AWS CLI v2
# installed into a self-contained directory, which Nextflow mounts into task
# containers to stage files from and to S3 (aws.batch.cliPath).

locals {
  aws_cli_path = "/opt/aws-cli/bin/aws"

  user_data = <<-EOT
    MIME-Version: 1.0
    Content-Type: multipart/mixed; boundary="==BOUNDARY=="

    --==BOUNDARY==
    Content-Type: text/x-shellscript; charset="us-ascii"

    #!/bin/bash
    set -euo pipefail
    if [ ! -x ${local.aws_cli_path} ]; then
        dnf install -y -q unzip
        curl -sSL "https://awscli.amazonaws.com/awscli-exe-linux-$(uname -m).zip" -o /tmp/awscliv2.zip
        unzip -q /tmp/awscliv2.zip -d /tmp
        /tmp/aws/install --install-dir /opt/aws-cli --bin-dir /opt/aws-cli/bin
        rm -rf /tmp/aws /tmp/awscliv2.zip
    fi
    # Pull each image once per instance; remove stopped task containers promptly.
    {
        echo "ECS_IMAGE_PULL_BEHAVIOR=once"
        echo "ECS_ENGINE_TASK_CLEANUP_WAIT_DURATION=10m"
    } >> /etc/ecs/ecs.config

    --==BOUNDARY==--
  EOT
}

resource "aws_launch_template" "batch" {
  name_prefix = "${var.name}-batch-"
  description = "Batch instances for Nextflow: ${var.root_volume_size_gb} GB gp3 root volume, AWS CLI in /opt/aws-cli"
  user_data   = base64encode(local.user_data)

  block_device_mappings {
    device_name = "/dev/xvda"
    ebs {
      volume_size           = var.root_volume_size_gb
      volume_type           = "gp3"
      throughput            = var.root_volume_throughput
      encrypted             = true
      delete_on_termination = true
    }
  }

  metadata_options {
    http_tokens                 = "required"
    http_put_response_hop_limit = 2
  }

  tag_specifications {
    resource_type = "instance"
    tags          = { Name = "${var.name}-batch" }
  }

  tag_specifications {
    resource_type = "volume"
    tags          = { Name = "${var.name}-batch" }
  }
}
