# Argo Events — labs (12% da prova, mas o tema que você acha mais difícil de gravar)

## A cadeia (decore)
```
EventSource  ──►  EventBus  ──►  Sensor  ──►  Trigger
 (escuta o       (barramento     (decide: depen-   (age: cria Workflow,
  mundo externo)  NATS/JetStream/  dências, filtros,  chama HTTP, etc.)
                  Kafka)           condições)
```
> **"A fonte avisa, o bus leva, o sensor decide, o trigger age."**
> O **Trigger é definido dentro do Sensor** — não é um recurso (CRD) separado.

| Recurso (CRD) | Papel | Exemplos de tipos/campos |
|---|---|---|
| `EventSource` | gera eventos a partir de fontes externas | webhook, calendar, github, gitlab, kafka, sns/sqs, minio, resource, file… |
| `EventBus` | transporta os eventos entre EventSources e Sensors | `nats` (native), `jetstream`, `kafka` — nome padrão: `default` |
| `Sensor` | `dependencies` (quais eventos esperar) + `filters` + `triggers` | `eventSourceName`, `eventName`, `filters`, `conditions` |
| Trigger | ação executada | `k8s` (create/patch/delete de qualquer objeto, ex.: Workflow), `argoWorkflow`, `http`, `slack`, `awsLambda`, `kafka`… |

## Pontos de atenção
- O Sensor roda com uma **ServiceAccount** (`spec.template.serviceAccountName`) que precisa de **RBAC** para criar o que o trigger cria.
- No nosso cluster o Argo Workflows é *namespaced* no `argo`, então o Workflow criado pelo trigger precisa de `metadata.namespace: argo` e a SA do Sensor (que vive em `argo-events`) precisa de permissão **no namespace `argo`** — é o arquivo `00-rbac-argo.yaml` do primeiro lab.
- Para passar dados do evento ao Workflow: `parameters:` do trigger (`src.dependencyName` + `src.dataKey` → `dest` no objeto criado).
- Webhook: o corpo da requisição fica em `body`; cabeçalhos em `header`. Filtros de dados usam `path: body.campo`.

## Labs
| Lab | Tema |
|---|---|
| 01-webhook-para-workflow | EventSource webhook → Sensor → Workflow com parâmetro vindo do corpo |
| 02-calendar-e-filtros | `calendar`, filtros de dados, dependências e **conditions** (E/OU) |

## Memória
EventBus nativo com 3 réplicas NATS (~100–150 MiB no total) + controller + EventSource/Sensor (~50 MiB). Se o cluster apertar, suba o Events **só** nos labs desta pasta (`sh 03-argo.sh events`) e desinstale os outros labs antes.

> Status: YAMLs validados por sintaxe; os CRDs do Argo Events são frouxos (`spec: type: object`), então **erros de campo só aparecem no cluster**. Nos CRDs frouxos a validação real acontece no controller: sempre confira `kubectl -n argo-events describe sensor <nome>` e `kubectl -n argo-events logs deploy/...` se algo não disparar.
