output "private_subnet_ids" {
  description = "The private subnets, one in each zone."
  value       = aws_subnet.private[*].id
}
