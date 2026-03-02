# =============================================================================
# Firewall Rules - GKE + GCE VM 管理架構
# =============================================================================

# -----------------------------------------------------------------------------
# Variables
# -----------------------------------------------------------------------------

variable "gcp_iap_ip_ranges" {
  description = "GCP IAP IP ranges (for SSH via IAP tunnel)"
  type        = list(string)
  default     = ["35.235.240.0/20"]
}

variable "whitelist_ip" {
  description = "白名單 IP（透過 tfvars 注入，不要寫在這裡）"
  type        = list(string)
}

variable "subnet_cidr_ranges" {
  description = "VPC 內部子網段，用於 GKE Node / DB VM 之間互通"
  type        = list(string)
  default     = ["172.16.0.0/24", "172.16.1.0/24", "172.16.2.0/24"]
}

# -----------------------------------------------------------------------------
# 1. SSH - 允許 IAP 和白名單 IP 連線
# -----------------------------------------------------------------------------
resource "google_compute_firewall" "allow-ssh" {
  name        = "${var.project_name}-allow-ssh"
  description = "允許透過 IAP tunnel 或白名單 IP SSH 進 GCE VM"
  network     = google_compute_network.vpc_network.self_link

  allow {
    protocol = "icmp"
  }

  allow {
    protocol = "tcp"
    ports    = ["22"]
  }

  source_ranges = concat(
    var.gcp_iap_ip_ranges,
    var.whitelist_ip,
  )

  target_tags = ["${var.project_name}-ssh"]
}

# -----------------------------------------------------------------------------
# 2. 內部互通 - 同 VPC 子網之間的通訊（GKE Node ↔ DB VM）
# -----------------------------------------------------------------------------
resource "google_compute_firewall" "allow-internal" {
  name        = "${var.project_name}-allow-internal"
  description = "允許 VPC 內部子網之間互通（GKE ↔ DB VM）"
  network     = google_compute_network.vpc_network.self_link

  allow {
    protocol = "icmp"
  }

  allow {
    protocol = "tcp"
    ports    = ["0-65535"]
  }

  allow {
    protocol = "udp"
    ports    = ["0-65535"]
  }

  source_ranges = var.subnet_cidr_ranges
}

# -----------------------------------------------------------------------------
# 3. 監控 & 測試服務 - 從白名單 IP 存取 VM 上的服務 port
#    適用場景：直接在 GCE VM 上跑服務，或測試用途
# -----------------------------------------------------------------------------
resource "google_compute_firewall" "allow-monitoring-services" {
  name        = "${var.project_name}-allow-monitoring-services"
  description = "允許白名單 IP 存取監控相關服務 port"
  network     = google_compute_network.vpc_network.self_link

  allow {
    protocol = "tcp"
    ports = [
      "3000-3020",  # Grafana (3000) / Tempo HTTP (3200 如需可加) / 測試用
      "5044",       # Logstash Beats input
      "5601",       # Kibana
      "9090",       # Prometheus
      "9093",       # Alertmanager
      "9100",       # Node Exporter
      "9200",       # Elasticsearch HTTP
      "9300",       # Elasticsearch transport
    ]
  }

  source_ranges = var.whitelist_ip
  target_tags   = ["${var.project_name}-monitoring"]
}

# -----------------------------------------------------------------------------
# 4. 資料庫 - 從白名單 IP 存取 DB VM
# -----------------------------------------------------------------------------
resource "google_compute_firewall" "allow-database" {
  name        = "${var.project_name}-allow-database"
  description = "允許白名單 IP 存取資料庫常用 port"
  network     = google_compute_network.vpc_network.self_link

  allow {
    protocol = "tcp"
    ports = [
      "3306",  # MySQL / MariaDB
      "5432",  # PostgreSQL
      "6379",  # Redis
      "27017", # MongoDB
    ]
  }

  source_ranges = var.whitelist_ip
  target_tags   = ["${var.project_name}-database"]
}