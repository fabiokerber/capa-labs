# Lab 01.01 — GitOps básico: Application, sync, drift, selfHeal e prune

> **Domínio:** Argo CD (34%) — *Application, sync status vs health status, automated sync, self-heal, prune, declarative vs imperative*.
> **Tempo:** 30–40 min · **Memória extra:** ~30 MiB.
> **Status:** YAML validado por sintaxe/schema do CRD; **não executado no seu cluster ainda**.

## Objetivo
Entender a diferença entre **Sync Status** (Git × cluster) e **Health Status** (o recurso está saudável?), e ver na prática o que `automated`, `selfHeal` e `prune` fazem.

## Preparação
```bash
# no repositório capa-labs já publicado (scripts/set-repo.sh executado)
kubectl apply -n argocd -f app.yaml
argocd app get gitops-basico
```
O app nasce **sem** sync automática. Resultado esperado: `Sync Status: OutOfSync`, `Health Status: Missing`.

## Passo 1 — Primeira sync (manual)
```bash
argocd app sync gitops-basico
kubectl -n gitops-basico get deploy,svc,pod
argocd app get gitops-basico        # Synced + Healthy
```
**Observe:** `Sync Status` e `Health Status` são **dois eixos independentes**. Um app pode estar `Synced` e `Degraded`, ou `OutOfSync` e `Healthy`.

## Passo 2 — Drift sem selfHeal (imperativo × declarativo)
```bash
kubectl -n gitops-basico scale deploy/web --replicas=3      # IMPERATIVO: fora do Git
argocd app get gitops-basico                                # OutOfSync! (diff em spec.replicas)
argocd app diff gitops-basico
```
O Argo CD **detecta** o drift mas **não corrige** (sync manual). Para corrigir: `argocd app sync gitops-basico`.

## Passo 3 — Ligar `automated` + `selfHeal`
```bash
argocd app set gitops-basico --sync-policy automated --self-heal
kubectl -n gitops-basico scale deploy/web --replicas=5
kubectl -n gitops-basico get deploy web -w                  # volta para 2 sozinho
```
**Conceito:** `automated` = aplica mudanças **do Git**; `selfHeal` = desfaz mudanças **no cluster**.

## Passo 4 — Mudança pelo Git (o jeito certo)
Edite `manifests/deployment.yaml` (`replicas: 3`), `git push` e espere (~3 min de polling) ou clique **Refresh** (`argocd app get gitops-basico --refresh`). O app converge sozinho.

## Passo 5 — `prune`
1. Sem prune: remova `manifests/service.yaml` do Git, push, sync → o Service **continua** no cluster (app fica OutOfSync com recurso "pruning required").
2. Ligue: `argocd app set gitops-basico --auto-prune` → o Service é removido.

## Perguntas
1. Qual a diferença entre `argocd app sync` e `kubectl apply -f`?
2. O que `Refresh` faz? E `Hard Refresh`?
3. Um Pod em `CrashLoopBackOff` com os manifests iguais ao Git: qual o Sync e o Health Status?
4. Por que `kubectl scale` é "imperativo" e o commit no Git é "declarativo"?

<details><summary>Respostas</summary>

1. `argocd app sync` aplica o que está **no Git** (estado desejado versionado) e atualiza o status do app; `kubectl apply` aplica um arquivo local sem passar por Git/Application.
2. Refresh compara Git × cluster (usa cache de manifests); Hard Refresh invalida o cache de manifests e re-renderiza.
3. `Synced` e `Degraded`.
4. Imperativo descreve **a ação** (escale agora); declarativo descreve **o estado desejado** e o controlador converge para ele.
</details>

## Limpeza
```bash
argocd app delete gitops-basico --cascade -y
```
