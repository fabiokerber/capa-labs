# Lab 01.11 — Opções de sync, `ignoreDifferences` e rastreio de recursos

> **Domínio:** Argo CD (34%) — *syncOptions, ignoreDifferences, RespectIgnoreDifferences, allowEmpty, managedNamespaceMetadata, IgnoreExtraneous, tracking-id*.
> **Cobre as questões** dos simulados sobre `ignoreDifferences` (campos `jsonPointers`, `jqPathExpressions`, `managedFieldsManagers`), `RespectIgnoreDifferences`, `PruneLast`, `ServerSideApply`, `ApplyOutOfSyncOnly`, `allowEmpty`, `compare-options: IgnoreExtraneous` e `application.resourceTrackingMethod`.
> **Tempo:** 45 min · **Status:** manifestos validados por schema; **não executado no cluster ainda**. Onde o comportamento vem da documentação e não de teste meu, está escrito "segundo a documentação".

## Passo 1 — Subir o app
```bash
kubectl apply -f app-opcoes.yaml          # REPO_URL_PLACEHOLDER já ajustada
argocd app get opcoes                     # Synced + Healthy; 2 réplicas
kubectl get ns opcoes --show-labels       # estudo=capa (managedNamespaceMetadata)
```
Leia o `app-opcoes.yaml`: cada opção tem um comentário com o que faz.

## Passo 2 — `ignoreDifferences`: três formas de apontar o campo
| Campo | Como aponta | Exemplo no arquivo |
|---|---|---|
| `jsonPointers` | caminho fixo | `/spec/replicas` |
| `jqPathExpressions` | expressão jq (alcança itens de lista) | `.spec.template.spec.containers[] \| select(.name == "web") \| .resources` |
| `managedFieldsManagers` | ignora os campos escritos por um gerenciador | `kube-controller-manager` |

Cada entrada também pode filtrar por `group`, `kind`, `name` e `namespace`. Pode ser definido **por aplicação** (`spec.ignoreDifferences`, como aqui) ou **globalmente** em `argocd-cm` (`resource.customizations.ignoreDifferences.<grupo_kind>`).

**Teste** (o caso clássico: um HPA mexe nas réplicas):
```bash
kubectl -n opcoes scale deploy opcoes-web --replicas=4
argocd app get opcoes --refresh          # continua Synced: as réplicas são ignoradas
kubectl -n opcoes get deploy opcoes-web  # 4, e o selfHeal NÃO volta para 2
```

## Passo 3 — `RespectIgnoreDifferences=true`
Por padrão o `ignoreDifferences` só vale na **comparação**; quando outro sync acontece, o Argo CD aplica o manifesto inteiro do Git e sobrescreve o campo ignorado. Com `RespectIgnoreDifferences=true` o campo ignorado também é preservado **durante o sync**.
```bash
# mude "versao 1" para "versao 2" em manifests/configmap.yaml, commit, push
argocd app get opcoes --refresh
kubectl -n opcoes get deploy opcoes-web     # ainda 4 réplicas
```
Agora remova `RespectIgnoreDifferences=true` do app (`argocd app set opcoes --sync-option '!RespectIgnoreDifferences=true'`), repita a mudança no Git e compare: o esperado é as réplicas voltarem a **2**. Só é útil junto com `ignoreDifferences`.

## Passo 4 — Outras opções de `syncOptions` e do `syncPolicy`
| Opção | O que faz | Como ver |
|---|---|---|
| `CreateNamespace=true` | cria o namespace de destino | `kubectl get ns opcoes` |
| `managedNamespaceMetadata` | põe `labels`/`annotations` no namespace criado (exige `CreateNamespace=true`) | `kubectl get ns opcoes -o yaml` |
| `PruneLast=true` | o prune acontece **por último**, depois dos demais recursos ficarem Healthy | apague um arquivo do Git e olhe a ordem no resultado do sync (UI) |
| `ServerSideApply=true` | aplica com *server-side apply*, útil para CRDs grandes e para evitar o limite da anotação `last-applied` | `kubectl get deploy opcoes-web -n opcoes -o yaml \| grep -A3 managedFields` |
| `ApplyOutOfSyncOnly=true` | aplica **somente** os recursos OutOfSync, poupando chamadas à API em apps grandes | — |
| `Replace=true` | usa `kubectl replace` (recria) em vez de `apply` | — |
| `Validate=false` | pula a validação do `kubectl` | — |
| `allowEmpty` (em `automated`) | permite que um sync automático **apague tudo** quando o Git ficou vazio; padrão `false` | ver abaixo |
| `retry` | repete o sync com *backoff* (`duration`, `factor`, `maxDuration`) | — |

**`allowEmpty` na prática:** crie uma cópia do app apontando para uma pasta sem arquivos. Com `allowEmpty: false` o Argo CD **recusa** o sync automático que removeria todos os recursos; com `true` ele apaga.

### Anotações por recurso (não confundir com as opções do app)
```yaml
argocd.argoproj.io/sync-options: Prune=false      # este recurso não é apagado no prune
argocd.argoproj.io/sync-options: Delete=false     # nem na exclusão do app
argocd.argoproj.io/compare-options: IgnoreExtraneous   # não entra no status Synced/OutOfSync
```

## Passo 5 — `IgnoreExtraneous` e `Prune=false`
O arquivo `manifests/configmap-gerado.yaml` simula um recurso gerado por ferramenta e já traz as duas anotações.
```bash
git rm manifests/configmap-gerado.yaml && git commit -m "remove gerado" && git push
argocd app get opcoes --refresh
kubectl -n opcoes get cm opcoes-gerado          # segundo a documentação: continua lá (Prune=false)
argocd app get opcoes                           # segundo a documentação: o app segue Synced (IgnoreExtraneous)
```
`IgnoreExtraneous` afeta **só o status de sync**; se o recurso estiver com a saúde ruim, o app fica Degraded do mesmo jeito.

## Passo 6 — Como o Argo CD sabe que um recurso é dele (rastreio)
```bash
kubectl -n opcoes get deploy opcoes-web -o yaml | grep tracking-id
```
Aparece `argocd.argoproj.io/tracking-id: opcoes:apps/Deployment:opcoes/opcoes-web` (formato `app:grupo/Kind:namespace/nome`).

| Valor de `application.resourceTrackingMethod` (em `argocd-cm`) | Efeito |
|---|---|
| `annotation` (**padrão**) | só a anotação `argocd.argoproj.io/tracking-id` |
| `annotation+label` | anotação para rastrear + label `app.kubernetes.io/instance` só informativa |
| `label` | método antigo: label `app.kubernetes.io/instance` (limite de 63 caracteres) |

```bash
kubectl -n argocd patch cm argocd-cm --type merge --patch-file argocd-cm-tracking.patch.yaml
argocd app sync opcoes
kubectl -n opcoes get deploy opcoes-web --show-labels      # app.kubernetes.io/instance=opcoes
```
Se a anotação de rastreio **não** referencia o recurso onde está (por exemplo, um recurso copiado), ele não afeta o status e não é apagado no prune.

## Extra — valores de `targetRevision`
Em fonte **Git**: um **branch**, uma **tag**, um **SHA de commit** ou `HEAD`. **Intervalos semver** (como `1.*`) valem para **repositórios de charts Helm**, não para Git. Teste: `argocd app set opcoes --revision <branch-ou-tag>` e `argocd app get opcoes` mostra a revisão acompanhada.

## O que memorizar
1. `ignoreDifferences` aceita `jsonPointers`, `jqPathExpressions` e `managedFieldsManagers`, filtrados por `group/kind/name/namespace`.
2. `RespectIgnoreDifferences=true` estende o ignore ao **sync**; sem ele só vale na comparação.
3. `PruneLast` = apagar por último. `ApplyOutOfSyncOnly` = aplicar só o que mudou. `ServerSideApply` = SSA. `Replace` = `kubectl replace`.
4. `allowEmpty` padrão **false**: impede sync automático que apagaria tudo.
5. `compare-options: IgnoreExtraneous` mexe no status de sync; `sync-options: Prune=false` impede o apagamento.
6. Rastreio padrão: **anotação** `argocd.argoproj.io/tracking-id`; `annotation+label` e `label` são alternativas.

## Perguntas
1. Qual opção faz o `ignoreDifferences` valer também durante o sync?
2. Que campo do `ignoreDifferences` aceita uma expressão jq?
3. O que faz `allowEmpty: false` num sync automático?
4. Qual é o método de rastreio padrão e que anotação usa?

<details><summary>Respostas</summary>

1. `RespectIgnoreDifferences=true`.
2. `jqPathExpressions`.
3. Recusa um sync que removeria todos os recursos do app.
4. `annotation`, com `argocd.argoproj.io/tracking-id`.
</details>

## Limpeza
```bash
kubectl -n argocd patch cm argocd-cm --type json -p '[{"op":"remove","path":"/data/application.resourceTrackingMethod"}]'
argocd app delete opcoes -y
```
