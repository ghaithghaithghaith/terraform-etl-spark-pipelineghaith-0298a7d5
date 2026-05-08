
# ─────────────────────────────────────────────────────────────────────────────
# Remote backend — state stored in S3, locking via DynamoDB
# (Provisioned by the bootstrap/ folder)
# ─────────────────────────────────────────────────────────────────────────────
terraform {
  backend "s3" {
    bucket         = "tfstate-etl-spark-pipelineghaith-vzserhpj"
    key            = "infra/terraform.tfstate"
    region         = "us-east-1"
    dynamodb_table = "tflock-etl-spark-pipelineghaith-vzserhpj"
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
    local = {
      source  = "hashicorp/local"
      version = "~> 2.5"
    }
    archive = {
      source  = "hashicorp/archive"
      version = "~> 2.4"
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

data "aws_caller_identity" "current" {}

data "aws_region" "current" {}

resource "aws_s3_bucket" "etl_assets" {
  bucket        = "etl-assets-${random_string.suffix.result}"
  force_destroy = true
}

resource "aws_s3_bucket_versioning" "etl_assets" {
  bucket = aws_s3_bucket.etl_assets.id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "etl_assets" {
  bucket = aws_s3_bucket.etl_assets.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_public_access_block" "etl_assets" {
  bucket                  = aws_s3_bucket.etl_assets.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "aws_s3_object" "scripts_prefix_marker" {
  bucket  = aws_s3_bucket.etl_assets.id
  key     = "scripts/.keep"
  content = "scripts prefix"
}

resource "aws_s3_object" "temp_prefix_marker" {
  bucket  = aws_s3_bucket.etl_assets.id
  key     = "temp/.keep"
  content = "temp prefix"
}

resource "aws_s3_object" "output_prefix_marker" {
  bucket  = aws_s3_bucket.etl_assets.id
  key     = "output/.keep"
  content = "output prefix"
}

resource "aws_s3_bucket" "data_pipeline_scripts" {
  bucket        = "data-pipeline-scripts-${random_string.suffix.result}"
  force_destroy = true
}

resource "aws_s3_bucket_versioning" "data_pipeline_scripts" {
  bucket = aws_s3_bucket.data_pipeline_scripts.id
  versioning_configuration {
    status = "Enabled"
  }
}

resource "aws_s3_bucket_server_side_encryption_configuration" "data_pipeline_scripts" {
  bucket = aws_s3_bucket.data_pipeline_scripts.id

  rule {
    apply_server_side_encryption_by_default {
      sse_algorithm = "AES256"
    }
  }
}

resource "aws_s3_bucket_public_access_block" "data_pipeline_scripts" {
  bucket                  = aws_s3_bucket.data_pipeline_scripts.id
  block_public_acls       = true
  block_public_policy     = true
  ignore_public_acls      = true
  restrict_public_buckets = true
}

resource "local_file" "glue_test_script" {
  filename = "${path.module}/glue_test_script.py"
  content  = <<-EOF
print("Hello from TEST script")
EOF
}

data "archive_file" "glue_test_script_zip" {
  type        = "zip"
  source_file = local_file.glue_test_script.filename
  output_path = "${path.module}/glue_test_script.zip"
}

resource "aws_s3_object" "glue_test_script" {
  bucket = aws_s3_bucket.data_pipeline_scripts.id
  key    = "scripts/glue_test_script.zip"
  source = data.archive_file.glue_test_script_zip.output_path
  etag   = data.archive_file.glue_test_script_zip.output_md5
}

resource "aws_iam_role" "glue_job_role" {
  name = "api-to-s3-glue-role-${random_string.suffix.result}"

  assume_role_policy = jsonencode({
    Version = "2012-10-17"
    Statement = [
      {
        Action = "sts:AssumeRole"
        Effect = "Allow"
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

resource "aws_iam_role_policy_attachment" "glue_service_role" {
  role       = aws_iam_role.glue_job_role.name
  policy_arn = "arn:aws:iam::aws:policy/service-role/AWSGlueServiceRole"
}

resource "aws_glue_job" "api_to_s3" {
  name              = "api-to-s3-glue-${random_string.suffix.result}"
  role_arn          = aws_iam_role.glue_job_role.arn
  glue_version      = "5.0"
  number_of_workers = 2
  worker_type       = "G.1X"
  timeout           = 2880
  max_retries       = 0
  execution_class   = "STANDARD"

  command {
    name            = "glueetl"
    script_location = "s3://${aws_s3_bucket.data_pipeline_scripts.bucket}/scripts/glue_test_script.zip"
    python_version  = "3"
  }

  default_arguments = {
    "--job-language"                     = "python"
    "--TempDir"                          = "s3://${aws_s3_bucket.etl_assets.bucket}/temp/"
    "--enable-continuous-cloudwatch-log" = "true"
    "--enable-continuous-log-filter"     = "true"
    "--enable-metrics"                   = ""
    "--enable-auto-scaling"              = "true"
    "--output_path"                      = "s3://${aws_s3_bucket.etl_assets.bucket}/output/"
    "--scripts_bucket"                   = aws_s3_bucket.data_pipeline_scripts.bucket
    "--assets_bucket"                    = aws_s3_bucket.etl_assets.bucket
  }

  execution_property {
    max_concurrent_runs = 1
  }

  depends_on = [
    aws_s3_object.glue_test_script,
    aws_s3_object.scripts_prefix_marker,
    aws_s3_object.temp_prefix_marker,
    aws_s3_object.output_prefix_marker,
    aws_iam_role_policy_attachment.glue_service_role,
    aws_iam_role_policy.glue_job_policy
  ]
}
