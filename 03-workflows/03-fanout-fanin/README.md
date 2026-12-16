# Lab 03.03 — Fan-out / fan-in: `withItems`, `withParam`, `parallelism`

> **Domínio:** Argo Workflows (36%) — *loops, parallelism, agregação de outputs*.
> **Tempo:** 40 min · **Memória extra:** até ~5 pods simultâneos (limitado por `parallelism`).

## Objetivo
Executar o mesmo template **N vezes em paralelo** (fan-out), controlar a concorrência e **reunir os resultados** (fan-in).

## Passo 1 — `withItems` (`withitems.yaml`)
```bash
argo submit -n argo --watch withitems.yaml
argo get -n argo @latest      # veja os nós "processar(0:..)", "processar(1:..)" ...
```
Cada item vira **um pod**; `{{item}}` é o valor da iteração.

## Passo 2 — `withParam` + agregação (`fanout-fanin-dag.yaml`)
Pipeline realista em DAG:
```
gerar-lista ──(JSON)──> processar (withParam, 1 pod por item) ──> consolidar (fan-in)
```
```bash
argo submit -n argo --watch fanout-fanin-dag.yaml
argo logs -n argo @latest
```
- [ ] `gerar-lista` imprime um **array JSON** em stdout (`outputs.result`).
- [ ] `processar` usa `withParam: "{{tasks.gerar-lista.outputs.result}}"`.
- [ ] `consolidar` recebe `{{tasks.processar.outputs.parameters}}` = **JSON com todos os outputs** dos pods do loop.

## Passo 3 — `parallelism`
Em `fanout-fanin-dag.yaml` há `parallelism: 2` no template. Observe com `watch kubectl -n argo get pod`: nunca mais que 2 pods de `processar` ao mesmo tempo. Mude para `1` (serial) e `10` (tudo junto) e compare o tempo.

## Perguntas
1. Qual a diferença entre `withItems` e `withParam`? (lista literal × JSON vindo de parâmetro/output)
2. Onde se define a concorrência máxima? (`spec.parallelism` no Workflow ou `parallelism` no template)
3. Como o fan-in lê os resultados dos pods do loop? (`{{tasks.X.outputs.parameters}}` — array JSON)
4. O que ocorre se um item do loop falha? (por padrão o step falha e o workflow também; `continueOn: {failed: true}` permite seguir)

## Limpeza
`argo delete -n argo --all`
