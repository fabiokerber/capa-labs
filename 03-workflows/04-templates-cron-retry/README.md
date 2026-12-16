# Lab 03.04 — WorkflowTemplate, CronWorkflow, retry, exit handler, suspend e resource

> **Domínio:** Argo Workflows (36%) — *WorkflowTemplate/ClusterWorkflowTemplate, templateRef, CronWorkflow, retryStrategy, onExit, suspend, resource template*.
> **Tempo:** 60 min · **Memória extra:** baixa (pods efêmeros).

## Parte A — WorkflowTemplate (reuso)
```bash
kubectl apply -n argo -f workflowtemplate.yaml
argo template list -n argo
argo submit -n argo --watch --from workflowtemplate/ola-template -p nome="Fabio"     # submete a partir do template
argo submit -n argo --watch usa-templateref.yaml                                      # chama o template DE DENTRO de outro Workflow
```
- **WorkflowTemplate** = definição **reutilizável** guardada no cluster (namespaced). **ClusterWorkflowTemplate** = idem, mas cluster-wide (`templateRef.clusterScope: true`).
- Duas formas de usar: `--from workflowtemplate/NOME` (Workflow inteiro) ou `templateRef` (um template específico dentro de outro Workflow).

## Parte B — CronWorkflow
```bash
kubectl apply -n argo -f cronworkflow.yaml
argo cron list -n argo
# espere 2 minutos
argo list -n argo
argo cron suspend -n argo hello-cron        # pausar
```
Campos importantes: `schedules` (lista de expressões cron; o campo antigo `schedule` foi removido no Argo Workflows v4.x — a validação com `argo lint` v4.1.7 acusa `unknown field`), `concurrencyPolicy` (`Allow|Forbid|Replace`), `startingDeadlineSeconds`, `successfulJobsHistoryLimit`, `failedJobsHistoryLimit`, `suspend`, `timezone`.

## Parte C — `retryStrategy` (`retry.yaml`)
O script falha "de propósito" nas primeiras tentativas (usa o número da tentativa em `{{retries}}`).
```bash
argo submit -n argo --watch retry.yaml
argo get -n argo @latest      # veja os nós (retry) e os resultados de cada tentativa
```
Campos: `limit`, `retryPolicy` (`Always|OnFailure|OnError|OnTransientError`), `backoff {duration, factor, maxDuration}`.

## Parte D — Exit handler (`exit-handler.yaml`)
`spec.onExit` aponta para um template que roda **sempre** no final (sucesso ou falha) — ideal para notificação/limpeza. Dentro dele há `{{workflow.status}}`.
```bash
argo submit -n argo --watch exit-handler.yaml
argo submit -n argo --watch exit-handler.yaml -p falhar=sim
```

## Parte E — `suspend` (`suspend.yaml`) — aprovação manual
```bash
argo submit -n argo suspend.yaml
argo get -n argo @latest                    # status Running, nó "aprovacao" Suspended
argo resume -n argo @latest                 # aprova -> continua
```
Com `suspend: {duration: 30s}` o resume é automático depois do tempo.

## Parte F — `resource` template (`resource-template.yaml`)
Cria/modifica/apaga **objetos do Kubernetes** a partir do workflow (sem container de kubectl). Precisa de permissão RBAC:
```bash
kubectl apply -n argo -f rbac-configmap.yaml
argo submit -n argo --watch resource-template.yaml
kubectl -n argo get cm criado-pelo-workflow -o yaml
kubectl -n argo delete cm criado-pelo-workflow
```

## Os tipos de template (decore!)
| Tipo | Para quê |
|---|---|
| `container` | roda um container |
| `script` | container + código inline (`source`) — habilita `outputs.result` |
| `resource` | operações em recursos K8s (`action: create/patch/apply/delete/get`) |
| `suspend` | pausa o workflow |
| `steps` / `dag` | orquestração (invocam outros templates) |
| `containerSet`, `http`, `plugin`, `data` | variantes (vários containers num pod; chamada HTTP; plugins; transformação de dados de artifacts) |

## Perguntas
1. Diferença entre `WorkflowTemplate` e `ClusterWorkflowTemplate`?
2. Que campo do `CronWorkflow` impede execuções sobrepostas? (`concurrencyPolicy: Forbid`)
3. `retryStrategy` fica no nível de…? (template; também pode haver `spec.retryStrategy` global no workflow)
4. Qual variável diz se o workflow terminou bem dentro do `onExit`? (`{{workflow.status}}`)
5. Qual comando destrava um `suspend`? (`argo resume`)

## Limpeza
```bash
argo cron delete -n argo hello-cron ; argo template delete -n argo ola-template ; argo delete -n argo --all
kubectl delete -n argo -f rbac-configmap.yaml --ignore-not-found
```
