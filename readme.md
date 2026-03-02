# GKE Terraform

## 架構概覽

- **區域**：`asia-east1-c`（單一可用區）
- **網路**：Private Cluster，Master API 限白名單 IP
- **K8s 版本**：1.33+
- **Dataplane**：V2（Cilium eBPF）
- **Gateway API**：CHANNEL_STANDARD
- **Workload Identity**：已啟用

---

## Node Pools

### system-pool — 系統元件

- 機型：`e2-medium`（1 vCPU / 4GB）
- 節點數：1–2（autoscaling）
- Label：`workload=system`
- 用途：kube-system / Gateway / CoreDNS

### observability-pool — 可觀測性

- 機型：`e2-standard-2`（2 vCPU / 8GB）
- 節點數：1–2（autoscaling）
- Label：`workload=observability`
- Taint：`dedicated=observability:NoSchedule`
- 用途：ELK / Loki / Tempo / Prometheus

### app-pool — 應用程式

- 機型：`e2-standard-2`（2 vCPU / 8GB）
- 節點數：1–3（autoscaling）
- Label：`workload=app`
- 用途：應用程式（預設排程目標）

### 排程機制

- **label**（`workload=<pool>`）→ Pod 用 `nodeSelector` 選擇目標 node
- **taint**（`dedicated=<pool>:NoSchedule`）→ 阻擋沒有 toleration 的 Pod
- app-pool 無 taint，未指定 `nodeSelector` 的 Pod 預設排到此池

Pod 範例：

```yaml
nodeSelector:
  workload: observability
tolerations:
  - key: "dedicated"
    operator: "Equal"
    value: "observability"
    effect: "NoSchedule"
```

---

## 防火牆規則

- **allow-ssh** — SSH（IAP + 白名單 IP），目標：`<project>-ssh`
- **allow-internal** — VPC 子網內部互通
- **allow-monitoring-services** — 監控服務 port，目標：`<project>-monitoring`
- **allow-database** — 資料庫 port，目標：`<project>-database`

---

## 檔案結構

- `main.tf` — Provider & Terraform 設定
- `variables.tf` — 通用變數定義
- `gke.tf` — GKE 叢集 + Node Pools + Outputs
- `network.tf` — VPC / Subnet / Router / NAT
- `firewall.tf` — 防火牆規則 + 相關變數
- `iam.tf` — GKE Service Account + IAM 最小權限
- `init.tfvars` — 實際變數值（⚠️ 含敏感 IP，不進 Git）
- `init.tfvars.example` — 變數範例檔（可進 Git）

---

## 使用方式

```bash
# 1. 複製範例設定檔並填入實際值
cp init.tfvars.example init.tfvars

# 2. 初始化
terraform init

# 3. 預覽
terraform plan -var-file="init.tfvars"

# 4. 部署
terraform apply -var-file="init.tfvars"

# 5. 連線叢集
gcloud container clusters get-credentials <cluster-name> \
  --zone=asia-east1-c --project=<project-id>

# 6. 查看節點分佈
kubectl get nodes -L workload
```

---

## 注意事項

- `init.tfvars` 含敏感 IP，已被 `.gitignore` 排除，**勿 commit**
- IAM 採最小權限，新增 GCP 服務需更新 `iam.tf`
- 修改 IAM 角色後建議先 `terraform plan` 確認影響
