#!/bin/sh
# Troca REPO_URL_PLACEHOLDER pela URL do seu repositório em todos os manifestos.
# Uso: sh scripts/set-repo.sh https://github.com/SEU_USUARIO/capa-labs.git
set -eu

URL="${1:-}"
if [ -z "$URL" ]; then
  echo "Uso: sh scripts/set-repo.sh https://github.com/SEU_USUARIO/capa-labs.git" >&2
  exit 1
fi
case "$URL" in
  https://*|http://*|git@*) ;;
  *) echo "URL inválida: $URL" >&2; exit 1 ;;
esac

# raiz do repositório = pasta acima de scripts/
ROOT="$(cd "$(dirname "$0")/.." && pwd)"
cd "$ROOT"

# find + grep -l (o grep do BusyBox/Alpine não tem --include)
FILES="$(find . -name '*.yaml' -type f ! -path './.git/*' ! -path './scripts/*' \
  -exec grep -l 'REPO_URL_PLACEHOLDER' {} + 2>/dev/null || true)"
if [ -z "$FILES" ]; then
  echo "Nenhum REPO_URL_PLACEHOLDER encontrado (já foi substituído?)."
  exit 0
fi

for f in $FILES; do
  # '|' como delimitador porque a URL contém '/'
  sed -i "s|REPO_URL_PLACEHOLDER|$URL|g" "$f"
  echo "ok  $f"
done
echo "Pronto. Faça: git add . && git commit -m 'set repo url' && git push"
