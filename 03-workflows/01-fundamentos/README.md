# Lab 03.01 — Fundamentos: container, steps e DAG

> **Domínio:** Argo Workflows (36%) — *Workflow spec, entrypoint, template types, steps × dag*.
> **Tempo:** 30–40 min · **Memória extra:** ~20 MiB por pod efêmero.

## Objetivo
Entender que um Workflow é uma lista de **templates**; o `entrypoint` escolhe qual roda primeiro; `steps` e `dag` são templates que **orquestram** outros templates.

## Passo 1 — hello world (`hello.yaml`)
```bash
argo submit -n argo --watch hello.yaml
argo logs -n argo @latest
```
Observe: um Workflow gera **um pod por template container** executado. O pod tem 2 containers: `main` (seu código) e `wait` (sidecar do executor emissary).

## Passo 2 — `steps` (`steps.yaml`)
Estrutura: **lista de listas**. Cada lista interna = um *grupo* que roda **em paralelo**; os grupos rodam **em sequência**.
```bash
argo submit -n argo --watch steps.yaml
```
- [ ] `hello1` roda sozinho; depois `hello2a` e `hello2b` **ao mesmo tempo**.

## Passo 3 — `dag` (`dag-diamond.yaml`)
Em DAG você declara **dependências** (`dependencies:` ou `depends:`) e o controller calcula a ordem; tudo que pode rodar em paralelo roda.
```bash
argo submit -n argo --watch dag-diamond.yaml
```
Diamante: `A → (B, C) → D`. `D` só roda quando `B` **e** `C` terminam.

**Experimento:** em `dag-diamond.yaml`, troque `dependencies: [B, C]` do D por `depends: "B || C"` e rode — `D` passa a rodar quando **qualquer** dos dois termina (sintaxe `depends` permite `&&`, `||`, `!` e status como `B.Succeeded`, `B.Failed`).

## Perguntas
1. Qual a diferença de `steps` e `dag`? (steps = sequência de grupos; dag = grafo de dependências)
2. O que acontece se o `entrypoint` apontar para um template inexistente? (erro de validação ao submeter)
3. Quantos pods o `dag-diamond` cria? (4)
4. `dependencies` vs `depends`? (`depends` é a sintaxe nova com expressões lógicas; não misture as duas na mesma task)

## Limpeza
`argo delete -n argo --all`

---

## Extra — o mesmo diamante com `templateRef` (Lab 4.2 do PDF oficial)
No PDF, o template do `echo` vive num **WorkflowTemplate** e o Workflow só monta o grafo.
```bash
kubectl apply -f echo-workflowtemplate.yaml
argo lint --offline . 2>/dev/null || true          # opcional
argo submit -n argo dag-diamond-templateref.yaml --watch
argo logs -n argo @latest
argo template list -n argo
```
Resultado: A roda primeiro; B e C em paralelo; D só quando B **e** C terminam.

Pontos de atenção:
- `templateRef` (dentro de uma tarefa/step) chama **um template** de um WorkflowTemplate. `workflowTemplateRef` (em `spec`) usa **o WorkflowTemplate inteiro** como base do Workflow.
- O `serviceAccountName` que vale é o do **Workflow**, não o do WorkflowTemplate chamado por `templateRef`. O PDF coloca `serviceAccountName: argo` no template e dá `admin` à SA `default`: com `templateRef` a execução usa a `default`.
- O PDF cria `rolebinding default-admin` com `--clusterrole=admin` só para funcionar no laboratório; em produção use um Role mínimo (veja `04-templates-cron-retry/rbac-configmap.yaml`).
- O PDF mostra no `argo get` o nome do pod por tarefa (`dag-diamond-xxxxx-echo-NNN`): um pod por tarefa.
