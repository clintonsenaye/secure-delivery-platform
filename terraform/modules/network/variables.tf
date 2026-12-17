variable "name_prefix" {
  description = "Start of every name, for example secure-delivery-dev."
  type        = string
}

variable "aws_region" {
  description = "AWS region to use."
  type        = string
}

variable "vpc_cidr" {
  description = "Address range of the network, for example 10.0.0.0/16."
  type        = string
}

variable "nat_gateway_count" {
  description = "1 is cheaper, at about $36 a month. 2 is more reliable, at about $72 a month."
  type        = number

  validation {
    condition     = contains([1, 2], var.nat_gateway_count)
    error_message = "nat_gateway_count must be 1 or 2."
  }
}

variable "enable_flow_logs" {
  description = "Keep a record of network traffic. AWS charges for storing it."
  type        = bool
}

variable "flow_log_retention_days" {
  description = "How many days to keep the traffic records."
  type        = number
  default     = 7
}
