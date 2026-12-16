# Lab 04.04 — EventBus nomeado, webhook com autenticação e `submit-from`

> **Domínio:** Argo Events (12%) — *`eventBusName`, EventBus `default`, `authSecret` no webhook, formato do evento (`body`/`header`), trigger `argoWorkflow` com `submit-from`, onde ficam os triggers*.
> **Cobre as questões** dos simulados sobre `eventBusName`, `authSecret`, `submit-from`, `body.*`/`header.*`, CloudEvents e `spec.triggers`.
> **Tempo:** 40 min · **Pré-requisitos:** lab 04.01 (SA `operate-workflow-sa` e `00-rbac-argo.yaml`). **Status:** YAML válido; **não executado no cluster ainda**. Memória extra: ~150 MiB do segundo EventBus (3 pods NATS).

## Passo 1 — Um segundo EventBus
```bash
kubectl apply -f 00-eventbus-prod.yaml
kubectl -n argo-events get eventbus,pod
```
Sem `eventBusName`, EventSources e Sensors procuram um EventBus chamado **`default`** no próprio namespace. Para usar outro, declare `spec.eventBusName` **nos dois** (EventSource e Sensor).

## Passo 2 — Webhook com token
```bash
kubectl apply -f 01-secret-token.yaml -f 02-workflowtemplate.yaml -f 03-eventsource-auth.yaml -f 04-sensor-submit-from.yaml
kubectl -n argo-events get eventsource,sensor,pod,svc
kubectl -n argo-events port-forward --address 0.0.0.0 svc/webhook-auth-eventsource-svc 12001:12001
```
Em outro terminal:
```bash
curl -i -X POST http://192.168.56.105:12001/secure -d '{"mensagem":"sem token"}'                                    # esperado: rejeitado
curl -i -X POST http://192.168.56.105:12001/secure -H "Authorization: Bearer meu-token-de-estudo" -d '{"mensagem":"com token"}'
argo list -n argo
```
✔ **Veja:** sem o cabeçalho a requisição é **recusada**; com o token certo o evento entra e um Workflow é criado. O `authSecret` aponta para um Secret (nome + chave) com o token esperado no cabeçalho `Authorization`. Se a resposta com token também for recusada, confira o formato do cabeçalho (com e sem o prefixo `Bearer`) e os logs do pod do EventSource.

## Passo 3 — `submit-from`
O Sensor usa `argoWorkflow` com `operation: submit-from`: em vez de embutir o `Workflow` inteiro (como o `k8s` trigger `create` do lab 04.01), ele **referencia um objeto existente** (WorkflowTemplate, ClusterWorkflowTemplate ou CronWorkflow) e o Argo cria o Workflow a partir dele.
```bash
kubectl -n argo-events logs -l sensor-name=submit-from-sensor --tail=20
argo logs -n argo @latest
```
Se o Workflow não aparecer, confira o namespace do recurso referenciado e as permissões do `operate-workflow-sa` (lab 04.01 passo 1).

Operações do trigger `argoWorkflow`: `submit`, `submit-from`, `resubmit`, `resume`, `retry`, `suspend`, `terminate`, `stop`.

## Passo 4 — O que o Sensor enxerga de um webhook
O evento chega no formato **CloudEvents** e, para webhooks, os dados têm dois campos: **`body`** (o JSON enviado) e **`header`** (cabeçalhos HTTP). Por isso os caminhos nos `parameters` e filtros são `body.mensagem`, `header.Content-Type` e assim por diante (veja o lab 04.02 para filtros).

## Passo 5 — Onde ficam os triggers
Não existe um objeto "Trigger": os triggers são a lista **`spec.triggers`** dentro do **Sensor**, cada um com `template` (k8s, argoWorkflow, http, log, slack, kafka, nats, AWS Lambda...).

## O que memorizar
1. EventBus padrão = **`default`**, no mesmo namespace; outro nome exige `spec.eventBusName` em EventSource **e** Sensor.
2. `authSecret` (nome + chave) protege o webhook: o cliente manda o token em `Authorization`.
3. `submit-from` cria o Workflow a partir de WorkflowTemplate/ClusterWorkflowTemplate/CronWorkflow já existentes.
4. Dados de webhook: `body.*` e `header.*`; formato CloudEvents.
5. Triggers moram em `spec.triggers` do Sensor.

## Perguntas
1. O que acontece se o Sensor não declara `eventBusName` e só existe `prod-bus`?
2. Qual campo do webhook exige um token?
3. Qual operação cria um Workflow a partir de um WorkflowTemplate sem embutir o spec?
4. Que dois campos tem o dado de um evento de webhook?

<details><summary>Respostas</summary>

1. Ele procura o EventBus `default`, não o encontra e não funciona.
2. `authSecret`.
3. `submit-from` (trigger `argoWorkflow`).
4. `body` e `header`.
</details>

## Limpeza
```bash
kubectl delete -f 04-sensor-submit-from.yaml -f 03-eventsource-auth.yaml -f 02-workflowtemplate.yaml -f 01-secret-token.yaml -f 00-eventbus-prod.yaml --ignore-not-found
```
