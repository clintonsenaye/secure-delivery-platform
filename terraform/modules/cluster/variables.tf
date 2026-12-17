variable "cluster_name" {
  description = "Name of the cluster."
  type        = string
}

variable "cluster_version" {
  description = "Kubernetes version. Old versions cost six times more, so keep this up to date."
  type        = string
}

variable "private_subnet_ids" {
  description = "The private subnets to use. EKS needs at least two zones."
  type        = list(string)
}

variable "public_access_cidrs" {
  description = "Internet addresses that can reach the cluster, for example [\"203.0.113.10/32\"]."
  type        = list(string)

  validation {
    condition     = length(var.public_access_cidrs) > 0
    error_message = "Add at least one address to public_access_cidrs."
  }

  validation {
    condition     = !contains(var.public_access_cidrs, "0.0.0.0/0")
    error_message = "0.0.0.0/0 is refused, because it opens the cluster to the whole internet. Use your own address, followed by /32."
  }
}

variable "log_retention_days" {
  description = "How many days to keep the cluster logs."
  type        = number
}

# Server sizes. These change the cost.

variable "node_instance_types" {
  description = "Types of server to use. With SPOT, list more than one, in case AWS runs out of the first."
  type        = list(string)
}

variable "node_capacity_type" {
  description = "SPOT is cheaper, but AWS can take the server back. ON_DEMAND is reliable."
  type        = string

  validation {
    condition     = contains(["SPOT", "ON_DEMAND"], var.node_capacity_type)
    error_message = "node_capacity_type must be SPOT or ON_DEMAND."
  }
}

variable "node_disk_size" {
  description = "Disk size of each server, in GB."
  type        = number
}

variable "node_min_size" {
  description = "Lowest number of servers."
  type        = number
}

variable "node_desired_size" {
  description = "Number of servers to start with."
  type        = number
}

variable "node_max_size" {
  description = "Highest number of servers. This limits the cost."
  type        = number
}

variable "node_labels" {
  description = "Kubernetes labels to put on every server."
  type        = map(string)
}
