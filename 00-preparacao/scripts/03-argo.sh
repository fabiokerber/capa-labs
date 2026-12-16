#!/bin/sh
# Instala os componentes Argo no K3s, um de cada vez (acompanhando o curso).
# Uso (como utilizador ops):
#   sh 03-argo.sh argocd | workflows | rollouts | events | all | status
set -eu

# ---- mantenha iguais as versoes do 02-base.sh ----
ARGOCD_VERSION="v3.6.3"
WORKFLOWS_VERSION="v4.1.7"
ROLLOUTS_VERSION="v1.10.2"
EVENTS_VERSION="v1.9.11"
# --------------------------------------------------

export KUBECONFIG="${KUBECONFIG:-$HOME/.kube/config}"
RAW="https://raw.githubusercontent.com/argoproj"
LAB_IP="$(ip -4 -o addr show eth0 | awk '{print $4}' | cut -d/ -f1 | head -n1)"

ns() { kubectl create namespace "$1" --dry-run=client -o yaml | kubectl apply -f -; }
apply() { kubectl apply --server-side --force-conflicts "$@"; }
wait_ns() { kubectl -n "$1" wait --for=condition=Available deployment --all --timeout=600s; }

argocd_install() {
    ns argocd
    apply -n argocd -f "$RAW/argo-cd/$ARGOCD_VERSION/manifests/install.yaml"
    wait_ns argocd
    kubectl -n argocd rollout status statefulset/argocd-application-controller --timeout=600s
    kubectl -n argocd patch svc argocd-server -p \
        '{"spec":{"type":"NodePort","ports":[{"name":"http","port":80,"nodePort":30080},{"name":"https","port":443,"nodePort":30443}]}}'
    echo
    echo "Argo CD:  https://$LAB_IP:30443   utilizador: admin"
    echo "Senha inicial:"
    echo "  argocd admin initial-password -n argocd"
}

workflows_install() {
    ns argo
    # quick-start-minimal: inclui armazenamento S3 local para artifacts. So para lab.
    apply -n argo -f "https://github.com/argoproj/argo-workflows/releases/download/$WORKFLOWS_VERSION/quick-start-minimal.yaml"
    wait_ns argo
    kubectl -n argo patch svc argo-server -p \
        '{"spec":{"type":"NodePort","ports":[{"name":"web","port":2746,"nodePort":30746}]}}'
    echo
    echo "Argo Workflows:  https://$LAB_IP:30746"
}

rollouts_install() {
    ns argo-rollouts
    apply -n argo-rollouts -f "$RAW/argo-rollouts/$ROLLOUTS_VERSION/manifests/install.yaml"
    wait_ns argo-rollouts
    echo
    echo "Argo Rollouts instalado. Teste: kubectl argo rollouts version"
}

events_install() {
    kubectl get crd workflows.argoproj.io >/dev/null 2>&1 || {
        echo "Instale primeiro o Workflows: sh $0 workflows"; exit 1; }
    ns argo-events
    apply -f "$RAW/argo-events/$EVENTS_VERSION/manifests/install.yaml"
    wait_ns argo-events
    apply -n argo-events -f "$RAW/argo-events/$EVENTS_VERSION/examples/eventbus/native.yaml"
    apply -n argo-events -f "$RAW/argo-events/$EVENTS_VERSION/examples/rbac/sensor-rbac.yaml"
    apply -n argo-events -f "$RAW/argo-events/$EVENTS_VERSION/examples/rbac/workflow-rbac.yaml"
    echo
    echo "Argo Events instalado. Veja: kubectl -n argo-events get pods"
}

status() {
    kubectl get nodes -o wide
    kubectl get pods -A
    free -h
    df -h /
}

case "${1:-}" in
    argocd)    argocd_install ;;
    workflows) workflows_install ;;
    rollouts)  rollouts_install ;;
    events)    events_install ;;
    all)       argocd_install; workflows_install; rollouts_install; events_install ;;
    status)    status ;;
    *) echo "Uso: sh $0 argocd|workflows|rollouts|events|all|status"; exit 1 ;;
esac
