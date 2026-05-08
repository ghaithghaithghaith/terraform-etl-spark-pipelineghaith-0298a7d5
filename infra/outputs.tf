output "scripts_bucket_name" {
  value = aws_s3_bucket.scripts.id
}

output "scripts_bucket_arn" {
  value = aws_s3_bucket.scripts.arn
}

output "placeholder_glue_script_s3_key" {
  value = aws_s3_object.placeholder_glue_script.key
}

output "placeholder_glue_script_s3_arn" {
  value = aws_s3_object.placeholder_glue_script.arn
}

output "glue_job_name" {
  value = aws_glue_job.api_to_s3.id
}

output "glue_job_arn" {
  value = aws_glue_job.api_to_s3.arn
}

output "glue_job_role_arn" {
  value = aws_iam_role.glue_job_role.arn
}

output "glue_job_role_name" {
  value = aws_iam_role.glue_job_role.name
}

output "random_suffix" {
  value = random_string.suffix.result
}
