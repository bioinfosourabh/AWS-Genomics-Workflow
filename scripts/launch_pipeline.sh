#!/usr/bin/env bash
# Launch a Nextflow pipeline on the AWS Batch resources created by terraform/.
#
# Runs the Nextflow head process on this machine (workstation or a small EC2
# instance); tasks run on Batch. For long runs, use tmux/screen or
# scripts/submit_head_job.sh to run the head process on Batch instead.
#
# Usage:
#   scripts/launch_pipeline.sh -p bioinfosourabh/ngs-automation-nextflow -r 1.0.0 \
#       -n run_2026_11 -- -params-file params.yml
#
# Everything after "--" is passed to `nextflow run` unchanged.
set -euo pipefail

script_dir=$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)
repo_dir=$(dirname "$script_dir")

usage() {
    cat <<USAGE
Usage: $(basename "$0") -p PIPELINE -n RUN_NAME [options] [-- nextflow options]

  -p PIPELINE   pipeline repository or path (e.g. bioinfosourabh/ngs-automation-nextflow)   (required)
  -n RUN_NAME   name of this analysis; results go to <results_prefix>/<RUN_NAME>          (required)
  -r REVISION   pipeline release, tag or branch (recommended for reproducibility)
  -c FILE       Nextflow AWS config [nextflow/aws.config, generated from terraform output]
  -t DIR        terraform directory used to look up outputs [terraform/]
  -x            do not add -resume
  -h            show this help

Credentials come from the usual AWS sources (AWS_PROFILE, SSO session,
instance role); nothing is read from or written to this repository.
USAGE
}

pipeline=""; run_name=""; revision=""; config="$repo_dir/nextflow/aws.config"
tf_dir="$repo_dir/terraform"; resume=true
while getopts ":p:n:r:c:t:xh" opt; do
    case "$opt" in
        p) pipeline="$OPTARG" ;;
        n) run_name="$OPTARG" ;;
        r) revision="$OPTARG" ;;
        c) config="$OPTARG" ;;
        t) tf_dir="$OPTARG" ;;
        x) resume=false ;;
        h) usage; exit 0 ;;
        :) echo "ERROR: -$OPTARG needs a value" >&2; exit 2 ;;
        *) echo "ERROR: unknown option -$OPTARG" >&2; usage >&2; exit 2 ;;
    esac
done
shift $((OPTIND - 1))
[[ "${1:-}" == "--" ]] && shift
[[ -n "$pipeline" && -n "$run_name" ]] || { usage >&2; exit 2; }
[[ "$run_name" =~ ^[A-Za-z0-9._-]+$ ]] || { echo "ERROR: RUN_NAME may contain only letters, digits, '.', '_' and '-'" >&2; exit 2; }

log() { printf '[%s] %s\n' "$(date '+%F %T')" "$*" >&2; }
die() { log "ERROR: $*"; exit 1; }

for tool in nextflow aws java; do
    command -v "$tool" >/dev/null 2>&1 || die "$tool not found on PATH"
done
aws sts get-caller-identity --query Arn --output text >/dev/null 2>&1 \
    || die "no valid AWS credentials (set AWS_PROFILE or run 'aws sso login')"

tf_output() {
    local name="$1"
    if command -v terraform >/dev/null 2>&1; then
        terraform -chdir="$tf_dir" output -raw "$name" 2>/dev/null
    elif command -v tofu >/dev/null 2>&1; then
        tofu -chdir="$tf_dir" output -raw "$name" 2>/dev/null
    fi
}

if [[ ! -f "$config" ]]; then
    log "writing $config from terraform outputs"
    tf_output nextflow_config > "$config" || true
    [[ -s "$config" ]] || die "could not create $config; run 'terraform output -raw nextflow_config > $config'"
fi
results_prefix="${RESULTS_PREFIX:-$(tf_output results_prefix)}"
[[ -n "$results_prefix" ]] || die "results prefix unknown: set RESULTS_PREFIX=s3://bucket/results"
outdir="${results_prefix%/}/${run_name}"

cmd=(nextflow run "$pipeline" -c "$config" -name "${run_name}_$(date +%Y%m%d%H%M%S)" --outdir "$outdir")
[[ -n "$revision" ]] && cmd+=(-r "$revision")
[[ "$resume" == true ]] && cmd+=(-resume)
cmd+=("$@")

log "pipeline : $pipeline ${revision:+(revision $revision)}"
log "results  : $outdir"
log "command  : ${cmd[*]}"
"${cmd[@]}"
