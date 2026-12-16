# Lab 01.03 — Helm e Kustomize no Argo CD

> **Domínio:** Argo CD (34%) — *tool detection, Helm parameters/values, Kustomize overlays*.
> **Tempo:** 30–40 min · **Memória extra:** ~40 MiB. **Status:** validado por sintaxe; não executado no cluster.

## Objetivo
Ver que o Argo CD **renderiza** o template (Helm/Kustomize/plain YAML) e aplica o resultado: o cluster nunca recebe o chart, só os manifests gerados.

## Parte A — Kustomize com overlays (dev × prod)
```bash
kubectl apply -n argocd -f app-kustomize-dev.yaml
kubectl apply -n argocd -f app-kustomize-prod.yaml
kubectl -n kz-dev  get deploy,pod
kubectl -n kz-prod get deploy,pod
```
- `dev`: 1 réplica, `nameSuffix`-less, label `env=dev`.
- `prod`: 3 réplicas, label `env=prod`.
Ambos usam a **mesma base** (`kustomize/base`). O Argo CD detecta Kustomize pela presença de `kustomization.yaml`.

Para ver o que seria aplicado: `kubectl kustomize kustomize/overlays/prod` (se `kubectl` tiver kustomize embutido) ou `argocd app manifests kustomize-prod`.

## Parte B — Helm chart local
```bash
kubectl apply -n argocd -f app-helm.yaml
argocd app get helm-demo
kubectl -n helm-demo get deploy,svc
```
O chart (`helm-chart/`) tem um `values.yaml` com `replicaCount: 1` e `message`. O Application sobrescreve valores de duas formas:
```yaml
source:
  helm:
    parameters:
    - name: replicaCount
      value: "2"
    valuesObject:
      message: "olá do Argo CD"
```
**Experimentos:**
1. `argocd app set helm-demo -p replicaCount=3` → altera o **Application** (o parâmetro mora no objeto Application dentro do cluster, não no Git) e, com `automated`, o Deployment passa a 3 réplicas.
2. Mude `values.yaml` no Git → sync.
3. Observe: **não existe release Helm** (`helm list -A` está vazio!). O Argo CD usa só `helm template`. Isso é uma pegadinha clássica.

## Parte C — Extras cobrados nos simulados (Helm e Kustomize configurados no Application)
```bash
kubectl apply -n argocd -f app-helm-avancado.yaml -f app-multisource.yaml -f app-kustomize-avancado.yaml
argocd app sync helm-avancado helm-multisource kustomize-avancado
kubectl -n helm-avancado get deploy,cm -o wide
kubectl -n kz-avancado get deploy --show-labels            # av-hello, label tier=web, imagem nginx:1.28-alpine
```
| Arquivo | Campo novo | O que faz |
|---|---|---|
| `app-helm-avancado.yaml` | `helm.releaseName` | define o `.Release.Name` do template (padrão: nome da Application) |
| | `helm.skipCrds` | não instala os CRDs da pasta `crds/` do chart |
| | `helm.fileParameters` | cria um parâmetro com o **conteúdo de um arquivo** do repositório |
| `app-multisource.yaml` | `spec.sources` + `ref` | várias fontes; `$vals/...` lê um arquivo de values de **outra** fonte (chart de um lugar, values de outro) |
| `app-kustomize-avancado.yaml` | `kustomize.namePrefix/commonLabels/images` | ajusta o Kustomize pelo Application, sem mudar o Git; `images` usa `nome=nova-imagem` |

**Detecção da ferramenta:** o Argo CD trata o diretório como **Helm** se achar `Chart.yaml`, como **Kustomize** se achar `kustomization.yaml`, senão como **diretório de YAML** (`directory`, com `recurse` opcional).

Limpeza extra: `kubectl -n argocd delete app helm-avancado helm-multisource kustomize-avancado`.

## Perguntas
1. O Argo CD usa `helm install`? (não: `helm template` + apply)
2. Qual a ordem de precedência entre `values.yaml`, `valueFiles`, `values`/`valuesObject` e `parameters`? (`parameters` > `valuesObject` > `values` > `valueFiles` > `values.yaml` do chart — confirmado na doc do Argo CD v3.6.3)
3. Como o Argo CD decide que um diretório é Kustomize? (existe `kustomization.yaml`/`kustomization.yml`/`Kustomization`)
4. Hooks do Helm (`helm.sh/hook`) são respeitados? (mapeados para hooks do Argo CD: `pre-install`→PreSync etc.)

## Limpeza
```bash
kubectl -n argocd delete app kustomize-dev kustomize-prod helm-demo
```
