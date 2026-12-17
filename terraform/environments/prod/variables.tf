variable "aws_region" {
  description = "AWS region to use."
  type        = string
  default     = "eu-west-2"
}

variable "project_name" {
  description = "Short name of the project. It starts every name in AWS."
  type        = string
  default     = "secure-delivery"
}

variable "owner" {
  description = "Who to ask about these resources. Added to everything as a tag."
  type        = string
}

variable "nat_gateway_count" {
  description = "1 is cheaper. 2 is more reliable."
  type        = number
  default     = 1
}

variable "cluster_version" {
  description = "Kubernetes version."
  type        = string
  default     = "1.34"
}

variable "public_access_cidrs" {
  description = "Internet addresses that can reach the cluster. Find yours with: curl -s https://checkip.amazonaws.com"
  type        = list(string)
}
