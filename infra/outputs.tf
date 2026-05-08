output "random_suffix" {
  value = random_string.suffix.result
}

output "etl_assets_bucket_name" {
  value = aws_s3_bucket.etl_assets.id
}

output "etl_assets_bucket_arn" {
  value = aws_s3_bucket.etl_assets.arn
}

output "data_pipeline_scripts_bucket_name" {
  value = aws_s3_bucket.data_pipeline_scripts.id
}

output "data_pipeline_scripts_bucket_arn" {
  value = aws_s3_bucket.data_pipeline_scripts.arn
}

output "glue_test_script_s3_uri" {
  value = "s3://${aws_s3_bucket.etl_assets.bucket}/scripts/${aws_s3_object.glue_test_script.key}"
}

output "glue_test_script_arn" {
  value = aws_s3_object.glue_test_script.arn
}

output "glue_job_name" {
  value = aws_glue_job.api_to_s3.id
}

output "glue_job_arn" {
  value = aws_glue_job.api_to_s3.arn
}

output "glue_job_role_name" {
  value = aws_iam_role.glue_job_role.name
}

output "glue_job_role_arn" {
  value = aws_iam_role.glue_job_role.arn
}
