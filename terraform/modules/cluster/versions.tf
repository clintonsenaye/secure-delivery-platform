terraform {
  required_version = ">= 1.12"

  required_providers {
    aws = {
      source  = "hashicorp/aws"
      version = "~> 6.0"
    }
    # Used to read the cluster's certificate
    tls = {
      source  = "hashicorp/tls"
      version = "~> 4.0"
    }
  }
}
