# Lab 01.06 — Atualizar, fazer rollback e excluir um app (equivale ao *Lab 3.2, passos 5 a 7* do PDF oficial)

> **Domínio:** Argo CD (34%) — *History and Rollback, auto-sync, exclusão em cascata, finalizer, propagation policy*.
> **Tempo:** 40 min · **Status:** YAMLs validados por sintaxe; **não executado no seu cluster ainda**.
> **Pré-requisito:** repositório de labs publicado e `scripts/set-repo.sh` já executado (substitui `REPO_URL_PLACEHOLDER`).

O PDF usa a UI e o repositório `lftraining/LFS256-code` (imagem `liquidreply/argocd-example-app`). Aqui o mesmo fluxo roda no **seu** repositório, com `nginx` (mais leve) e comandos CLI **e** UI.

## Passo 1 — Criar e sincronizar
```bash
kubectl apply -f app.yaml
argocd app sync rollback-lab
kubectl -n rollback-lab get deploy rb-web -o jsonpath='{.spec.template.spec.containers[0].image}{"\n"}'   # nginx:1.25-alpine
```

## Passo 2 — Atualizar a imagem pelo Git
1. Edite `manifests/deployment.yaml`: `nginx:1.25-alpine` → `nginx:1.26-alpine`.
2. `git commit` e `git push`.
3. No Argo CD: **Refresh** (UI) ou `argocd app get rollback-lab --refresh`. Status: **OutOfSync**.
4. `argocd app sync rollback-lab` → **Synced**.

Dois jeitos de automatizar (PDF: *App Details → Enable Auto-Sync*):
```bash
argocd app set rollback-lab --sync-policy automated      # liga
argocd app set rollback-lab --sync-policy none           # desliga
```

## Passo 3 — Ver o histórico
```bash
argocd app history rollback-lab
```
Cada sync **bem-sucedido** vira uma linha com **ID** (0, 1, ...), data e **revisão (commit)**. UI: **History and Rollback**.

## Passo 4 — Rollback
```bash
argocd app rollback rollback-lab 0          # ID da linha com nginx:1.25
kubectl -n rollback-lab get deploy rb-web -o jsonpath='{.spec.template.spec.containers[0].image}{"\n"}'
argocd app get rollback-lab                 # OutOfSync! (o cluster agora difere do Git)
```
Pontos de atenção:
- **Rollback exige auto-sync desligado.** Com auto-sync ligado a UI pede para desativá-lo, e a CLI recusa.
- O rollback **não altera o Git**. O app fica `OutOfSync` porque o Git ainda tem a 1.26.
- Sem o ID, `argocd app rollback APP` volta à versão anterior.
- Opção `--prune` apaga recursos que não existiam naquela revisão.
- Para tornar o rollback permanente: `git revert` do commit ruim e sync.

## Passo 5 — Exclusão: as três políticas do PDF
| No PDF (UI) | Na CLI | O que acontece |
|---|---|---|
| **Foreground** | `argocd app delete APP --cascade --propagation-policy foreground` | apaga os recursos filhos **primeiro**, depois o Application |
| **Background** | `argocd app delete APP --cascade --propagation-policy background` | apaga o Application e o Kubernetes remove os filhos em seguida |
| **Do not touch** (non-cascade) | `argocd app delete APP --cascade=false` | apaga só o Application; os recursos **continuam** no cluster |

`--cascade` é o padrão do `argocd app delete`.

### Finalizer
A cascata via `kubectl delete` depende do finalizer no Application:
```yaml
metadata:
  finalizers:
  - resources-finalizer.argocd.argoproj.io              # foreground (padrão)
  # - resources-finalizer.argocd.argoproj.io/background # background
```
Experimento:
```bash
# A) sem finalizer: kubectl delete NÃO apaga os recursos
kubectl -n argocd delete app rollback-lab
kubectl -n rollback-lab get deploy          # continua lá (órfão)

# B) recrie, ponha o finalizer e apague
kubectl apply -f app.yaml && argocd app sync rollback-lab
kubectl -n argocd patch app rollback-lab -p '{"metadata":{"finalizers":["resources-finalizer.argocd.argoproj.io"]}}' --type merge
kubectl -n argocd delete app rollback-lab
kubectl -n rollback-lab get deploy          # sumiu
```
Compare com `01-gitops-basico/app.yaml`, que já traz o finalizer.

## Perguntas
1. O rollback funciona com `automated` ligado?
2. Depois do rollback, qual o *Sync Status*? Por quê?
3. Qual a diferença entre foreground, background e non-cascade?
4. Qual a política padrão de cascata do finalizer?

<details><summary>Respostas</summary>

1. Não; é preciso desligar o auto-sync.
2. `OutOfSync`: o rollback muda o cluster, não o Git.
3. Foreground apaga os filhos antes do pai; background apaga o pai e deixa o Kubernetes limpar depois; non-cascade deixa os filhos no cluster.
4. Foreground. O sufixo `/background` troca para background.
</details>

## Limpeza
```bash
argocd app delete rollback-lab --cascade -y
kubectl delete ns rollback-lab --ignore-not-found
```
