# Lab 01.12 — AppProject restrito, ApplicationSet e ajustes globais do Argo CD

> **Domínio:** Argo CD (34%) — *AppProject (whitelists/blacklists, orphaned resources, sync windows, GPG), políticas do ApplicationSet, `directory.recurse`, `argocd-cm`, webhook, cluster `in-cluster`*.
> **Cobre as questões** dos simulados sobre `namespaceResourceBlacklist`, `clusterResourceWhitelist`, `orphanedResources`, `syncWindows`, `signatureKeys`, `applicationsSync`, gerador Pull Request, `directory.recurse`, `timeout.reconciliation`, `resource.exclusions`, `/api/webhook`, `argocd-manager`.
> **Tempo:** 50 min · **Status:** manifestos validados por schema; **não executado no cluster ainda**. As partes de referência (GPG, Pull Request) **não devem ser aplicadas**.

## Parte 1 — AppProject que bloqueia
```bash
kubectl create namespace restrito-app
kubectl apply -f appproject-restrito.yaml
kubectl apply -f app-restrito.yaml
argocd app sync restrito-app
```
Leia o `appproject-restrito.yaml`:
| Campo | Papel | Valor no lab |
|---|---|---|
| `sourceRepos` | repositórios permitidos | só o seu `capa-labs` |
| `destinations` | cluster + namespace permitidos | `restrito-*` |
| `clusterResourceWhitelist` | recursos **de cluster** permitidos (em projeto que não é o `default`, o padrão é negar tudo) | só `Namespace` |
| `namespaceResourceBlacklist` | recursos **de namespace** proibidos | `ResourceQuota` |
| `namespaceResourceWhitelist` | alternativa: só estes recursos de namespace são permitidos | — |

✔ **Veja:** o `ConfigMap` é criado, mas o `ResourceQuota` falha no sync com a mensagem de que o recurso não é permitido no projeto (o app fica com erro de sync). Apague `resourcequota.yaml` do Git e sincronize: fica Synced.
Troque o destino para um namespace fora de `restrito-*` e veja o Argo CD recusar a **destinação**.

## Parte 2 — `directory.recurse`
O Application aponta para um diretório de YAMLs simples. Por padrão só os arquivos da **raiz** entram; `manifests/sub/configmap-sub.yaml` fica de fora.
```bash
argocd app set restrito-app --directory-recurse     # = directory.recurse: true
argocd app sync restrito-app
kubectl -n restrito-app get cm                       # agora também restrito-config-sub
```
> `directory` só serve para YAML puro: se houver Kustomize/Helm/Jsonnet ali, a renderização falha.

## Parte 3 — Recursos órfãos (`orphanedResources`)
Um recurso **órfão** existe no namespace do projeto mas nenhuma Application do projeto o gerencia.
```bash
kubectl -n restrito-app create configmap solto --from-literal=x=1
argocd app get restrito-app                       # aviso de recurso órfão (warn: true)
```
Na UI, ligue o filtro **Show Orphaned**. Com `warn: false` o aviso some, mas os órfãos ainda aparecem na UI. Dá para ignorar itens por `kind`/`name` em `orphanedResources.ignore`.

## Parte 4 — Janelas de sync (`syncWindows`)
O projeto tem uma janela **deny** diária às 03:00 UTC por 1 h (`manualSync: false`).
```bash
argocd proj windows list restrito
argocd proj windows add restrito --kind allow --schedule "0 9 * * *" --duration 8h --applications "*"   # exemplo de janela allow (não é preciso criar)
```
| Ponto | Regra |
|---|---|
| `kind` | `allow` ou `deny` |
| `schedule` | cron; `duration` define o tamanho da janela |
| `deny` | bloqueia sync **automático**; só o `manualSync: true` libera o manual |
| `allow` | **só** permite sync dentro da janela (fora dela, bloqueia) |
| `--sync-overrun` | deixa um sync já iniciado continuar depois do fim da janela |
Quando a janela impede o sync, o Application mostra a mensagem de bloqueio.

## Parte 5 — Verificação de commits assinados (GPG)
`appproject-gpg.exemplo.yaml` só mostra a ideia: `signatureKeys` lista os IDs de chaves GPG confiáveis; o sync **só** é permitido para commits assinados por uma delas. Antes, a chave pública é cadastrada com `argocd gpg add`. Não aplique no lab: com commits sem assinatura o sync falha.

## Parte 6 — ApplicationSet: política e gerador de Pull Request
```bash
kubectl apply -f appset-create-only.yaml
argocd app list | grep politica           # politica-dev e politica-prod
```
`syncPolicy.applicationsSync` controla o que o controller pode fazer com as Applications geradas:
| Valor | Cria | Altera | Apaga |
|---|---|---|---|
| `sync` (padrão) | sim | sim | sim |
| `create-update` | sim | sim | não |
| `create-delete` | sim | não | sim |
| `create-only` | sim | não | não |

Teste: mude o `path` no template do ApplicationSet com `create-only`; as Applications existentes **não** mudam. `preserveResourcesOnDeletion: true` faz o delete do ApplicationSet **não** apagar os recursos implantados. Atenção: `create-only` não impede a exclusão em cascata por `ownerReferences` quando o próprio ApplicationSet é apagado.

`appset-pullrequest.exemplo.yaml` (só leitura) mostra o **Pull Request generator**: consulta a API do GitHub (GitHub, Gitea, Bitbucket Server) a cada `requeueAfterSeconds` (padrão 30 min) e gera **uma Application por PR aberto** (filtro por `labels`); parâmetros como `number`, `branch` e `head_sha`. É o gerador para ambientes de preview.

## Parte 7 — Ajustes globais (`argocd-cm`)
```bash
kubectl -n argocd patch cm argocd-cm --type merge --patch-file argocd-cm-ajustes.patch.yaml
kubectl -n argocd rollout restart statefulset argocd-application-controller   # se o novo intervalo não valer de imediato
```
| Chave | Efeito |
|---|---|
| `timeout.reconciliation` | de quanto em quanto tempo o controller consulta o Git (padrão **3 min**); `timeout.reconciliation.jitter` espalha as consultas |
| `resource.exclusions` | lista de `apiGroups`/`kinds`/`clusters` que o Argo CD **ignora** totalmente; `resource.inclusions` faz o contrário |
| `webhook.github.secret` (e equivalentes no `argocd-secret`) | segredo compartilhado do webhook do provedor Git |

**Webhook:** em vez de reduzir o intervalo, configure o Git para chamar `https://<argocd>/api/webhook`; o Argo CD faz o refresh na hora do push. Limite o tamanho do payload com `webhook.maxPayloadSizeMB` (padrão 50).

**Cluster `in-cluster`:** o cluster onde o próprio Argo CD roda é registrado como `https://kubernetes.default.svc` com o nome `in-cluster`.
```bash
argocd cluster list
```
Para **outros** clusters, `argocd cluster add <contexto>` cria a ServiceAccount **`argocd-manager`** no cluster de destino (com o ClusterRole/Binding) e guarda o token em um Secret `argocd.argoproj.io/secret-type: cluster`.

## O que memorizar
1. AppProject: `sourceRepos`, `destinations`, `clusterResourceWhitelist/Blacklist` (cluster), `namespaceResourceWhitelist/Blacklist` (namespace), `roles`, `syncWindows`, `orphanedResources`, `signatureKeys`.
2. Fora do projeto `default`, recursos de cluster são **negados** por padrão.
3. Janela `deny` bloqueia sync; `allow` só libera dentro dela; `manualSync` libera o manual; `--sync-overrun` deixa o sync terminar.
4. `signatureKeys` exige commits assinados por chaves GPG cadastradas.
5. `applicationsSync`: `sync`, `create-update`, `create-delete`, `create-only`.
6. Pull Request generator = uma Application por PR aberto.
7. `timeout.reconciliation` padrão 3 min; o webhook `/api/webhook` evita esperar.
8. `argocd cluster add` cria a ServiceAccount `argocd-manager`.

## Perguntas
1. Qual campo do AppProject bloqueia `ResourceQuota`?
2. O que `applicationsSync: create-only` impede o controller de fazer?
3. Que endpoint recebe o webhook do Git no Argo CD?
4. Que ServiceAccount o `argocd cluster add` cria?

<details><summary>Respostas</summary>

1. `namespaceResourceBlacklist`.
2. Alterar e apagar Applications; só cria.
3. `/api/webhook`.
4. `argocd-manager`.
</details>

## Limpeza
```bash
kubectl delete -f appset-create-only.yaml --ignore-not-found
argocd app delete restrito-app -y; kubectl delete appproject restrito -n argocd
kubectl delete ns restrito-app politica-dev politica-prod --ignore-not-found
kubectl -n argocd patch cm argocd-cm --type json -p '[{"op":"remove","path":"/data/timeout.reconciliation"},{"op":"remove","path":"/data/resource.exclusions"}]'
```
