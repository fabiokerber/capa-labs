# Lab 03.02 — Parâmetros, outputs e condicionais

> **Domínio:** Argo Workflows (36%) — *inputs/outputs, parameters, `valueFrom.path`, `outputs.result`, variáveis `{{workflow.*}}`, `when`*.
> **Tempo:** 40 min.

## Objetivo
Passar dados **para** um Workflow (argumentos), **entre** steps (outputs → inputs) e tomar decisões (`when`).

## Passo 1 — Parâmetros globais (`params.yaml`)
```bash
argo submit -n argo --watch params.yaml
argo submit -n argo --watch params.yaml -p nome="Fabio" -p vezes=3     # sobrescreve na linha de comando
argo logs -n argo @latest
```
- `spec.arguments.parameters` = parâmetros do Workflow, acessíveis em qualquer lugar como `{{workflow.parameters.nome}}`.
- `inputs.parameters` = o que **um template** exige; é preenchido por `arguments` na chamada.

## Passo 2 — Outputs entre steps (`outputs.yaml`)
```bash
argo submit -n argo --watch outputs.yaml
argo get -n argo @latest        # veja os outputs de cada nó
```
Três formas de produzir output:
| Forma | Como |
|---|---|
| `outputs.result` | **stdout** do template `script` ou `container` (último, limitado a 256 KB) |
| `outputs.parameters[].valueFrom.path` | conteúdo de um **arquivo** (ex.: `/tmp/valor.txt`) |
| `outputs.artifacts` | arquivo/pasta num repositório (veja o lab 05-artifacts-minio) |

Consumo: `{{steps.gerar.outputs.result}}` ou `{{steps.gerar.outputs.parameters.valor}}` (em DAG: `{{tasks.gerar.outputs...}}`).

## Passo 3 — Condicionais (`conditionals.yaml`)
```bash
argo submit -n argo --watch conditionals.yaml -p numero=7
argo submit -n argo --watch conditionals.yaml -p numero=10
```
Observe que o step cuja condição `when` é falsa fica **`Skipped`**, não falha.

## Experimentos
1. Mude o `when` para `"{{steps.sorteio.outputs.result}} == par"` com aspas dentro — veja o erro de comparação de strings e corrija.
2. Em `params.yaml` remova o `value` do parâmetro `nome` (deixe só o `name`) e submeta **sem** `-p` — o que acontece? (erro: parâmetro obrigatório sem valor)

## Perguntas
1. Qual a diferença entre `{{inputs.parameters.x}}` e `{{workflow.parameters.x}}`?
2. Como passar um valor de um step para outro?
3. O que significa um nó `Skipped`?
4. `outputs.result` funciona com qual tipo de template? (`script` e `container` — stdout)

## Limpeza
`argo delete -n argo --all`
