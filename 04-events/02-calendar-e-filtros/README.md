# Lab 04.02 — Calendar, filtros e conditions (E / OU)

> **Domínio:** Argo Events (12%) — *calendar EventSource, filters (data), dependencies, conditions*.
> **Tempo:** 50 min · **Pré-requisito:** Lab 04.01 (EventSource `webhook` com os eventos `example` e `approve`, RBAC aplicado).

## Parte A — `calendar`: evento agendado (como um cron de eventos)
```bash
kubectl apply -n argo-events -f eventsource-calendar.yaml
kubectl apply -n argo-events -f sensor-calendar.yaml
argo list -n argo -w          # um Workflow novo a cada 60 s
```
- `interval: 60s` gera um evento a cada minuto (alternativa: `schedule: "*/5 * * * *"` com cron e `timezone`).
- ⚠️ **Apague quando terminar** (senão cria um Workflow por minuto): `kubectl -n argo-events delete -f sensor-calendar.yaml -f eventsource-calendar.yaml`.

## Parte B — Filtros de dados (`filters.data`)
O Sensor só dispara se o corpo do POST atender à condição.
```bash
kubectl apply -n argo-events -f sensor-filtro.yaml
kubectl -n argo-events port-forward --address 0.0.0.0 svc/webhook-eventsource-svc 12000:12000 &

# NÃO deve disparar (env=dev):
curl -X POST http://192.168.56.105:12000/example -H 'Content-Type: application/json' -d '{"env":"dev","message":"deploy dev"}'
# DEVE disparar (env=prod):
curl -X POST http://192.168.56.105:12000/example -H 'Content-Type: application/json' -d '{"env":"prod","message":"deploy prod"}'
argo list -n argo
```
- [ ] Só o segundo `curl` cria Workflow.
- Os 5 tipos de filtro: `expr` (expressões), `data` (campos do JSON), `script` (Lua), `context` (metadados do evento: source, type…) e `time` (janela de horário). A ordem de avaliação é expr, data, context, time; por padrão são combinados com AND (`filtersLogicalOperator: or` muda isso).

### Parte B2 — filtros avançados (`sensor-filtro-avancado.yaml`)
```bash
kubectl apply -n argo-events -f sensor-filtro-avancado.yaml
# no port-forward do lab 04.01 (12000):
curl -X POST http://192.168.56.105:12000/example -d '{"valor":150,"env":"prod","qtd":10,"preco":60}'   # passa em todos
curl -X POST http://192.168.56.105:12000/example -d '{"valor":50,"env":"prod","qtd":10,"preco":60}'    # barrado: valor < 100
kubectl -n argo-events logs -l sensor-name=filtro-avancado --tail=20
```
| Filtro | Como funciona |
|---|---|
| `data` | `path` (caminho no JSON, com `body.` para webhooks), `type` (`string`, `number`, `bool`), `value` (lista) e `comparator` (`>=`, `>`, `=`, `!=`, `<`, `<=`; sem ele, igualdade). Em `string` o valor é uma **regex** |
| `exprs` | expressão sobre campos nomeados (`fields` com `name` + `path`) |
| `time` | janela de horário (`start`/`stop`, `HH:MM:SS`, UTC por padrão; aceita `timezone`) |
| `context` | confere metadados do CloudEvent (source, type, subject...) |
| `script` | script Lua; devolve true/false |
| `dataLogicalOperator`, `exprLogicalOperator` | `and`/`or` entre os itens de `data` e de `exprs` |
| `filtersLogicalOperator` | `and`/`or` **entre os tipos** de filtro da dependência |

## Parte C — Várias dependências e `conditions`
Sensor `sensor-condicoes.yaml` tem **duas dependências** (`exampledep` = `/example`, `approvedep` = `/approve`) e **dois triggers**:
| Trigger | `conditions` | Quando dispara |
|---|---|---|
| `soExample` | `exampledep` | quando chegar `/example` |
| `aprovado` | `exampledep && approvedep` | só quando **ambos** os eventos chegaram |

```bash
kubectl delete -n argo-events -f sensor-filtro.yaml        # evita triggers duplicados no mesmo evento
kubectl apply -n argo-events -f sensor-condicoes.yaml

curl -X POST http://192.168.56.105:12000/example -H 'Content-Type: application/json' -d '{"message":"1o evento"}'
argo list -n argo          # só `solo-` foi criado
curl -X POST http://192.168.56.105:12000/approve -H 'Content-Type: application/json' -d '{"message":"2o evento"}'
argo list -n argo          # agora também `aprovado-`
```
**Regra geral:** sem `conditions`, um trigger exige **todas** as dependências (AND). Com `conditions` você escreve a expressão (`a && b`, `a || b`, `(a || b) && c`). `conditionsReset` limpa o estado acumulado (por tempo/cron).

## Perguntas
1. Qual a diferença entre `interval` e `schedule` no calendar? (intervalo fixo × expressão cron)
2. O que acontece se o Sensor tiver 2 dependências e nenhuma `conditions`? (trigger só dispara quando **ambas** resolveram)
3. Onde ficam os filtros? (na **dependência** — `dependencies[].filters`)
4. Qual a diferença entre filtrar na dependência e usar `when` num Workflow?
5. Que tipo de filtro olha para o *horário*? (`time`)

## Limpeza
```bash
pkill -f port-forward
kubectl -n argo-events delete -f sensor-condicoes.yaml -f sensor-filtro.yaml -f sensor-calendar.yaml -f eventsource-calendar.yaml --ignore-not-found
argo delete -n argo --all
```
