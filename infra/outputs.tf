output "scripts_bucket_name" {
  value = aws_s3_bucket.scripts.bucket
}

output "scripts_bucket_arn" {
  value = aws_s3_bucket.scripts.arn
}

output "output_bucket_name" {
  value = aws_s3_bucket.output.bucket
}

output "output_bucket_arn" {
  value = aws_s3_bucket.output.arn
}

output "temp_bucket_name" {
  value = aws_s3_bucket.temp.bucket
}

output "temp_bucket_arn" {
  value = aws_s3_bucket.temp.arn
}

output "glue_script_object_arn" {
  value = aws_s3_object.glue_script.arn
}

output "glue_script_object_version_id" {
  value = aws_s3_object.glue_script.version_id
}

output "glue_role_arn" {
  value = aws_iam_role.glue.arn
}

output "glue_role_name" {
  value = aws_iam_role.glue.name
}

output "glue_job_arn" {
  value = aws_glue_job.etl.arn
}

output "glue_job_name" {
  value = aws_glue_job.etl.id
}
