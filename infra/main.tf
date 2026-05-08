
# ─────────────────────────────────────────────────────────────────────────────
# Remote backend — state stored in S3, locking via DynamoDB
# (Provisioned by the bootstrap/ folder)
# ─────────────────────────────────────────────────────────────────────────────
terraform {
  backend "s3" {
    bucket         = "tfstate-etl-spark-pipelineghaith-qhc40v72"
    key            = "infra/terraform.tfstate"
    region         = "us-east-1"
    dynamodb_table = "tflock-etl-spark-pipelineghaith-qhc40v72"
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

resource "aws_s3_bucket" "etl_assets" {
  bucket = "etl-assets-${random_string.suffix.result}"
}

resource "aws_s3_bucket_versioning" "etl_assets" {
  bucket = aws_s3_bucket.etl_assets.id

  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket" "data_pipeline_scripts" {
  bucket = "data-pipeline-scripts-${random_string.suffix.result}"
}

resource "aws_s3_bucket_versioning" "data_pipeline_scripts" {
  bucket = aws_s3_bucket.data_pipeline_scripts.id

  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_object" "glue_test_script" {
  bucket       = aws_s3_bucket.etl_assets.id
  key          = "scripts/api_to_s3_glue_test.py"
  content      = <<-EOT
print("Hello from TEST script")
EOT
  content_type = "text/x-python"
}

resource "aws_iam_role" "glue_job_role" {
  name = "api-to-s3-glue-role-${random_string.suffix.result}"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = "sts:AssumeRole"
        Principal = {
          Service = "glue.amazonaws.com"
        }
      }
    ]
  })
}

resource "aws_iam_role_policy" "glue_job_policy" {
  name = "api-to-s3-glue-policy-${random_string.suffix.result}"
  role = aws_iam_role.glue_job_role.id

  policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Effect = "Allow"
        Action = [
          "s3:GetObject",
          "s3:PutObject",
          "s3:DeleteObject",
          "s3:ListBucket"
        ]
        Resource = [
          aws_s3_bucket.etl_assets.arn,
          "${aws_s3_bucket.etl_assets.arn}/*",
          aws_s3_bucket.data_pipeline_scripts.arn,
          "${aws_s3_bucket.data_pipeline_scripts.arn}/*"
        ]
      },
      {
        Effect = "Allow"
        Action = [
          "logs:CreateLogGroup",
          "logs:CreateLogStream",
          "logs:PutLogEvents"
        ]
        Resource = "*"
      }
    ]
  })
}

resource "aws_glue_job" "api_to_s3" {
  name              = "api-to-s3-glue-${random_string.suffix.result}"
  role_arn          = aws_iam_role.glue_job_role.arn
  glue_version      = "5.0"
  max_retries       = 0
  timeout           = 2880
  number_of_workers = 2
  worker_type       = "G.1X"
  execution_class   = "STANDARD"

  command {
    name            = "glueetl"
    script_location = "s3://${aws_s3_bucket.etl_assets.bucket}/scripts/${aws_s3_object.glue_test_script.key}"
    python_version  = "3"
  }

  default_arguments = {
    "--job-language"                     = "python"
    "--enable-metrics"                   = ""
    "--enable-continuous-cloudwatch-log" = "true"
    "--enable-continuous-log-filter"     = "true"
    "--TempDir"                          = "s3://${aws_s3_bucket.etl_assets.bucket}/temp/"
    "--output_path"                      = "s3://${aws_s3_bucket.etl_assets.bucket}/output/"
    "--additional-python-modules"        = ""
  }

  depends_on = [
    aws_s3_bucket.etl_assets,
    aws_s3_bucket.data_pipeline_scripts,
    aws_s3_object.glue_test_script,
    aws_iam_role_policy.glue_job_policy
  ]
}
