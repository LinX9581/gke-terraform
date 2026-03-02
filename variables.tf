variable "project_id" {
  description = "GCP Project ID"
  type        = string
}

variable "project_name" {
  description = "Project name prefix for resource naming"
  type        = string
}

variable "network_name" {
  description = "VPC network name"
  type        = string
}

variable "network_region" {
  description = "GCP region for network resources"
  type        = string
}

variable "subnets" {
  description = "Subnet configurations"
  type = map(object({
    name = string
    cidr = string
  }))
}
