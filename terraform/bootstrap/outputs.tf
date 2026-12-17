output "state_bucket_name" {
  description = "Name of the bucket that stores Terraform's state."
  value       = aws_s3_bucket.state.id
}

output "state_bucket_arn" {
  description = "AWS ID of the bucket. The ci environment needs it."
  value       = aws_s3_bucket.state.arn
}

output "backend_hcl" {
  description = "Contents for each environment's backend.hcl file."
  value       = <<-EOT
    bucket       = "${aws_s3_bucket.state.id}"
    region       = "${var.aws_region}"
    encrypt      = true
    use_lockfile = true
  EOT
}
