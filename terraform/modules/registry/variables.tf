variable "repository_name" {
  description = "Name of the registry, for example secure-delivery-dev/app."
  type        = string
}

variable "image_tag_mutability" {
  description = "IMMUTABLE means a tag can never be reused for a different image."
  type        = string
  default     = "IMMUTABLE"

  validation {
    condition     = contains(["IMMUTABLE", "IMMUTABLE_WITH_EXCLUSION"], var.image_tag_mutability)
    error_message = "image_tag_mutability must be IMMUTABLE or IMMUTABLE_WITH_EXCLUSION."
  }
}

variable "changeable_tags" {
  description = "Tags that can change. Only used with IMMUTABLE_WITH_EXCLUSION."
  type        = list(string)
  default     = []
}

variable "max_images" {
  description = "How many images to keep."
  type        = number
}

variable "force_delete" {
  description = "Allow the registry to be deleted while it still holds images."
  type        = bool
}
