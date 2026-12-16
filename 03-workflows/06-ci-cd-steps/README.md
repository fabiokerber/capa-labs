# Lab 03.06 — Pipeline CI/CD com `steps` (equivale ao *Lab 4.3* do PDF oficial)

> **Domínio:** Argo Workflows (36%) — *`steps` sequenciais, volumes no template, falha interrompe o fluxo*.
> **Tempo:** 25 min · **Status:** o Workflow passa em `argo lint --offline`; **não executado no seu cluster ainda**.

## O que muda em relação ao PDF
| PDF | Aqui | Motivo |
|---|---|---|
| `name: python-app` fixo | `generateName: python-app-` | permite rodar várias vezes sem apagar |
| `hostPath: /path/to/tests` | ConfigMap `ci-tests` | o caminho do PDF não existe no nó; por isso o PDF mostra `Ran 0 tests` |
| `python:3.11` | `python:3.11-alpine` | imagem menor, mais rápida |

## Passo 1 — Testes e pipeline
```bash
kubectl apply -f 00-tests-configmap.yaml
argo submit -n argo workflow-ci.yaml --watch
```
Árvore esperada: `build` → `test` → `deploy`, cada um com **um pod**.
```bash
argo logs -n argo @latest
# test: Ran 1 test in 0.000s ... OK
```

## Passo 2 — Quebrar o teste de propósito
Descomente `test_quebrado` no ConfigMap, reaplique e submeta de novo:
```bash
kubectl apply -f 00-tests-configmap.yaml
argo submit -n argo workflow-ci.yaml --watch
```
O passo `test` falha e o `deploy` **nem começa**: é a garantia de um pipeline de CI.

## Passo 3 — Variações para treinar
1. Troque `steps` por `dag` com `dependencies` (build → test → deploy). O que muda no desenho?
2. Adicione `retryStrategy: {limit: 2}` no template `build`.
3. Adicione um *exit handler* que roda sempre (`onExit`), veja `03-workflows/04-templates-cron-retry/exit-handler.yaml`.

## O que memorizar
1. Em `steps`, a lista externa são **etapas sequenciais** e a lista interna são passos **em paralelo** (`- - a` / `  - b`).
2. `volumes` pertence ao **template** (ou ao `spec` do Workflow) e `volumeMounts` pertence ao **container**.
3. Falha em um passo interrompe as etapas seguintes, a menos que use `continueOn`.
4. Cada passo vira **um pod**.

## Limpeza
```bash
argo delete -n argo --all
kubectl -n argo delete cm ci-tests
```
