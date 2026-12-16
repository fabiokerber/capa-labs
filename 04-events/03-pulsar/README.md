# Lab 04.03 — Argo Events com Apache Pulsar (equivale ao *Lab 6.2* do PDF oficial)

> **Domínio:** Argo Events (12%) — *EventSource de sistema externo, Sensor, `dataKey`, payload do evento, `jsonBody`*.
> **Tempo:** 40 min · **Memória extra:** ~1 GiB (Pulsar standalone).
> **Pré-requisitos:** Lab 04.01 feito (EventBus `default`, `operate-workflow-sa` e `00-rbac-argo.yaml` aplicado).
> **Status:** YAMLs validados por sintaxe; os campos do EventSource foram conferidos contra os tipos do Argo Events. **Não executado no seu cluster ainda.**

## Fluxo
`Pulsar (topic test)` → **EventSource pulsar** → **EventBus** → **Sensor pulsar** → **Workflow** no namespace `argo`.

## Passo 1 — Pulsar
```bash
kubectl apply -f 00-pulsar.yaml
kubectl -n argo-events get pods -l app=pulsar -w      # leva 1 a 2 minutos para ficar 1/1
```
O PDF baixa um `pulsar.yaml` do repositório do curso e faz `port-forward 6650`. Aqui o EventSource acessa o Pulsar **dentro do cluster** pelo Service `pulsar.argo-events.svc:6650`; o port-forward só serviria para um cliente fora do cluster.

## Passo 2 — EventSource
```bash
kubectl apply -f eventsource-pulsar.yaml
kubectl -n argo-events get eventsource,pod | grep pulsar
```
Campos: `url`, `topics` (lista), `type` (tipo de assinatura). O nome do evento (`example`) é o que o Sensor referencia em `eventName`.

## Passo 3 — Sensor
```bash
kubectl apply -f sensor-pulsar.yaml
kubectl -n argo-events get sensor,pod | grep pulsar
```

## Passo 4 — Publicar uma mensagem
```bash
kubectl -n argo-events exec deploy/pulsar -- bin/pulsar-client produce test --messages "Test"
```
(O PDF entra no pod com `exec -it ... /bin/bash` e roda `./pulsar-client produce test --messages "Test"`. É o mesmo comando.)

## Passo 5 — Ver o Workflow e **decodificar**
```bash
argo list -n argo
argo logs -n argo @latest
```
A saída é `VGVzdA==`, não `Test`. O corpo da mensagem do Pulsar viaja em **base64** no evento.
```bash
echo "VGVzdA==" | base64 -d      # Test
```

## Passo 6 — Evitar o base64 com `jsonBody`
O segundo evento (`json`) usa `jsonBody: true`. A mensagem precisa ser **JSON válido**:
```bash
kubectl apply -f sensor-pulsar-json.yaml
kubectl -n argo-events exec deploy/pulsar -- bin/pulsar-client produce test-json --messages '{"message":"olá via pulsar"}'
argo logs -n argo @latest        # olá via pulsar
```
Agora `dataKey: body.message` funciona, como no webhook.

## Troubleshooting
| Sintoma | Verificação |
|---|---|
| Pulsar `CrashLoopBackOff` / `OOMKilled` | `kubectl -n argo-events describe pod -l app=pulsar`; aumente o `limits.memory` |
| EventSource sem conectar | `kubectl -n argo-events logs -l eventsource-name=pulsar`: o Service `pulsar` existe? A porta é 6650? |
| Sensor não cria o Workflow (*forbidden*) | faltou `04-events/01-webhook-para-workflow/00-rbac-argo.yaml` |
| Com `jsonBody: true` nada acontece | a mensagem não é JSON válido (`Test` sozinho **não** é) |

## O que memorizar
1. O EventSource do Pulsar assina **tópicos** e publica no EventBus; o Sensor decide o que disparar.
2. O dado do evento tem `body`, `publishTime` e `key`.
3. Sem `jsonBody`, `body` vem em **base64**; com `jsonBody: true` vira JSON navegável (`body.campo`).
4. O Sensor referencia `eventSourceName` (nome do recurso) + `eventName` (chave dentro de `spec.pulsar`).
5. A conta do Sensor precisa de RBAC para **criar Workflows** no namespace de destino.
6. No PDF os Workflows nascem em `argo-events` (instalação cluster-wide); neste lab nascem em `argo` (instalação minimal, só no namespace).

## Perguntas
1. Por que o `cowsay` do PDF imprime `VGVzdA==`?
2. Que campo do EventSource corrige isso e qual a condição?
3. Qual o papel do `type: exclusive`?

<details><summary>Respostas</summary>

1. O corpo do evento do Pulsar é binário e vai em base64 no JSON do evento.
2. `jsonBody: true`; a mensagem precisa ser JSON válido.
3. Define o tipo de assinatura do Pulsar (um único consumidor ativo na assinatura).
</details>

## Limpeza
```bash
kubectl -n argo-events delete sensor pulsar pulsar-json
kubectl -n argo-events delete eventsource pulsar
kubectl delete -f 00-pulsar.yaml
```
