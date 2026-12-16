#!/bin/sh
# Prepara o Alpine para o lab CAPA: pacotes, cgroups, Docker, K3s e CLIs Argo.
# Uso (como root):  doas sh 02-base.sh
# Pode ser executado mais de uma vez.
set -eu

# ---- versoes (altere aqui se um laboratorio do curso pedir outra) ----
K3S_VERSION="v1.36.6+k3s1"     # K8s 1.36: testado pelo Argo CD 3.6 e Workflows 4.1
ARGOCD_VERSION="v3.6.3"
WORKFLOWS_VERSION="v4.1.7"
ROLLOUTS_VERSION="v1.10.2"
LAB_USER="${LAB_USER:-ops}"
# ----------------------------------------------------------------------

[ "$(id -u)" -eq 0 ] || { echo "Execute como root: doas sh $0"; exit 1; }
id "$LAB_USER" >/dev/null 2>&1 || { echo "Utilizador $LAB_USER nao existe"; exit 1; }

LAB_IP="$(ip -4 -o addr show eth0 | awk '{print $4}' | cut -d/ -f1 | head -n1)"
[ -n "$LAB_IP" ] || { echo "eth0 sem IP. Execute 01-rede.sh primeiro."; exit 1; }
grep -q '^iface eth0 inet static' /etc/network/interfaces || {
    echo "eth0 ainda esta em DHCP. Execute 01-rede.sh primeiro."; exit 1; }
echo "==> IP do lab: $LAB_IP"

echo "==> Repositorio community"
sed -i -E 's@^#[[:space:]]*(https?://.*/v[0-9]+\.[0-9]+/community)@\1@' /etc/apk/repositories
if ! grep -Eq '^[^#].*/community' /etc/apk/repositories; then
    MAIN="$(grep -m1 -E '^[^#].*/main/?$' /etc/apk/repositories)"
    echo "${MAIN%/main*}/community" >> /etc/apk/repositories
fi

echo "==> Pacotes"
apk update
apk upgrade
apk add bash bash-completion curl git jq make openssl nano htop \
    ca-certificates coreutils findutils util-linux iptables \
    helm docker docker-cli-buildx docker-cli-compose

echo "==> Kernel, cgroups e swap"
for M in br_netfilter overlay; do
    modprobe "$M"
    grep -qx "$M" /etc/modules || echo "$M" >> /etc/modules
done
cat > /etc/sysctl.d/90-k3s.conf <<EOF
net.ipv4.ip_forward = 1
net.bridge.bridge-nf-call-iptables = 1
fs.inotify.max_user_instances = 1024
fs.inotify.max_user_watches = 524288
EOF
sysctl -p /etc/sysctl.d/90-k3s.conf
rc-update add sysctl boot 2>/dev/null || true
sed -i -E 's@^#?rc_cgroup_mode=.*@rc_cgroup_mode="unified"@' /etc/rc.conf
grep -q '^rc_cgroup_mode=' /etc/rc.conf || echo 'rc_cgroup_mode="unified"' >> /etc/rc.conf
rc-update add cgroups default 2>/dev/null || true
rc-service cgroups start
swapoff -a
sed -i -E '/[[:space:]]swap[[:space:]]/d' /etc/fstab

echo "==> SSH: permitir tuneis (VS Code e dashboard do Rollouts)"
sed -i 's/^AllowTcpForwarding no/AllowTcpForwarding yes/' /etc/ssh/sshd_config
rc-service sshd restart

echo "==> Docker"
rc-update add docker default 2>/dev/null || true
rc-service docker status >/dev/null 2>&1 || rc-service docker start
addgroup "$LAB_USER" docker 2>/dev/null || true

echo "==> K3s $K3S_VERSION"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
K3S_URL_VERSION="$(echo "$K3S_VERSION" | sed 's/+/%2B/')"
curl -fsSL --retry 3 -o "$TMP/k3s-install.sh" \
    "https://raw.githubusercontent.com/k3s-io/k3s/$K3S_URL_VERSION/install.sh"
# NodePorts ficam so na rede host-only, fora da rede Wi-Fi da bridge.
INSTALL_K3S_VERSION="$K3S_VERSION" sh "$TMP/k3s-install.sh" server \
    --node-ip="$LAB_IP" \
    --flannel-iface=eth0 \
    --tls-san="$LAB_IP" \
    --kube-proxy-arg=nodeport-addresses=192.168.56.0/24

echo "==> A aguardar o node ficar Ready"
N=0
until k3s kubectl get nodes 2>/dev/null | grep -qw Ready; do
    N=$((N + 1))
    [ "$N" -le 60 ] || { echo "Node nao ficou Ready. Veja /var/log/k3s.log"; exit 1; }
    sleep 5
done

echo "==> CLIs Argo"
GH="https://github.com/argoproj"
curl -fL --retry 3 -o "$TMP/argocd" \
    "$GH/argo-cd/releases/download/$ARGOCD_VERSION/argocd-linux-amd64"
curl -fL --retry 3 -o "$TMP/argo.gz" \
    "$GH/argo-workflows/releases/download/$WORKFLOWS_VERSION/argo-linux-amd64.gz"
curl -fL --retry 3 -o "$TMP/kubectl-argo-rollouts" \
    "$GH/argo-rollouts/releases/download/$ROLLOUTS_VERSION/kubectl-argo-rollouts-linux-amd64"
gunzip "$TMP/argo.gz"
for BIN in argocd argo kubectl-argo-rollouts; do
    install -m 755 "$TMP/$BIN" "/usr/local/bin/$BIN"
done

echo "==> kubeconfig e atalhos para $LAB_USER"
HOME_DIR="$(awk -F: -v u="$LAB_USER" '$1==u {print $6}' /etc/passwd)"
mkdir -p "$HOME_DIR/.kube"
cp /etc/rancher/k3s/k3s.yaml "$HOME_DIR/.kube/config"
chown -R "$LAB_USER" "$HOME_DIR/.kube"
chmod 700 "$HOME_DIR/.kube"
chmod 600 "$HOME_DIR/.kube/config"
cat > /etc/profile.d/capa.sh <<'EOF'
[ -f "$HOME/.kube/config" ] && export KUBECONFIG="$HOME/.kube/config"
alias k=kubectl
EOF

echo
echo "Pronto. Saia e entre de novo (grupo docker e KUBECONFIG), depois:"
echo "  sh 03-argo.sh argocd"
