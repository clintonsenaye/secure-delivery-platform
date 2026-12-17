variable "repository_name" {
  description = "Name of the registry, for example secure-delivery-dev/app."
  type        = string
}

variable "max_images" {
  description = "How many images to keep."
  type        = number
}

variable "force_delete" {
  description = "Allow the registry to be deleted while it still holds images."
  type        = bool
}
