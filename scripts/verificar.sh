#!/bin/sh
# Confere se o ambiente esta pronto para o proximo lab. SOMENTE LEITURA: nao instala nem altera nada.
# Uso (como utilizador ops, em qualquer pasta):
#   sh scripts/verificar.sh              # base + Argo CD (o que ja esta instalado)
#   sh scripts/verificar.sh base         # VM, K3s, memoria, ferramentas
#   sh scripts/verificar.sh argocd
#   sh scripts/verificar.sh workflows
#   sh scripts/verificar.sh rollouts
#   sh scripts/verificar.sh events
#   sh scripts/verificar.sh tudo         # todos, mostrando o que ainda nao esta instalado
# Resultado final: PRONTO ou NAO PRONTO (codigo de saida 0 ou 1).
# Escrito so com opcoes que o BusyBox (Alpine) aceita.

export KUBECONFIG="${KUBECONFIG:-$HOME/.kube/config}"
LAB_IP="$(ip -4 -o addr show eth0 2>/dev/null | awk '{print $4}' | cut -d/ -f1 | head -n1)"
[ -n "$LAB_IP" ] || LAB_IP="192.168.56.105"
OK=0; FAIL=0; WARN=0; NOTINST=0

ok()   { OK=$((OK + 1));     echo "  [OK]      $*"; }
fail() { FAIL=$((FAIL + 1)); echo "  [FALHOU]  $*"; }
warn() { WARN=$((WARN + 1)); echo "  [AVISO]   $*"; }
sec()  { echo; echo "== $* =="; }
have() { command -v "$1" >/dev/null 2>&1; }

# todos os deployments de um namespace com READY completo (ex.: 1/1)
deploys_ready() {
    NS="$1"
    OUT="$(kubectl -n "$NS" get deploy --no-headers 2>/dev/null)"
    [ -n "$OUT" ] || { fail "nenhum deployment em $NS"; return; }
    BAD="$(echo "$OUT" | awk '{split($2,a,"/"); if (a[1] != a[2] || a[2] == 0) print $1" ("$2")"}')"
    N="$(echo "$OUT" | wc -l | tr -d ' ')"
    if [ -z "$BAD" ]; then ok "$N deployment(s) de $NS prontos"; else fail "deployment fora do ar em $NS: $BAD"; fi
}

# pods do namespace que nao estao Running/Completed
pods_ok() {
    NS="$1"
    BAD="$(kubectl -n "$NS" get pods --no-headers 2>/dev/null | awk '$3 != "Running" && $3 != "Completed" {print $1" ("$3")"}')"
    if [ -z "$BAD" ]; then ok "pods de $NS: todos Running/Completed"; else fail "pods com problema em $NS: $BAD"; fi
}

crd() { if kubectl get crd "$1" >/dev/null 2>&1; then ok "CRD $1"; else fail "CRD $1 ausente"; fi; }

nodeport() { # ns svc porta-do-service esperado
    P="$(kubectl -n "$1" get svc "$2" -o jsonpath="{.spec.ports[?(@.port==$3)].nodePort}" 2>/dev/null)"
    if [ "$P" = "$4" ]; then ok "Service $2 exposto no NodePort $4"; else fail "Service $2: NodePort ${P:-nenhum} (esperado $4)"; fi
}

installed() { # ns componente-para-o-script
    if kubectl get ns "$1" >/dev/null 2>&1; then return 0; fi
    NOTINST=$((NOTINST + 1))
    echo "  [AINDA NAO INSTALADO]  instale com:  sh 03-argo.sh $2   (na pasta 00-preparacao/scripts)"
    return 1
}

c_base() {
    sec "Base: VM, K3s, memoria e ferramentas"
    for C in kubectl argocd argo kubectl-argo-rollouts git curl jq helm; do
        if have "$C"; then ok "ferramenta $C"; else fail "ferramenta $C nao encontrada"; fi
    done
    if ! have kubectl; then return; fi
    if kubectl get nodes >/dev/null 2>&1; then
        R="$(kubectl get nodes --no-headers | awk '$2 == "Ready"' | wc -l | tr -d ' ')"
        T="$(kubectl get nodes --no-headers | wc -l | tr -d ' ')"
        if [ "$R" = "$T" ] && [ "$T" -ge 1 ]; then ok "no(s) Ready: $R de $T"; else fail "nos Ready: $R de $T (kubectl get nodes)"; fi
    else
        fail "kubectl nao fala com o cluster (use: exec sh -l   para carregar o KUBECONFIG)"; return
    fi
    BAD="$(kubectl get pods -A --no-headers 2>/dev/null | awk '$4 != "Running" && $4 != "Completed" {print $1"/"$2" ("$4")"}')"
    if [ -z "$BAD" ]; then ok "todos os pods do cluster Running/Completed"; else fail "pods com problema: $BAD"; fi
    AV="$(free -m 2>/dev/null | awk '/^Mem:/ {print $NF}')"
    case "$AV" in
        ''|*[!0-9]*) warn "nao consegui ler a memoria disponivel (rode: free -m)" ;;
        *) if [ "$AV" -ge 3000 ]; then ok "memoria disponivel: $AV MiB"; else warn "memoria disponivel baixa: $AV MiB (feche o que nao usa ou desinstale um componente)"; fi ;;
    esac
    echo "  [info]    IP do eth0: $LAB_IP"
}

c_argocd() {
    sec "Argo CD"
    installed argocd argocd || return
    deploys_ready argocd
    ST="$(kubectl -n argocd get statefulset argocd-application-controller -o jsonpath='{.status.readyReplicas}' 2>/dev/null)"
    if [ "$ST" = "1" ]; then ok "application-controller (StatefulSet) pronto"; else fail "application-controller nao esta pronto"; fi
    nodeport argocd argocd-server 443 30443
    CODE="$(curl -sk -o /dev/null -w '%{http_code}' "https://$LAB_IP:30443/" 2>/dev/null)"
    if [ "$CODE" = "200" ]; then ok "UI responde em https://$LAB_IP:30443"; else fail "UI nao respondeu em https://$LAB_IP:30443 (codigo: ${CODE:-nenhum})"; fi
    if have argocd; then
        if argocd account get-user-info >/dev/null 2>&1; then
            ok "CLI autenticado ($(argocd account get-user-info 2>/dev/null | awk '/Username/ {print $2}'))"
        else
            warn "CLI sem login. Entre com:  argocd login $LAB_IP:30443 --username admin --insecure --password \"\$(argocd admin initial-password -n argocd | head -n 1)\""
        fi
    fi
}

c_workflows() {
    sec "Argo Workflows"
    installed argo workflows || return
    deploys_ready argo
    crd workflows.argoproj.io
    crd workflowtemplates.argoproj.io
    nodeport argo argo-server 2746 30746
    if have argo; then ok "CLI argo: $(argo version 2>/dev/null | awk '/argo:/ {print $2}')"; fi
}

c_rollouts() {
    sec "Argo Rollouts"
    installed argo-rollouts rollouts || return
    deploys_ready argo-rollouts
    crd rollouts.argoproj.io
    crd analysistemplates.argoproj.io
    if have kubectl-argo-rollouts; then ok "plugin: $(kubectl argo rollouts version 2>/dev/null | awk '/kubectl-argo-rollouts:/ {print $2}')"; fi
}

c_events() {
    sec "Argo Events"
    if ! kubectl get crd workflows.argoproj.io >/dev/null 2>&1; then
        NOTINST=$((NOTINST + 1)); echo "  [PRE-REQUISITO]  instale primeiro o Workflows:  sh 03-argo.sh workflows"; return
    fi
    installed argo-events events || return
    deploys_ready argo-events
    crd eventsources.argoproj.io
    crd sensors.argoproj.io
    crd eventbus.argoproj.io
    if kubectl -n argo-events get eventbus default >/dev/null 2>&1; then ok "EventBus default existe"; else fail "EventBus default ausente (o 03-argo.sh events cria)"; fi
    pods_ok argo-events
}

WHAT="${1:-padrao}"
echo "Verificacao do ambiente (somente leitura)   alvo: $WHAT"
case "$WHAT" in
    padrao)    c_base; c_argocd ;;
    base)      c_base ;;
    argocd)    c_base; c_argocd ;;
    workflows) c_base; c_argocd; c_workflows ;;
    rollouts)  c_base; c_argocd; c_rollouts ;;
    events)    c_base; c_argocd; c_workflows; c_events ;;
    tudo)      c_base; c_argocd; c_workflows; c_rollouts; c_events ;;
    *) echo "uso: sh $0 [base|argocd|workflows|rollouts|events|tudo]"; exit 2 ;;
esac

echo
echo "== Resumo =="
echo "  $OK ok, $FAIL falhou, $WARN aviso(s), $NOTINST componente(s) ainda nao instalado(s)"
if [ "$FAIL" -eq 0 ] && { [ "$NOTINST" -eq 0 ] || [ "$WHAT" = "tudo" ] || [ "$WHAT" = "padrao" ]; }; then
    echo "  >>> PRONTO para seguir com o lab."
    [ "$WARN" -eq 0 ] || echo "      (leia os avisos acima; nao impedem o lab)"
    exit 0
fi
echo "  >>> NAO PRONTO: resolva os itens [FALHOU] / [AINDA NAO INSTALADO] acima e rode de novo."
exit 1
