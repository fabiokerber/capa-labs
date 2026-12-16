# Lab 01.04 — AppProject e ApplicationSet

> **Domínio:** Argo CD (34%) — *Projects (restrições), ApplicationSet generators (list, git), templating*.
> **Tempo:** 30–40 min · **Memória extra:** ~40 MiB · **Pré-requisito:** Lab 01.03 (reutiliza os overlays Kustomize).
> **Status:** validado por sintaxe/schema; não executado no cluster.

## Objetivo
1. Criar um **AppProject** que limita *de onde* (repos) e *para onde* (namespaces/cluster) os apps podem ir.
2. Gerar **vários Applications a partir de um único manifesto** com um **ApplicationSet**.

## Parte A — AppProject
```bash
kubectl apply -n argocd -f appproject.yaml
argocd proj get lab-project
```
Pontos do `appproject.yaml`: `sourceRepos` (lista de repositórios permitidos), `destinations` (cluster + namespaces `appset-*`), `clusterResourceWhitelist` (somente `Namespace`, necessário para `CreateNamespace`).

**Experimento — violar o projeto:**
```bash
argocd app create teste-proibido --project lab-project \
  --repo https://github.com/argoproj/argocd-example-apps.git --path guestbook \
  --dest-server https://kubernetes.default.svc --dest-namespace default
```
Resultado esperado: erro de permissão — o repositório e/ou o namespace `default` **não estão permitidos** no projeto.

## Parte B — ApplicationSet com *list generator*
```bash
kubectl apply -n argocd -f appset-list.yaml
argocd app list | grep appset
kubectl get applicationset -n argocd
```
Gera `appset-dev` e `appset-prod` (cada elemento da lista vira um Application) usando `{{env}}` no template.

**Experimentos:**
1. Adicione um terceiro elemento (`env: staging`) com o overlay correspondente → um novo Application aparece **sozinho**.
2. Remova um elemento → o Application é **removido** (política padrão `sync` do ApplicationSet).
3. Edite o Application gerado manualmente (ex.: mude o `targetRevision`) → o controller do ApplicationSet **reverte** (o ApplicationSet é a fonte da verdade).

## Parte C — *git directory generator* (opcional)
`appset-git-dirs.yaml` cria um app para **cada subdiretório** de `kustomize/overlays/*`. Adicionar uma pasta nova no Git cria um app novo (padrão "app-of-apps" moderno).

> ⚠️ Antes de aplicar a Parte C apague a Parte B (`kubectl delete -f appset-list.yaml`) para não haver nomes duplicados.

## Perguntas
1. O que é um *generator*? Cite 4. (List, Cluster, Git (directories/files), Matrix, Merge, SCM Provider, Pull Request…)
2. Qual a sintaxe de template padrão do ApplicationSet? (`{{param}}` — Go template é opcional via `goTemplate: true`)
3. Qual a diferença entre ApplicationSet e app-of-apps?
4. O que acontece com os Applications gerados se o ApplicationSet for apagado? (por padrão são removidos; `preserveResourcesOnDeletion`)

## Limpeza
```bash
kubectl delete -n argocd -f appset-list.yaml --ignore-not-found
kubectl delete -n argocd -f appset-git-dirs.yaml --ignore-not-found
kubectl delete -n argocd -f appproject.yaml
```
