#!/bin/bash
# Terraform 建完 GKE 後執行
sudo gcloud config set project nownews-terraform
sudo gcloud container clusters get-credentials nownews-terraform-gke-cluster --zone=asia-east1-c --project=nownews-terraform