# Lab 04.01 — Webhook → Sensor → Workflow

> **Domínio:** Argo Events (12%) — *EventSource webhook, EventBus, Sensor, dependencies, k8s trigger, parameters (src.dataKey → dest)*.
> **Tempo:** 40–50 min · **Pré-requisitos:** Argo Events e Argo Workflows instalados (`03-argo.sh events` / `workflows`); EventBus `default` criado pelo script.

## Objetivo
Receber um `POST` HTTP, transformá-lo em **evento** e disparar um **Workflow** que imprime a mensagem enviada.

## Passo 0 — Conferir a base
```bash
kubectl -n argo-events get eventbus,pod
kubectl -n argo-events get sa operate-workflow-sa
```
O EventBus `default` deve estar com os 3 pods `eventbus-default-stan-*` (ou equivalentes) `Running`.

## Passo 1 — Permissão para o Sensor criar Workflows no namespace `argo`
```bash
kubectl apply -f 00-rbac-argo.yaml
```
(Sem isso o trigger falha com *forbidden* — erro clássico!)

## Passo 2 — EventSource
```bash
kubectl apply -n argo-events -f eventsource-webhook.yaml
kubectl -n argo-events get eventsource,pod,svc
```
Um pod `webhook-eventsource-xxxx` aparece e um Service `webhook-eventsource-svc` (porta 12000) é criado automaticamente por causa do bloco `service:`.

## Passo 3 — Sensor
```bash
kubectl apply -n argo-events -f sensor-webhook.yaml
kubectl -n argo-events get sensor,pod
```

## Passo 4 — Disparar o evento
Terminal 1 (expõe o Service na rede host-only):
```bash
kubectl -n argo-events port-forward --address 0.0.0.0 svc/webhook-eventsource-svc 12000:12000
```
Terminal 2 (ou do seu PC):
```bash
curl -X POST http://192.168.56.105:12000/example -H 'Content-Type: application/json' -d '{"message":"olá do evento"}'
```
Resposta esperada: `success`.

## Passo 5 — Observar
```bash
argo list -n argo
argo logs -n argo @latest        # deve imprimir "olá do evento"
kubectl -n argo-events logs -l sensor-name=webhook-sensor --tail=20
```
- [ ] O Workflow `webhook-xxxxx` foi criado **no namespace `argo`**.
- [ ] O parâmetro `message` do Workflow veio do corpo (`body.message`).

## Se não funcionar (troubleshooting)
| Sintoma | Verificação |
|---|---|
| `curl` não conecta | port-forward rodando? porta/endpoint certos (`/example`)? método POST? |
| Resposta `success` mas sem Workflow | `kubectl -n argo-events logs` do pod do sensor: erro *forbidden*? → faltou o `00-rbac-argo.yaml` |
| Sensor `Pending`/sem pod | EventBus `default` ainda subindo |
| Workflow criado mas não executa | Workflow criado fora do namespace `argo` (o controller só observa o `argo`) |

## Perguntas
1. Qual a ordem de dados: webhook → ? → ? → ?  (EventSource → EventBus → Sensor → Trigger)
2. Onde se define a ação disparada? (dentro do Sensor, em `triggers`)
3. Para que serve `dependencies[].eventName`? (nome do evento **dentro** do EventSource: a chave sob `webhook:`)
4. O que faz `parameters` no trigger? (substitui um campo do recurso a ser criado com dado do evento)
5. Por que o Sensor precisa de `serviceAccountName`? (RBAC do que ele cria)

## Limpeza
```bash
kubectl -n argo-events delete -f sensor-webhook.yaml -f eventsource-webhook.yaml
argo delete -n argo --all
```
