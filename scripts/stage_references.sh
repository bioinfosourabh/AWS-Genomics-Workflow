#!/usr/bin/env bash
# Check that the GRCh38 GATK resource files used by the examples are readable
# from the AWS Open Data mirror (s3://broad-references), and optionally copy
# them into your own bucket (same region as the compute = no transfer charges
# on later reads, and no dependency on the public bucket staying unchanged).
#
# Usage: scripts/stage_references.sh [-d s3://my-bucket/references/hg38] [-l]
#   -l  list the source files only
set -euo pipefail

src="s3://broad-references/hg38/v0"
dest=""
list_only=false
while getopts ":d:lh" opt; do
    case "$opt" in
        d) dest="${OPTARG%/}" ;;
        l) list_only=true ;;
        h) sed -n '2,10p' "$0"; exit 0 ;;
        *) echo "ERROR: unknown option" >&2; exit 2 ;;
    esac
done
command -v aws >/dev/null 2>&1 || { echo "ERROR: aws CLI not found" >&2; exit 1; }

files=(
    Homo_sapiens_assembly38.fasta
    Homo_sapiens_assembly38.fasta.fai
    Homo_sapiens_assembly38.dict
    Homo_sapiens_assembly38.dbsnp138.vcf
    Homo_sapiens_assembly38.dbsnp138.vcf.idx
    Mills_and_1000G_gold_standard.indels.hg38.vcf.gz
    Mills_and_1000G_gold_standard.indels.hg38.vcf.gz.tbi
    Homo_sapiens_assembly38.known_indels.vcf.gz
    Homo_sapiens_assembly38.known_indels.vcf.gz.tbi
)

missing=0
for f in "${files[@]}"; do
    if aws s3 ls --no-sign-request "${src}/${f}" >/dev/null 2>&1; then
        echo "found    ${src}/${f}"
    else
        echo "MISSING  ${src}/${f}"
        missing=$((missing + 1))
    fi
done
(( missing == 0 )) || echo "WARNING: $missing file(s) not found; check 'aws s3 ls --no-sign-request ${src}/'" >&2
[[ "$list_only" == true || -z "$dest" ]] && exit 0

for f in "${files[@]}"; do
    aws s3 cp --only-show-errors "${src}/${f}" "${dest}/${f}"
    echo "copied   ${dest}/${f}"
done
