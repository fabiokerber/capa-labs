#!/bin/sh
# Valida na VM Alpine os pontos que os labs assumem. SOMENTE LEITURA:
# usa uma pasta temporaria e nao altera o cluster nem os ficheiros do repositorio.
# Uso (na raiz do repositorio, como utilizador ops):
#   sh scripts/validar-alpine.sh | tee /tmp/validacao.txt
# Depois cole o conteudo de /tmp/validacao.txt no chat.
# Escrito so com opcoes que o grep/sed/find do BusyBox aceitam.

ROOT="$(cd "$(dirname "$0")/.." && pwd)"
TMP="$(mktemp -d)"
trap 'rm -rf "$TMP"' EXIT
OK=0; FAIL=0; WARN=0

ok()   { OK=$((OK + 1));     echo "[OK]      $*"; }
fail() { FAIL=$((FAIL + 1)); echo "[FALHOU]  $*"; }
warn() { WARN=$((WARN + 1)); echo "[AVISO]   $*"; }
sec()  { echo; echo "== $* =="; }
have() { command -v "$1" >/dev/null 2>&1; }

export KUBECONFIG="${KUBECONFIG:-$HOME/.kube/config}"

sec "1. Sistema"
. /etc/os-release 2>/dev/null
if [ "${ID:-}" = "alpine" ]; then ok "Alpine Linux ${VERSION_ID:-?}"; else fail "ID=${ID:-desconhecido} (esperado: alpine)"; fi
if have busybox; then ok "$(busybox 2>&1 | head -n 1)"; else fail "busybox nao encontrado"; fi
echo "         shell: $(readlink /bin/sh 2>/dev/null || echo '?')   arquitetura: $(uname -m)"
if ! have apk; then echo "         grep: nao deu para saber (apk ausente)"; elif apk info -e grep >/dev/null 2>&1; then echo "         grep: GNU (pacote instalado)"; else echo "         grep: BusyBox (pacote grep nao instalado)"; fi

sec "2. Ferramentas usadas nos labs"
for C in kubectl k3s argocd argo kubectl-argo-rollouts git curl jq base64 openssl helm docker \
         awk sed find grep tar gunzip watch pkill free nano vi; do
    if have "$C"; then ok "$C"; else fail "$C nao encontrado"; fi
done

sec "3. Comportamento dos comandos (BusyBox)"
printf 'alfa\nBETA\ngama\n' > "$TMP/t.txt"
[ "$(grep -c -E 'alfa|gama' "$TMP/t.txt")" = "2" ] && ok "grep -E com alternancia" || fail "grep -E com alternancia"
[ "$(grep -i -E -A1 'beta' "$TMP/t.txt" | wc -l | tr -d ' ')" = "2" ] && ok "grep -i -E -A1" || fail "grep -i -E -A1"
grep -q 'alfa' "$TMP/t.txt" && ok "grep -q" || fail "grep -q"
if grep -rl alfa --include='*.txt' "$TMP" >/dev/null 2>&1; then warn "grep aceita --include (e GNU, o do BusyBox nao deveria)"; else ok "grep --include recusado, como esperado no BusyBox"; fi
mkdir -p "$TMP/d"; cp "$TMP/t.txt" "$TMP/d/a.yaml"
[ -n "$(find "$TMP/d" -name '*.yaml' -type f -exec grep -l alfa {} + 2>/dev/null)" ] && ok "find -exec grep -l {} +" || fail "find -exec grep -l {} +"
cp "$TMP/t.txt" "$TMP/s.txt"; sed -i -E 's|alfa|ALFA|' "$TMP/s.txt" 2>/dev/null
[ "$(head -n 1 "$TMP/s.txt")" = "ALFA" ] && ok "sed -i -E" || fail "sed -i -E"
[ "$(echo 'VGVzdA==' | base64 -d 2>/dev/null)" = "Test" ] && ok "base64 -d" || fail "base64 -d"
free -h >/dev/null 2>&1 && ok "free -h" || fail "free -h"
if have pkill; then pkill -f nenhum-processo-com-este-nome-xyz; [ $? -le 1 ] && ok "pkill -f (aceita a opcao)" || fail "pkill -f"; else fail "pkill ausente"; fi
timeout 2 watch -n1 true >/dev/null 2>&1; [ $? -ne 127 ] && ok "watch -n1 (aceita a opcao)" || fail "watch -n1"

sec "4. Scripts e manifestos do repositorio ($ROOT)"
for S in "$ROOT"/scripts/*.sh "$ROOT"/00-preparacao/scripts/*.sh; do
    [ -f "$S" ] || continue
    if sh -n "$S" 2>/dev/null; then ok "sintaxe sh: ${S#"$ROOT"/}"; else fail "sintaxe sh: ${S#"$ROOT"/}"; fi
done
LEFT="$(find "$ROOT" -name '*.yaml' -type f ! -path '*/.git/*' ! -path '*/scripts/*' -exec grep -l REPO_URL_PLACEHOLDER {} + 2>/dev/null | wc -l | tr -d ' ')"
[ "$LEFT" = "0" ] && ok "nenhum REPO_URL_PLACEHOLDER nos .yaml" || fail "$LEFT ficheiro(s) .yaml ainda com REPO_URL_PLACEHOLDER (rode scripts/set-repo.sh)"
# teste funcional do set-repo.sh numa copia temporaria
if [ -f "$ROOT/scripts/set-repo.sh" ]; then
    mkdir -p "$TMP/r/scripts" "$TMP/r/x"
    cp "$ROOT/scripts/set-repo.sh" "$TMP/r/scripts/"
    printf 'repoURL: REPO_URL_PLACEHOLDER\n' > "$TMP/r/x/app.yaml"
    sh "$TMP/r/scripts/set-repo.sh" https://github.com/teste/repo.git >/dev/null 2>&1
    grep -q 'https://github.com/teste/repo.git' "$TMP/r/x/app.yaml" && ok "set-repo.sh substitui o marcador (copia temporaria)" || fail "set-repo.sh nao substituiu o marcador"
fi

sec "5. Git"
[ -n "$(git config user.name 2>/dev/null)" ] && ok "user.name = $(git config user.name)" || warn "user.name nao configurado"
[ -n "$(git config user.email 2>/dev/null)" ] && ok "user.email = $(git config user.email)" || warn "user.email nao configurado"
git -C "$ROOT" log --format='         %h %an <%ae> %s' -n 5 2>/dev/null

sec "6. Rede"
IP="$(ip -4 -o addr show eth0 2>/dev/null | awk '{print $4}' | cut -d/ -f1 | head -n 1)"
[ "$IP" = "192.168.56.105" ] && ok "eth0 = $IP" || warn "eth0 = ${IP:-sem IP} (os labs assumem 192.168.56.105)"
DEF="$(ip route 2>/dev/null | awk '/^default/ {print $5}' | head -n 1)"
[ "$DEF" = "eth1" ] && ok "rota padrao por eth1" || warn "rota padrao por ${DEF:-nenhuma}"

sec "7. Cluster"
if have kubectl && kubectl get nodes >/dev/null 2>&1; then
    kubectl get nodes --no-headers 2>/dev/null | grep -qw Ready && ok "node Ready" || fail "node nao esta Ready"
    echo "         $(kubectl get nodes --no-headers 2>/dev/null | awk '{print $1, $2, $5}')"
    BAD="$(kubectl get pods -A --no-headers 2>/dev/null | grep -v -E 'Running|Completed' | wc -l | tr -d ' ')"
    [ "$BAD" = "0" ] && ok "todos os pods Running/Completed" || { fail "$BAD pod(s) fora de Running/Completed:"; kubectl get pods -A --no-headers | grep -v -E 'Running|Completed'; }
    NP="$(kubectl -n argocd get svc argocd-server -o jsonpath='{.spec.ports[*].nodePort}' 2>/dev/null)"
    echo "$NP" | grep -qw 30443 && ok "argocd-server NodePort 30443" || warn "argocd-server NodePort = '${NP:-ausente}' (esperado: 30443)"
    NPW="$(kubectl -n argo get svc argo-server -o jsonpath='{.spec.ports[*].nodePort}' 2>/dev/null)"
    echo "$NPW" | grep -qw 30746 && ok "argo-server NodePort 30746" || warn "argo-server NodePort = '${NPW:-ausente}' (esperado: 30746; ignore se o Workflows ainda nao foi instalado)"
    for CRD in applications.argoproj.io rollouts.argoproj.io workflows.argoproj.io eventsources.argoproj.io; do
        kubectl get crd "$CRD" >/dev/null 2>&1 && ok "CRD $CRD" || warn "CRD $CRD ausente (componente ainda nao instalado?)"
    done
else
    fail "kubectl nao fala com o cluster (KUBECONFIG=$KUBECONFIG)"
fi

sec "8. Versoes"
have kubectl && echo "         kubectl:  $(kubectl version --client 2>/dev/null | head -n 1)"
have argocd && echo "         argocd:   $(argocd version --client --short 2>/dev/null | head -n 1)"
have argo && echo "         argo:     $(argo version --short 2>/dev/null | head -n 1)"
have kubectl-argo-rollouts && echo "         rollouts: $(kubectl-argo-rollouts version 2>/dev/null | head -n 1)"
have k3s && echo "         k3s:      $(k3s --version 2>/dev/null | head -n 1)"

sec "9. Imagem do lab de Events (precisa de internet)"
if have curl; then
    if curl -fsS -m 20 "https://hub.docker.com/v2/repositories/apachepulsar/pulsar/tags/3.3.3" 2>/dev/null | grep -q '"name"'; then
        ok "apachepulsar/pulsar:3.3.3 existe no Docker Hub"
    else
        warn "nao confirmei apachepulsar/pulsar:3.3.3 (tag inexistente ou sem acesso a hub.docker.com)"
    fi
fi

echo
echo "Resumo: $OK ok, $FAIL falhou, $WARN aviso(s)"
