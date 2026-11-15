# Worked example: ngs-automation-nextflow on S3 inputs

This walks through a tumour-normal exome run of
[ngs-automation-nextflow](https://github.com/bioinfosourabh/ngs-automation-nextflow)
with FASTQ files and references in S3 and all tasks on AWS Batch.

## 1. Infrastructure

```bash
cd terraform
cp terraform.tfvars.example terraform.tfvars   # edit: region, input buckets, budget
terraform init
terraform apply
terraform output -raw nextflow_config > ../nextflow/aws.config
cd ..
```

Add the bucket that holds your FASTQ files to `input_bucket_arns` if it is not the work bucket.

## 2. Inputs

```bash
BUCKET=$(terraform -chdir=terraform output -raw bucket)

# FASTQ files
aws s3 cp --recursive /data/run_001/fastq/ s3://$BUCKET/fastq/

# Sample sheet with s3:// paths (see samplesheet.csv here)
sed "s/YOUR-BUCKET/$BUCKET/g" examples/ngs-automation-nextflow/samplesheet.csv > samplesheet.csv
aws s3 cp samplesheet.csv s3://$BUCKET/inputs/run_001/samplesheet.csv

# Germline reference bundle: check it is readable from the Open Data mirror
scripts/stage_references.sh -l
```

The Mutect2 resources (`af-only-gnomad.hg38.vcf.gz`, `1000g_pon.hg38.vcf.gz`, `small_exac_common_3.hg38.vcf.gz` and their `.tbi` files) are distributed in the GATK `somatic-hg38` bucket on Google Cloud Storage. Copy them once to `s3://$BUCKET/references/somatic-hg38/` (for example with `gcloud storage cp` followed by `aws s3 cp`), and upload your capture BED to `s3://$BUCKET/references/targets/`.

## 3. Parameters

```bash
sed "s/YOUR-BUCKET/$BUCKET/g" examples/ngs-automation-nextflow/params.yml > params.yml
```

## 4. Run

From a workstation or small EC2 instance (the head process stays on that machine):

```bash
scripts/launch_pipeline.sh -p bioinfosourabh/ngs-automation-nextflow -r 1.0.0 \
    -n run_001 -- -params-file params.yml
```

Or entirely on Batch (the head process runs as a job on the On-Demand queue):

```bash
scripts/submit_head_job.sh -p bioinfosourabh/ngs-automation-nextflow -r 1.0.0 \
    -n run_001 -f params.yml
```

Results are written to `s3://$BUCKET/results/run_001/`; intermediate files under `s3://$BUCKET/work/` expire after `work_prefix_expiration_days`.

## 5. Re-running

Both scripts add `-resume`. As long as the work files have not expired, changing a late-stage parameter (for example `germline_filter`) re-runs only the affected steps.

## Notes on this example

- `bwa_index`: on the first run, leave it unset with `save_reference: true`; the BWA-MEM2 index is built once (needs a `process_high_memory` instance, about 64 GB of memory) and published under `results/run_001/reference/`. Point later runs at that copy.
- `scatter_count: 24` splits variant calling into 24 interval chunks, which suits a few exomes; increase it for whole genomes.
- Expected cost depends on region, Spot prices and data volume; check the Batch and S3 entries in Cost Explorer after the first run and set `monthly_budget_usd` accordingly.
