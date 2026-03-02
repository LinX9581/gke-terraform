# 創建 GKE 專用服務帳戶
resource "google_service_account" "gke_service_account" {
  account_id   = "${var.project_name}-gke"
  display_name = "${var.project_name} GKE Service Account"
  project      = var.project_id
}

# 為 GKE 服務帳戶賦予最小權限
resource "google_project_iam_member" "gke_roles" {
  for_each = toset([
    "roles/logging.logWriter",                   # 寫 Cloud Logging
    "roles/monitoring.metricWriter",             # 寫 Cloud Monitoring
    "roles/monitoring.viewer",                   # 讀 Monitoring
    "roles/stackdriver.resourceMetadata.writer", # 節點 metadata
    "roles/artifactregistry.reader",             # 拉 container image
    "roles/storage.objectAdmin",                 # Loki 寫 GCS
  ])

  project = var.project_id
  role    = each.key
  member  = "serviceAccount:${google_service_account.gke_service_account.email}"
}