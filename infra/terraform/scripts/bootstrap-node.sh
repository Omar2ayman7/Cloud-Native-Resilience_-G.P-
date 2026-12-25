#!/usr/bin/env bash
# Run as root ON the private instance from a reviewed checkout of this repository.
set -Eeuo pipefail
[[ $EUID -eq 0 ]] || { echo 'Run as root on the private node.' >&2; exit 1; }
volume=${1:?Usage: bootstrap-node.sh vol-DATA_VOLUME_ID}
[[ $volume =~ ^vol-[0-9a-f]+$ ]] || exit 2
[[ $(hostname) == freshcart-node ]] || { echo 'Unexpected hostname; recovery requires freshcart-node.' >&2; exit 2; }
repo=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../../.." && pwd)
source "$repo/infra/terraform/scripts/versions.env"
cloud-init status --wait >/dev/null
# Nitro device names can change; locate by EBS serial, never by guessed /dev/nvme1n1.
serial=${volume//-/}
disk=$(lsblk -dn -o PATH,SERIAL | awk -v wanted="$serial" '$2 == wanted {print $1}')
[[ -b $disk ]] || { echo 'Expected data volume is not attached.' >&2; exit 1; }
fs=$(blkid -s TYPE -o value "$disk" || true)
if [[ -z $fs ]]; then
  [[ -z $(wipefs --no-act "$disk") ]] || { echo 'Unrecognized existing disk signatures; refusing to format.' >&2; exit 1; }
  mkfs.ext4 -L freshcart-data "$disk"
elif [[ $fs != ext4 ]]; then
  echo 'Expected ext4; refusing to alter existing data.' >&2; exit 1
fi
uuid=$(blkid -s UUID -o value "$disk")
mkdir -p /srv/freshcart /var/lib/rancher/k3s/server
if mountpoint -q /srv/freshcart; then
  [[ $(findmnt -n -o UUID /srv/freshcart) == "$uuid" ]] || { echo 'Wrong volume mounted.' >&2; exit 1; }
else
  if grep -q ' /srv/freshcart ' /etc/fstab; then
    grep -q "^UUID=$uuid /srv/freshcart " /etc/fstab || { echo 'fstab points to another volume.' >&2; exit 1; }
  else
    printf 'UUID=%s /srv/freshcart ext4 defaults 0 2\n' "$uuid" >> /etc/fstab
  fi
  mount /srv/freshcart
fi
mkdir -p /srv/freshcart/k3s-server /srv/freshcart/local-path
chmod 700 /srv/freshcart/k3s-server
# Preserve SQLite, token, encryption keys and certificates; images remain on root.
if ! mountpoint -q /var/lib/rancher/k3s/server; then
  [[ -z $(ls -A /var/lib/rancher/k3s/server) ]] || { echo 'Unmigrated K3s server state on root; refusing to hide it.' >&2; exit 1; }
  grep -q '^/srv/freshcart/k3s-server ' /etc/fstab || printf '%s\n' '/srv/freshcart/k3s-server /var/lib/rancher/k3s/server none bind,x-systemd.requires-mounts-for=/srv/freshcart 0 0' >> /etc/fstab
  mount /var/lib/rancher/k3s/server
fi
mkdir -p /etc/rancher/k3s /etc/systemd/system/k3s.service.d
cat >/etc/rancher/k3s/config.yaml <<'CONFIG'
node-name: freshcart-node
node-ip: 10.0.2.10
advertise-address: 10.0.2.10
write-kubeconfig-mode: '0600'
secrets-encryption: true
disable:
  - local-storage
default-local-storage-path: /srv/freshcart/local-path
tls-san:
  - 127.0.0.1
kubelet-arg:
  - container-log-max-size=10Mi
  - container-log-max-files=3
CONFIG
cat >/etc/systemd/system/k3s.service.d/data-volume.conf <<'UNIT'
[Unit]
RequiresMountsFor=/srv/freshcart /var/lib/rancher/k3s/server
[Service]
ExecStartPre=/usr/bin/mountpoint -q /srv/freshcart
ExecStartPre=/usr/bin/mountpoint -q /var/lib/rancher/k3s/server
UNIT
mkdir -p /var/lib/rancher/k3s/server/manifests
# Use the pinned K3s local-path manifest with Retain at creation. The stock
# local-storage addon is disabled so it cannot restore a Delete storage class.
install -m 644 "$repo/deploy/aws/k3s/local-storage.yaml" /var/lib/rancher/k3s/server/manifests/freshcart-local-storage.yaml
cat >/var/lib/rancher/k3s/server/manifests/traefik-config.yaml <<'TRAEFIK'
apiVersion: helm.cattle.io/v1
kind: HelmChartConfig
metadata:
  name: traefik
  namespace: kube-system
spec:
  valuesContent: |-
    service:
      spec:
        allocateLoadBalancerNodePorts: false
        externalTrafficPolicy: Local
    ports:
      web:
        forwardedHeaders:
          trustedIPs: ["10.0.1.10/32"]
      websecure:
        expose:
          default: false
TRAEFIK
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
curl -fL --retry 5 "https://github.com/k3s-io/k3s/releases/download/$K3S_VERSION/k3s" -o "$work/k3s"
printf '%s  %s\n' "$K3S_SHA256" "$work/k3s" | sha256sum -c -
install -m 755 "$work/k3s" /usr/local/bin/k3s
curl -fL --retry 5 "https://raw.githubusercontent.com/k3s-io/k3s/$K3S_VERSION/install.sh" -o "$work/install.sh"
printf '%s  %s\n' "$K3S_INSTALL_SHA256" "$work/install.sh" | sha256sum -c -
INSTALL_K3S_SKIP_DOWNLOAD=true INSTALL_K3S_SKIP_START=true INSTALL_K3S_EXEC=server bash "$work/install.sh"
systemctl daemon-reload
systemctl enable --now k3s
export KUBECONFIG=/etc/rancher/k3s/k3s.yaml
for _attempt in $(seq 1 60); do
  kubectl get node freshcart-node >/dev/null 2>&1 && break
  sleep 5
done
kubectl wait node/freshcart-node --for=condition=Ready --timeout=300s
for _attempt in $(seq 1 60); do
  kubectl get storageclass local-path >/dev/null 2>&1 && break
  sleep 2
done
[[ $(kubectl get storageclass local-path -o jsonpath='{.reclaimPolicy}') == Retain ]] || { echo 'StorageClass is not Retain; stop and review existing storage before workloads.' >&2; exit 1; }
# Bootstrap Argo once; never let repeated bootstrap overwrite its live configuration.
if ! kubectl -n argocd get deployment argocd-server >/dev/null 2>&1; then
  kubectl create namespace argocd --dry-run=client -o yaml | kubectl apply -f -
  curl -fL --retry 5 "https://raw.githubusercontent.com/argoproj/argo-cd/$ARGOCD_VERSION/manifests/install.yaml" -o "$work/argocd.yaml"
  printf '%s  %s\n' "$ARGOCD_INSTALL_SHA256" "$work/argocd.yaml" | sha256sum -c -
  kubectl apply --server-side -n argocd -f "$work/argocd.yaml"
  kubectl apply -n argocd -f "$repo/deploy/aws/argocd-bootstrap/config.yaml"
  for component in argocd-server argocd-repo-server argocd-dex-server argocd-redis argocd-applicationset-controller argocd-notifications-controller; do
    kubectl -n argocd set resources deployment "$component" --requests=cpu=25m,memory=64Mi --limits=cpu=200m,memory=384Mi
  done
  kubectl -n argocd set resources statefulset argocd-application-controller --requests=cpu=100m,memory=256Mi --limits=cpu=500m,memory=768Mi
fi
kubectl -n argocd rollout status deployment/argocd-server --timeout=300s
printf '%s\n' 'K3s and Argo bootstrap complete. Provision secrets through the operator tunnel, then apply deploy/aws/argocd/*.yaml. Never commit kubeconfig or tokens.'
