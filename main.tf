terraform {
  required_providers {
    google = {
      source  = "hashicorp/google"
      version = "~> 6.7.0"
    }
  }

  required_version = ">= 1.2.0"
}

provider "google" {
  project = var.project_id
  region  = var.network_region
  zone    = "${var.network_region}-b"
}