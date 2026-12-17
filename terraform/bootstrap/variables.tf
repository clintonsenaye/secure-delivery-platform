variable "aws_region" {
  description = "AWS region to use."
  type        = string
  default     = "eu-west-2"
}

variable "project_name" {
  description = "Short name of the project. It starts every name in AWS."
  type        = string
  default     = "secure-delivery"

  validation {
    condition     = can(regex("^[a-z0-9-]{3,32}$", var.project_name))
    error_message = "project_name must be 3 to 32 lowercase letters, digits or hyphens."
  }
}

variable "owner" {
  description = "Who to ask about these resources. Added to everything as a tag."
  type        = string
}
