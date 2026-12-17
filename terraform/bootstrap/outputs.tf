output "state_bucket_name" {
  description = "Name of the bucket that stores Terraform's state."
  value       = aws_s3_bucket.state.id
}

output "state_bucket_arn" {
  description = "AWS ID of the bucket. The ci environment needs it."
  value       = aws_s3_bucket.state.arn
}
