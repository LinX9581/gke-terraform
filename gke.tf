# gke.tf

resource "google_project_service" "container" {
  project = var.project_id
  service = "container.googleapis.com"

  disable_on_destroy = false
}

# GKE 集群配置
resource "google_container_cluster" "primary" {
  name     = "${var.project_name}-gke-cluster"
  location = "${var.network_region}-c" # 指定單一區域，例如 asia-east1-c

  # 使用已存在的 VPC 和子網絡
  network    = var.network_name
  subnetwork = var.subnets["bn_subnet"].name

  # 私有集群設置
  private_cluster_config {
    enable_private_nodes    = true
    enable_private_endpoint = false
    master_ipv4_cidr_block  = "172.16.3.0/28"
  }

  # 允許白名單 IP 訪問 API 服務器
  master_authorized_networks_config {
    dynamic "cidr_blocks" {
      for_each = var.whitelist_ip
      content {
        cidr_block   = cidr_blocks.value
        display_name = "Whitelist-${cidr_blocks.key}"
      }
    }
  }

  # 使用 VPC-native 集群（使用別名 IP）
  ip_allocation_policy {
    cluster_ipv4_cidr_block  = "/16"
    services_ipv4_cidr_block = "/22"
  }

  # 移除默認節點池
  remove_default_node_pool = true
  initial_node_count       = 1

  deletion_protection = false

  # 啟用 Dataplane V2 (基於 Cilium eBPF，支援 Istio Ambient)
  datapath_provider = "ADVANCED_DATAPATH"

  # 啟用 Gateway API
  gateway_api_config {
    channel = "CHANNEL_STANDARD"
  }

  # 指定 Kubernetes 版本
  min_master_version = "1.33" # 為 Istio ambient 模式指定支援的版本

  # 啟用 Workload Identity
  workload_identity_config {
    workload_pool = "${var.project_id}.svc.id.goog"
  }

  # 添加必要的 OAuth 範圍
  node_config {
    oauth_scopes = [
      "https://www.googleapis.com/auth/cloud-platform"
    ]

    # 啟用 Workload Identity
    workload_metadata_config {
      mode = "GKE_METADATA"
    }
  }

  # 添加生命週期管理以避免重建
  lifecycle {
    ignore_changes = [
      node_config,
      network,
      subnetwork,
      ip_allocation_policy,
      master_authorized_networks_config,
      private_cluster_config,
      min_master_version
    ]
  }

  depends_on = [google_project_service.container]
}

# ============================================================
# 節點池 1：系統池（kube-system / Gateway / CoreDNS）
# e2-medium (1 vCPU / 4GB) - 系統元件輕量，足夠使用
# ============================================================
resource "google_container_node_pool" "system_nodes" {
  name     = "${var.project_name}-system-pool"
  location = "${var.network_region}-c"
  cluster  = google_container_cluster.primary.name

  # 固定 1 台
  initial_node_count = 1

  autoscaling {
    min_node_count = 1
    max_node_count = 2
  }

  management {
    auto_repair  = true
    auto_upgrade = true
  }

  node_config {
    preemptible  = false
    machine_type = "e2-medium" # 1 vCPU / 4GB，系統元件足夠

    labels = {
      workload = "system"
    }

    service_account = google_service_account.gke_service_account.email

    oauth_scopes = [
      "https://www.googleapis.com/auth/cloud-platform"
    ]

    workload_metadata_config {
      mode = "GKE_METADATA"
    }
  }

  lifecycle {
    create_before_destroy = true
  }
}

# ============================================================
# 節點池 2：可觀測性池（ELK / Loki / Tempo / Prometheus / Grafana）
# e2-standard-2 (2 vCPU / 8GB)
# ============================================================
resource "google_container_node_pool" "observability_nodes" {
  name     = "${var.project_name}-observability-pool"
  location = "${var.network_region}-c"
  cluster  = google_container_cluster.primary.name

  # 固定 1 台，不縮容
  initial_node_count = 1

  autoscaling {
    min_node_count = 1
    max_node_count = 2
  }

  management {
    auto_repair  = true
    auto_upgrade = true
  }

  node_config {
    preemptible  = false
    machine_type = "e2-standard-2" # 2 vCPU / 8GB，ELK+Loki+Tempo+Prometheus

    labels = {
      workload = "observability"
    }

    taint {
      key    = "dedicated"
      value  = "observability"
      effect = "NO_SCHEDULE"
    }

    service_account = google_service_account.gke_service_account.email

    oauth_scopes = [
      "https://www.googleapis.com/auth/cloud-platform"
    ]

    workload_metadata_config {
      mode = "GKE_METADATA"
    }
  }

  lifecycle {
    create_before_destroy = true
  }
}

# ============================================================
#  AP Node Pool E2 1~3
# ============================================================
resource "google_container_node_pool" "app_nodes" {
  name     = "${var.project_name}-app-pool"
  location = "${var.network_region}-c"
  cluster  = google_container_cluster.primary.name

  initial_node_count = 1

  autoscaling {
    min_node_count = 1
    max_node_count = 3 
  }

  management {
    auto_repair  = true
    auto_upgrade = true
  }

  node_config {
    preemptible  = false
    machine_type = "e2-standard-2" # 2 vCPU / 8GB

    labels = {
      workload = "app"
    }

    service_account = google_service_account.gke_service_account.email

    oauth_scopes = [
      "https://www.googleapis.com/auth/cloud-platform"
    ]

    workload_metadata_config {
      mode = "GKE_METADATA"
    }
  }

  # machine_type 無法 in-place 修改，需要先建新池再刪舊池
  lifecycle {
    create_before_destroy = true
  }
}

# 輸出值
output "kubernetes_cluster_name" {
  value       = google_container_cluster.primary.name
  description = "GKE Cluster Name"
}

output "kubernetes_cluster_host" {
  value       = google_container_cluster.primary.endpoint
  description = "GKE Cluster Host"
}

output "gcloud_connect_command" {
  value       = "gcloud container clusters get-credentials ${google_container_cluster.primary.name} --zone=${google_container_cluster.primary.location} --project=${var.project_id}"
  description = "Command to connect to the GKE cluster"
}

output "gcloud_set_project" {
  value       = "gcloud config set project ${var.project_id}"
  description = "Command to set the GCP project"
}
