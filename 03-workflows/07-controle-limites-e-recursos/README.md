# Lab 03.07 — Controle, limites e recursos do Argo Workflows

> **Domínio:** Argo Workflows (36%) — *limites de tempo, TTL/GC, variáveis, DAG (`failFast`, `depends`), outputs globais, memoize, volumes, sidecars, daemon, mutex/semáforo, retry com `expression`, CronWorkflow com fuso, WorkflowEventBinding, padrões do controller, flags do CLI*.
> **Cobre as questões** dos simulados sobre `activeDeadlineSeconds`, `ttlStrategy`, `podMetadata`, `podSpecPatch`, `nodeSelector/tolerations/affinity/schedulerName`, `failFast`, `exitCode`, `.Omitted`, `withSequence`, `globalName`, `memoize`, `volumeClaimTemplates`, `sidecars`, `daemon`, `synchronization`, `retryStrategy.expression`, `timezone`, `workflow.scheduledTime`, `WorkflowEventBinding`, `workflowDefaults`, `namespaceParallelism`, `--parameter-file`.
> **Tempo:** 75 min · **Status:** os arquivos de Workflow passaram em `argo lint --offline`; **não executados no cluster ainda**. Namespace `argo`, como nos outros labs.

## Parte 1 — Limites de tempo, TTL e agendamento (`01-limites-e-agendamento.yaml`)
```bash
argo submit -n argo --watch 01-limites-e-agendamento.yaml
kubectl -n argo get pods --show-labels            # labels estudo=capa vindos do podMetadata
```
| Campo | Nível | O que faz |
|---|---|---|
| `activeDeadlineSeconds` | Workflow **ou** template | limite de duração do Workflow inteiro / de um único passo |
| `ttlStrategy` (`secondsAfterCompletion/Success/Failure`) | Workflow | apaga o **objeto Workflow** depois de terminado (não os pods) |
| `podGC.strategy` | Workflow | apaga **pods** (`OnPodCompletion`, `OnPodSuccess`, `OnWorkflowCompletion`, `OnWorkflowSuccess`) |
| `podMetadata` | Workflow | labels/annotations em todos os pods |
| `parallelism` | Workflow ou template | máximo de pods simultâneos |
| `nodeSelector`, `tolerations`, `affinity`, `schedulerName` | **template** | onde o pod pode rodar |
| `podSpecPatch` | Workflow ou template | JSON que remenda o spec do pod (aqui, limites no container `main`) |

Teste: reduza `activeDeadlineSeconds` do passo `curto` para `3` e veja o passo falhar por estouro de prazo.

## Parte 2 — DAG: falhas, `depends`, `exitCode`, sequência e output global (`02-dag-controle.yaml`)
```bash
argo submit -n argo --watch 02-dag-controle.yaml
argo logs -n argo @latest
```
✔ **Veja:** `check` falha (exit 3); `depois-falha` roda e imprime o código; `depois-sucesso` fica **Omitted**; `ao-final` roda (`depois-falha.Succeeded && depois-sucesso.Omitted`); `sequencia` gera 3 tarefas (0, 1, 2); `consome` lê `{{workflow.outputs.parameters.resultado-global}}`.
| Ponto | Regra |
|---|---|
| `failFast` | padrão **true**: após uma tarefa falhar o DAG para de agendar novas; `false` deixa as demais seguirem |
| Resultados no `depends` | `.Succeeded`, `.Failed`, `.Errored`, `.Skipped`, `.Omitted`, `.Daemoned` (e `.AnySucceeded`, `.AllFailed` em fan-out) |
| `{{tasks.<nome>.exitCode}}` / `{{steps.<nome>.exitCode}}` | código de saída de um passo de contêiner |
| `withSequence` | `count` (0..count-1) ou `start`/`end`; o valor entra em `{{item}}` |
| `globalName` num output | publica o parâmetro no escopo do Workflow: `{{workflow.outputs.parameters.<globalName>}}` |

Teste: troque `failFast: false` por `true` e veja o que deixa de rodar.

## Parte 3 — Memoization (`03-memoize.yaml`)
```bash
argo submit -n argo --watch 03-memoize.yaml
argo submit -n argo --watch 03-memoize.yaml          # 2ª vez: o passo é reaproveitado do cache
kubectl -n argo get cm cache-lab -o yaml
```
A chave (`key`) e o ConfigMap (`cache.configMap.name`) são obrigatórios; `maxAge` define a validade. Mude `-p message=outra` e o passo roda de novo (chave diferente).

## Parte 4 — Volume, sidecar e daemon (`04-volume-sidecar-daemon.yaml`)
```bash
argo submit -n argo --watch 04-volume-sidecar-daemon.yaml
kubectl -n argo get pvc                       # o PVC aparece durante a execução e some quando o Workflow termina
```
| Recurso | Para que serve |
|---|---|
| `volumeClaimTemplates` | PVC criado para o Workflow e compartilhado entre passos; **removido ao final** |
| `sidecars` | contêineres extras no **mesmo pod** do passo (ex.: um serviço de apoio) |
| `daemon: true` | passo que continua rodando; considerado pronto pelo `readinessProbe`; o IP vem em `{{steps.<nome>.ip}}` |

## Parte 5 — Mutex e semáforo (`05a-sem-config.yaml` e `05b-sincronizacao.yaml`)
```bash
kubectl apply -f 05a-sem-config.yaml
# o arquivo 05b tem 2 Workflows; submeta-o 2 vezes para ter 4 Workflows disputando (2 mutex + 2 semáforo)
argo submit -n argo 05b-sincronizacao.yaml; argo submit -n argo 05b-sincronizacao.yaml
argo list -n argo
```
✔ **Veja:** com o mutex só **um** Workflow roda por vez; os outros ficam esperando (`argo get` mostra a espera pelo lock). Com o semáforo valem até 2 ao mesmo tempo (valor da chave `workflow`).
> Nesta versão do Argo Workflows o campo é uma **lista** (`mutexes:` / `semaphores:`). Em versões mais antigas (e em questões de prova) aparece no singular: `synchronization.mutex.name` e `synchronization.semaphore.configMapKeyRef`. O conceito é o mesmo; o mutex pode ficar no Workflow ou em um template.

## Parte 6 — Retry com `expression`, CronWorkflow com fuso e evento (`06a-retry-expression.yaml` e `06b-cron-evento.yaml`)
```bash
argo submit -n argo --watch 06a-retry-expression.yaml
kubectl apply -f 06b-cron-evento.yaml; argo cron list -n argo
argo template list -n argo
```
| Recurso | Ponto de prova |
|---|---|
| `retryStrategy.expression` | expressão sobre `lastRetry` (`exitCode`, `status`, `duration`, `message`); com `expression` e **sem** `retryPolicy`, só a expressão decide (v3.5+ equivale a `Always`) |
| `retryStrategy.backoff` | `duration`, `factor`, `maxDuration` |
| CronWorkflow `timezone` | evita calcular o deslocamento do UTC (`America/Sao_Paulo`); `schedules` (lista) na v4 |
| `{{workflow.scheduledTime}}` | horário agendado, só em Workflows criados por CronWorkflow |
| `WorkflowEventBinding` | recebe eventos HTTP em `/api/v1/events/<namespace>/<discriminador>` e cria um Workflow de um `WorkflowTemplate` com parâmetros do corpo (`valueFrom.event`) |

Teste o evento (precisa de um token do Argo Server; os modos de autenticação estão no lab 04-events/01):
```bash
curl -k https://192.168.56.105:30746/api/v1/events/argo/ -H "Authorization: $ARGO_TOKEN" -d '{"message":"oi"}'   # ARGO_TOKEN="Bearer <token>"; ajuste http/https conforme o seu Argo Server
argo list -n argo
```

## Parte 7 — Padrões e limites do controller (`controller-configmap.patch.yaml`)
```bash
kubectl -n argo patch cm workflow-controller-configmap --type merge --patch-file controller-configmap.patch.yaml
kubectl -n argo rollout restart deploy workflow-controller
```
| Chave | Efeito |
|---|---|
| `parallelism` | máximo de Workflows executando ao mesmo tempo no cluster |
| `namespaceParallelism` | ... por namespace |
| `workflowDefaults` | valores aplicados a todo Workflow novo (ex.: TTL, deadline, `serviceAccountName`) |

## Parte 8 — Variáveis, estados e CLI
**Variáveis úteis:** `{{workflow.name}}`, `{{workflow.parameters.<nome>}}`, `{{pod.name}}` (nome do pod do template atual), `{{inputs.parameters.<nome>}}`, `{{steps.<passo>.outputs.result}}`, `{{tasks.<tarefa>.outputs.parameters.<nome>}}`, `{{item}}`.
**Campos de `spec`:** `entrypoint` (template inicial), `arguments`, `serviceAccountName`, `workflowTemplateRef` (usa um WorkflowTemplate como base), `shutdown` (`Stop` roda os exit handlers; `Terminate` não).
**Estado:** `status.phase` (`Pending`, `Running`, `Succeeded`, `Failed`, `Error`); `status.nodes` guarda o estado de cada passo/pod; ao usar `workflowTemplateRef`, o Workflow guarda a cópia em `status.storedWorkflowTemplateSpec` (assim mudar o template depois não quebra execuções em andamento).
**CLI:**
```bash
argo submit -n argo wf.yaml -p env=prod                      # -p/--parameter
argo submit -n argo wf.yaml --parameter-file params.yaml     # -f/--parameter-file: vários parâmetros num arquivo
argo logs -n argo @latest --follow                           # -f/--follow: acompanha
argo resubmit -n argo <wf>                                   # nova execução a partir de um Workflow existente
argo retry -n argo <wf> --restart-successful --node-field-selector id=<nó>   # refaz só os nós escolhidos
argo stop -n argo <wf>                                       # roda exit handlers; argo terminate NÃO roda
```

## Parte 9 — Extras cobrados nos simulados
**Parâmetro com `enum`** (`07-parametros-enum.yaml`): `argo template create 07-parametros-enum.yaml -n argo` e depois `argo submit -n argo --from workflowtemplate/ambiente-enum -p ambiente=hom`. O `enum` restringe os valores e, na UI, vira um menu suspenso; valor fora da lista é recusado.

**Comandos do CLI:**
| Objetivo | Comando |
|---|---|
| criar um Workflow **a partir de um WorkflowTemplate** | `argo submit -n argo --from workflowtemplate/NOME` (também `cronworkflow/NOME` e `clusterworkflowtemplate/NOME`) |
| retomar um passo `suspend` do último Workflow | `argo resume -n argo @latest` |
| refazer **o mesmo** Workflow, só dos nós que falharam | `argo retry` |
| criar um Workflow **novo** a partir de um existente | `argo resubmit` |

**`generateName` × `name`:** com `metadata.generateName: build-` o Kubernetes acrescenta um sufixo aleatório e cada submissão cria um Workflow **distinto**; com `metadata.name` fixo, a segunda criação do mesmo nome falha.

**Outputs:** `valueFrom.path` lê o conteúdo de um arquivo do contêiner; em templates `resource`, `valueFrom.jsonPath` e `valueFrom.jqFilter` extraem campos do objeto criado; `outputs.result` guarda a saída padrão de passos `script`/`container` (limite de 256 kb).

**Componentes:** o Argo Workflows instala o **workflow-controller** (observa os Workflows e cria os pods) e o **argo-server** (UI e API REST/gRPC, porta 2746 por padrão). **`argoexec`** é a imagem do executor que roda dentro dos pods (contêineres `init` e `wait`).

**`Skipped` × `Omitted`:** quando um `when` dá falso o nó fica **Skipped** (não é erro); **Omitted** é o resultado de uma tarefa de DAG cuja expressão `depends` não foi satisfeita (veja `depois-sucesso` na Parte 2). O controller também põe o label `workflows.argoproj.io/phase` em cada Workflow: `kubectl -n argo get wf -l workflows.argoproj.io/phase=Running`.

**Instalação com Helm (informativo; o download do Helm está bloqueado aqui):** o chart do Argo Workflows fica no repositório `argo` (`helm repo add argo https://argoproj.github.io/argo-helm`) e instala com `helm install argo-workflows argo/argo-workflows -n argo`. É a instalação do **Argo Workflows**; o Argo CD **não** usa `helm install` nas aplicações que gerencia.

**Archive (Workflow já apagado, mas pesquisável):** exige banco **Postgres ou MySQL/MariaDB** configurado em `persistence` no ConfigMap do controller, com `archive: true` (veja `controller-configmap-archive.exemplo.yaml`, só leitura). O archive guarda o estado do Workflow; os **logs dos pods** não entram: para eles use um repositório de artifacts (lab 05).

## O que memorizar
1. `activeDeadlineSeconds`: Workflow ou template. `ttlStrategy` apaga o **Workflow**; `podGC` apaga **pods**.
2. `nodeSelector`, `tolerations`, `affinity`, `schedulerName`: nível de template. `podSpecPatch` remenda o pod. `podMetadata` rotula todos os pods.
3. DAG: `failFast` padrão true; `depends` com `.Omitted`; `exitCode` por tarefa; `withSequence`; `globalName`.
4. `memoize` = `key` + `cache.configMap.name` (+ `maxAge`).
5. `volumeClaimTemplates` (PVC apagado ao final), `sidecars`, `daemon`.
6. Mutex = um por vez; semáforo = N por vez (ConfigMap).
7. `retryStrategy`: `limit`, `retryPolicy`, `expression`, `backoff`.
8. CronWorkflow: `timezone`, `schedules`, `workflow.scheduledTime`. Evento: WorkflowEventBinding em `/api/v1/events/...`.
9. Controller: `parallelism`, `namespaceParallelism`, `workflowDefaults`.

## Perguntas
1. O que `ttlStrategy` apaga e o que `podGC` apaga?
2. Por que o DAG para de agendar tarefas depois de uma falha e como mudar isso?
3. Que resultado tem uma tarefa cuja dependência `.Succeeded` não foi atendida?
4. Qual campo evita calcular o UTC em um CronWorkflow?
5. Que flag do `argo submit` lê todos os parâmetros de um arquivo?

<details><summary>Respostas</summary>

1. `ttlStrategy` apaga o objeto Workflow; `podGC` apaga os pods.
2. `failFast` padrão é `true`; use `failFast: false`.
3. `Omitted`.
4. `spec.timezone`.
5. `--parameter-file` (`-f`).
</details>

## Limpeza
```bash
argo delete -n argo --all
kubectl -n argo delete cm sem-config cache-lab --ignore-not-found
kubectl -n argo delete cronworkflow cron-fuso workflowtemplate evento-wft workfloweventbinding evento-bind --ignore-not-found
```
