#!/usr/bin/env bash
# Run the Nextflow head process itself as an AWS Batch job on the On-Demand
# queue, so a long pipeline does not depend on a workstation staying online.
#
# The pipeline command line, the Nextflow config and a params file are passed
# to the job; the params file and config are copied to S3 first.
#
# Usage:
#   scripts/submit_head_job.sh -p bioinfosourabh/ngs-automation-nextflow -r 1.0.0 \
#       -n run_2026_11 -f params.yml
set -euo pipefail

script_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
repo_dir=$(dirname "$script_dir")
tf_dir="$repo_dir/terraform"

usage() {
    cat <<USAGE
Usage: $(basename "$0") -p PIPELINE -n RUN_NAME -f PARAMS.yml [-r REVISION] [-c CONFIG]

  -p PIPELINE   pipeline repository (e.g. bioinfosourabh/ngs-automation-nextflow)   (required)
  -n RUN_NAME   analysis name; results go to <results_prefix>/<RUN_NAME>          (required)
  -f FILE       Nextflow params file (YAML or JSON) with S3 paths                  (required)
  -r REVISION   pipeline release, tag or branch
  -c FILE       Nextflow AWS config [nextflow/aws.config]
USAGE
}

pipeline=""; run_name=""; params_file=""; revision=""; config="$repo_dir/nextflow/aws.config"
while getopts ":p:n:f:r:c:h" opt; do
    case "$opt" in
        p) pipeline="$OPTARG" ;;
        n) run_name="$OPTARG" ;;
        f) params_file="$OPTARG" ;;
        r) revision="$OPTARG" ;;
        c) config="$OPTARG" ;;
        h) usage; exit 0 ;;
        :) echo "ERROR: -$OPTARG needs a value" >&2; exit 2 ;;
        *) echo "ERROR: unknown option -$OPTARG" >&2; usage >&2; exit 2 ;;
    esac
done
[[ -n "$pipeline" && -n "$run_name" && -n "$params_file" ]] || { usage >&2; exit 2; }
[[ "$run_name" =~ ^[A-Za-z0-9._-]+$ ]] || { echo "ERROR: invalid RUN_NAME" >&2; exit 2; }
[[ -f "$params_file" ]] || { echo "ERROR: params file not found: $params_file" >&2; exit 1; }
[[ -f "$config" ]] || { echo "ERROR: $config not found; run: terraform -chdir=terraform output -raw nextflow_config > $config" >&2; exit 1; }
command -v aws >/dev/null 2>&1 || { echo "ERROR: aws CLI not found" >&2; exit 1; }

tf_output() {
    if command -v terraform >/dev/null 2>&1; then
        terraform -chdir="$tf_dir" output -raw "$1"
    else
        tofu -chdir="$tf_dir" output -raw "$1"
    fi
}

bucket=$(tf_output bucket)
queue=$(tf_output ondemand_queue)
job_def=$(tf_output head_job_definition)
region=$(tf_output region)
run_prefix="s3://${bucket}/runs/${run_name}"

aws s3 cp --only-show-errors "$params_file" "${run_prefix}/params.yml"
aws s3 cp --only-show-errors "$config" "${run_prefix}/aws.config"

# The head job installs the AWS CLI (the nextflow/nextflow image has none),
# downloads its inputs, runs Nextflow with a .nextflow cache synced to S3 (so
# -resume works across head jobs) and uploads the log.
read -r -d '' head_script <<SCRIPT || true
set -euo pipefail
cd /tmp
if ! command -v aws >/dev/null 2>&1; then
    yum install -y -q unzip >/dev/null
    curl -sSL https://awscli.amazonaws.com/awscli-exe-linux-\$(uname -m).zip -o awscliv2.zip
    unzip -q awscliv2.zip && ./aws/install >/dev/null && rm -rf aws awscliv2.zip
fi
aws s3 cp --only-show-errors ${run_prefix}/params.yml params.yml
aws s3 cp --only-show-errors ${run_prefix}/aws.config aws.config
aws s3 sync --only-show-errors ${run_prefix}/nextflow-cache/ .nextflow/ || true
status=0
nextflow run ${pipeline} ${revision:+-r ${revision}} -c aws.config -params-file params.yml \
    --outdir s3://${bucket}/results/${run_name} -resume || status=\$?
aws s3 sync --only-show-errors .nextflow/ ${run_prefix}/nextflow-cache/
aws s3 cp --only-show-errors .nextflow.log ${run_prefix}/nextflow.log
exit \$status
SCRIPT

overrides=$(python3 -c 'import json,sys; print(json.dumps({"command": ["bash", "-c", sys.argv[1]]}))' "$head_script")
job_id=$(aws batch submit-job --region "$region" \
    --job-name "nextflow-${run_name}" \
    --job-queue "$queue" \
    --job-definition "$job_def" \
    --container-overrides "$overrides" \
    --query jobId --output text)

echo "submitted head job $job_id"
echo "status : aws batch describe-jobs --region $region --jobs $job_id --query 'jobs[0].status'"
echo "log    : ${run_prefix}/nextflow.log (after the job ends); live log in CloudWatch /aws/batch/job"
