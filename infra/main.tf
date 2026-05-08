
# ─────────────────────────────────────────────────────────────────────────────
# Remote backend — state stored in S3, locking via DynamoDB
# (Provisioned by the bootstrap/ folder)
# ─────────────────────────────────────────────────────────────────────────────
terraform {
  backend "s3" {
    bucket         = "tfstate-etl-spark-pipelineghaith-wtkcreln"
    key            = "infra/terraform.tfstate"
    region         = "us-east-1"
    dynamodb_table = "tflock-etl-spark-pipelineghaith-wtkcreln"
    encrypt        = true
  }
}

terraform {
  required_version = ">= 1.5.0"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 5.0"
    }
    random = {
      source  = "hashicorp/random"
      version = "~> 3.6"
    }
  }
}

provider "aws" {
  region = var.aws_region
}

resource "random_string" "suffix" {
  length  = 18
  upper   = false
  special = false
}

locals {
  scripts_bucket_name = "data-pipeline-scripts-${random_string.suffix.result}"
  output_bucket_name  = "data-pipeline-output-${random_string.suffix.result}"
  temp_bucket_name    = "data-pipeline-temp-${random_string.suffix.result}"
  glue_job_name       = "data-pipeline-glue-job-${random_string.suffix.result}"
  glue_script_key     = "scripts/etl_job.py"
  glue_script_path    = "s3://${aws_s3_bucket.scripts.bucket}/${local.glue_script_key}"
}

resource "aws_s3_bucket" "scripts" {
  bucket        = local.scripts_bucket_name
  force_destroy = true
}

resource "aws_s3_bucket" "output" {
  bucket        = local.output_bucket_name
  force_destroy = true
}

resource "aws_s3_bucket" "temp" {
  bucket        = local.temp_bucket_name
  force_destroy = true
}

resource "aws_s3_bucket_versioning" "scripts" {
  bucket = aws_s3_bucket.scripts.id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_versioning" "output" {
  bucket = aws_s3_bucket.output.id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_versioning" "temp" {
  bucket = aws_s3_bucket.temp.id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_public_access_block" "scripts" {
  bucket                  = aws_s3_bucket.scripts.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_public_access_block" "output" {
  bucket                  = aws_s3_bucket.output.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_bucket_public_access_block" "temp" {
  bucket                  = aws_s3_bucket.temp.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_object" "glue_script" {
  bucket       = aws_s3_bucket.scripts.id
  key          = local.glue_script_key
  content      = "print(\"Hello from TEST script\")\n"
  content_type = "text/x-python"
}

data "aws_iam_policy_document" "glue_assume_role" {
  statement {
    actions = ["sts:AssumeRole"]

    principals {
      type        = "Service"
      identifiers = ["glue.amazonaws.com"]
    }
  }
}

data "aws_iam_policy_document" "glue_permissions" {
  statement {
    sid = "S3ReadWriteAccess"

    actions = [
      "s3:GetObject",
      "s3:PutObject",
      "s3:DeleteObject",
      "s3:ListBucket"
    ]

    resources = [
      aws_s3_bucket.scripts.arn,
      "${aws_s3_bucket.scripts.arn}/*",
      aws_s3_bucket.output.arn,
      "${aws_s3_bucket.output.arn}/*",
      aws_s3_bucket.temp.arn,
      "${aws_s3_bucket.temp.arn}/*"
    ]
  }

  statement {
    sid = "GlueLogging"

    actions = [
      "logs:CreateLogGroup",
      "logs:CreateLogStream",
      "logs:PutLogEvents"
    ]

    resources = ["*"]
  }

  statement {
    sid = "ApiAccess"

    actions = [
      "execute-api:Invoke"
    ]

    resources = ["*"]
  }
}

resource "aws_iam_role" "glue" {
  name               = "data-pipeline-glue-role-${random_string.suffix.result}"
  assume_role_policy = data.aws_iam_policy_document.glue_assume_role.json
}

resource "aws_iam_role_policy" "glue" {
  name   = "data-pipeline-glue-policy-${random_string.suffix.result}"
  role   = aws_iam_role.glue.id
  policy = data.aws_iam_policy_document.glue_permissions.json
}

resource "aws_iam_role_policy_attachment" "glue_service" {
  role       = aws_iam_role.glue.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSGlueServiceRole"
}

resource "aws_glue_job" "etl" {
  name              = local.glue_job_name
  role_arn          = aws_iam_role.glue.arn
  glue_version      = "5.0"
  number_of_workers = 2
  worker_type       = "G.1X"
  max_retries       = 0
  timeout           = 60
  depends_on        = [aws_s3_bucket.scripts, aws_s3_bucket.output, aws_s3_bucket.temp, aws_s3_object.glue_script]

  command {
    name            = "glueetl"
    script_location = local.glue_script_path
    python_version  = "3"
  }

  default_arguments = {
    "--job-language"                     = "python"
    "--TempDir"                          = "s3://${aws_s3_bucket.temp.bucket}/glue-temp/"
    "--enable-continuous-cloudwatch-log" = "true"
    "--enable-metrics"                   = ""
    "--enable-auto-scaling"              = "true"
    "--output_bucket"                    = aws_s3_bucket.output.bucket
    "--scripts_bucket"                   = aws_s3_bucket.scripts.bucket
  }
}
