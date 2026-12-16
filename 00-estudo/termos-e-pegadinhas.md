# Termos e pegadinhas — CAPA

Resumo de reforço por domínio. Os termos ficam em inglês porque é assim que aparecem na prova. Os pesos oficiais são Workflows 36%, Argo CD 34%, Rollouts 18% e Events 12%.

## Sobre a prova

- Prova online com fiscal (proctored), múltipla escolha, 90 minutos, sem terminal; direito a 1 retake; certificação vale 2 anos.
- A Linux Foundation não publica a quantidade de questões nem a nota de corte. Fontes de terceiros indicam 60 questões e 75%; este simulado usa esses números como referência.
- Média de 1,5 min por questão: marque as duvidosas (flag) e volte no fim. Leia a pergunta inteira: muitas pegadinhas estão em 'which is NOT', 'minimum', 'default'.
- Perguntas de comando e YAML pedem o nome exato do campo. Treine escrever à mão os campos mais cobrados (listados abaixo).

## Argo Workflows (36%)

### Termos para dominar

- Workflow = execução; WorkflowTemplate = modelo reutilizável no namespace; ClusterWorkflowTemplate = modelo do cluster; CronWorkflow = agendamento.
- Tipos de template: container, script, resource, suspend, steps, dag, containerSet, http, data. `steps` = lista de listas (grupos sequenciais, itens do grupo em paralelo). `dag` = tarefas com `dependencies` ou `depends`.
- `entrypoint` define o template inicial; `arguments` passa parâmetros; `inputs`/`outputs` ficam dentro do template.
- `withItems`, `withParam`, `withSequence` fazem fan-out; `{{item}}` só existe dentro do loop.
- Pod do Workflow: containers `init`, `main` e `wait` (emissary executor, o único desde a 3.4).

### Pegadinhas

- `argo stop` executa os exit handlers; `argo terminate` NÃO executa.
- retryPolicy padrão é OnFailure. Com `expression` informada, passa a valer Always (v3.5+).
- `outputs.result` tem limite de 256 kb: para dados maiores use artifacts.
- `depends` usa resultados `.Succeeded`, `.Failed`, `.Errored`, `.Skipped`, `.Omitted`, `.Daemoned` e atalhos `.AnySucceeded` / `.AllFailed`. Não misture `depends` com `dependencies` na mesma tarefa.
- `podGC` estratégias: OnPodCompletion, OnPodSuccess, OnWorkflowCompletion, OnWorkflowSuccess. `ttlStrategy` apaga o Workflow, não o pod.
- `activeDeadlineSeconds` limita a duração total; `timeout` no template limita o passo.
- CronWorkflow v4 usa `schedules` (lista); `schedule` singular falha na validação estrita. Também existem `concurrencyPolicy`, `startingDeadlineSeconds`, `suspend`.
- Intermediate parameters (3.4+) usam `suspend` com `inputs` (enum/default) para pedir aprovação humana.
- YAML 1.1: valores como `n`, `y`, `yes`, `no` viram booleanos. Use aspas.

### Campos e comandos para saber de cor

- `generateName`, `serviceAccountName`, `parallelism`, `onExit`, `volumeClaimTemplates`, `templateRef` (name + template), `workflowTemplateRef`.
- `when: "{{steps.x.outputs.result}} == yes"` — condicional por passo.
- `valueFrom.path` e `valueFrom.jsonPath` em outputs; `globalName` para output global.
- CLI: `argo submit`, `argo list`, `argo get`, `argo logs`, `argo watch`, `argo retry`, `argo resubmit`, `argo suspend/resume`, `argo stop`, `argo terminate`, `argo lint`, `argo cron`, `argo template`.
- Permissão mínima do pod: o executor precisa criar `workflowtaskresults` (versões novas); sem isso o Workflow fica com erro de permissão.


## Argo CD (34%)

### Termos para dominar

- Componentes: argocd-server (API/UI/auth), application-controller (compara e sincroniza), repo-server (renderiza manifestos), Redis (cache), Dex (SSO), applicationset-controller, notifications-controller.
- Status de sync: Synced, OutOfSync, Unknown. Health: Healthy, Progressing, Degraded, Suspended, Missing, Unknown.
- Application vive no namespace do Argo CD (normalmente `argocd`), não no namespace de destino.
- `spec.source` (repoURL, targetRevision, path), `spec.destination` (server ou name + namespace), `spec.project`.

### Sync, waves e hooks

- Ordem de aplicação: phase → wave → kind → name.
- Wave: `argocd.argoproj.io/sync-wave: "N"`, string, pode ser negativa; padrão 0. Argo CD espera o recurso ficar Healthy antes da wave seguinte.
- Hooks: PreSync, Sync, PostSync, SyncFail, Skip, PreDelete, PostDelete. Anotação `argocd.argoproj.io/hook`.
- `hook-delete-policy`: HookSucceeded, HookFailed, BeforeHookCreation (padrão).
- Hook que falha em PreSync interrompe o sync. Hooks não rodam em selective sync.
- Não use `ttlSecondsAfterFinished` em Jobs usados como hook.
- syncPolicy.automated: `prune`, `selfHeal`, `allowEmpty`. `syncOptions`: CreateNamespace, PruneLast, ServerSideApply, Replace, Validate=false, ApplyOutOfSyncOnly.
- `retry`: limit e backoff (duration, factor, maxDuration).

### Helm, Kustomize, ApplicationSet

- Argo CD usa `helm template`, nunca `helm install`; não existe Tiller nem release do Helm no cluster.
- Precedência dos values no Helm: parameters > valuesObject > values > valueFiles > values.yaml do chart.
- Kustomize é detectado pela presença de `kustomization.yaml`. Diretório simples aceita `directory.recurse`.
- Generators do ApplicationSet: List, Cluster, Git, Matrix, Merge, SCM Provider, Pull Request, Cluster Decision Resource, Plugin. Matrix = produto cartesiano.
- App-of-apps = Application que aponta para um diretório com outras Applications.

### Segurança e operação

- AppProject restringe sourceRepos, destinations, clusterResourceWhitelist/Blacklist, roles e sync windows. Cluster-scoped resources são negados por padrão em projetos não-default.
- RBAC em `argocd-rbac-cm`: `p, role, resource, action, object, allow` e `g, user/group, role`. Contas locais em `argocd-cm` (`accounts.NAME: login, apiKey`).
- Senha inicial: Secret `argocd-initial-admin-secret`. `argocd cluster add` cria a ServiceAccount `argocd-manager`.
- Credenciais de repositório são Secrets com label `argocd.argoproj.io/secret-type: repository`.
- Refresh compara com o cache; Hard Refresh invalida o cache de manifestos.
- `ignoreDifferences` (+ RespectIgnoreDifferences) resolve conflito com HPA. Finalizer `resources-finalizer.argocd.argoproj.io` faz cascade delete.
- `argocd app rollback` exige desligar o automated sync. Diff: `argocd app diff`.


## Argo Rollouts (18%)

### Blue-green

- Dois Services: `activeService` e `previewService`. A troca é feita alterando o selector do Service para o `rollouts-pod-template-hash` do novo ReplicaSet.
- `autoPromotionEnabled` padrão true. `autoPromotionSeconds` promove após o tempo. `scaleDownDelaySeconds` padrão 30. `previewReplicaCount`. `prePromotionAnalysis` / `postPromotionAnalysis`.
- Rollback rápido: o ReplicaSet antigo fica vivo durante o scale-down delay.

### Canary

- `steps`: setWeight, pause, setCanaryScale, analysis, experiment, setHeaderRoute, setMirrorRoute. `pause: {}` pausa até promoção manual.
- Sem traffic router o peso é aproximado pelo número de réplicas. Com `trafficRouting` (Nginx, Istio, ALB, SMI...) o peso é exato.
- `stableService` e `canaryService`; o controller injeta o pod-template-hash no selector.
- `maxSurge` / `maxUnavailable` valem para o rollout entre as réplicas.

### Analysis e comandos

- AnalysisTemplate (reutilizável) → AnalysisRun (execução) → resultado Successful/Failed/Inconclusive/Error. ClusterAnalysisTemplate é cluster-scoped.
- Métrica: `interval`, `count`, `successCondition`, `failureCondition`, `failureLimit`, `inconclusiveLimit`, `provider`. Valores entram por `args`.
- Análise em background (`analysis` em `strategy.canary`, com `startingStep`) roda durante os steps; inline é um step que bloqueia.
- Job provider: exit 0 = sucesso. Experiment = ReplicaSets efêmeros com análise.
- Abort volta o tráfego para stable e reduz o canary. `progressDeadlineSeconds` padrão 600.
- CLI: `kubectl argo rollouts get rollout NAME --watch`, `promote` (`--full`), `abort`, `undo`, `retry`, `set image`, `dashboard`.
- `workloadRef` reaproveita o pod template de um Deployment existente. Argo CD tem health check e actions para Rollout.


## Argo Events (12%)

### Cadeia de eventos (decore)

- A fonte avisa, o bus leva, o sensor decide, o trigger age: EventSource → EventBus → Sensor → Trigger.
- EventBus: backends NATS (native), NATS JetStream ou Kafka. O nome padrão do EventBus é `default`, no mesmo namespace.
- No Sensor, dependency = `eventSourceName` + `eventName`; o nome da dependency deve ser alfanumérico.

### Filters e conditions

- Tipos de filter: expr, data, script, context, time. `filtersLogicalOperator` and/or. Data filter usa path, type, value e comparador (`>=`, `>`, `=`, `!=`, `<`, `<=`).
- Sem `conditions` no trigger, ele dispara quando TODAS as dependencies recebem evento (AND). Com `conditions` use `&&` e `||`.
- `conditionsReset` limpa o estado das conditions por tempo (cron). Eventos seguem o formato CloudEvents.

### Triggers e problemas comuns

- Triggers: k8s (create, update, patch, delete), argoWorkflow (submit, submit-from, resubmit, resume, retry, suspend, terminate, stop), http, log, AWS Lambda, Slack, Kafka, NATS, e outros.
- `parameters` do trigger: `src.dependencyName`, `src.dataKey`, `dest` (caminho no objeto, ex.: `spec.arguments.parameters.0.value`).
- Webhook EventSource: `service` cria o Service interno; `authSecret` exige token; vários eventos podem dividir a mesma porta com endpoints diferentes.
- O Sensor cria objetos com a ServiceAccount definida em `spec.template.serviceAccountName`. Sensor sem RBAC = nada é criado e o log mostra `forbidden`.
- Se o Workflow roda em outro namespace, o RBAC precisa existir nesse namespace.

## Dicas acumuladas durante o estudo

- **Indentação nos exemplos de YAML** (2026-12-15, Argo CD): Em material copiado (inclusive do curso LFS256), `destination` pode aparecer sem indentação, fora de `spec`. No YAML real ele fica DENTRO de `spec`, no mesmo nível de `source`. Se uma questão mostrar `destination` no nível raiz, o manifesto está errado.
- **Secret de cluster precisa do namespace argocd** (2026-12-15, Argo CD): O exemplo de Secret de cluster do material omite `metadata.namespace`. O Secret (como o de repositório, o Application e o AppProject) precisa estar no namespace `argocd`, senão o Argo CD não o enxerga.
- **O que é obrigatório para implantar uma aplicação** (2026-12-15, Argo CD): Só o `Application`. AppProject: o projeto `default` já existe e é permissivo, então não é preciso criar outro. Secret `secret-type: repository`: só para repositório privado. Secret `secret-type: cluster`: só para cluster externo (o cluster local, https://kubernetes.default.svc, já vem registrado). Campos exigidos no schema do CRD do Application: `spec.project`, `spec.destination` (server OU name, mais namespace) e `spec.source.repoURL` (na prática com `path` ou `chart`). `targetRevision` tem padrão HEAD e `syncPolicy` é opcional (sem ele o sync é manual).
- **Padrão de pergunta da prova: o que é necessário?** (2026-12-15, Argo CD): Aplicação pública no mesmo cluster: só o Application. Repositório privado: acrescenta o Secret com `argocd.argoproj.io/secret-type: repository`. Cluster externo: acrescenta o Secret com `argocd.argoproj.io/secret-type: cluster` (ou `argocd cluster add`).
- **RBAC: policy.default não pode ser bloqueado por deny** (2026-12-15, Argo CD): Todo usuário autenticado recebe, no mínimo, o papel de `policy.default` (padrão do curso: `role:readonly`), e nenhum `deny` tira isso. Sintaxe: `p, <papel>, <recurso>, <ação>, <projeto/app>, allow|deny` concede; `g, <usuário/grupo>, <papel>` liga ao papel. Sem o `g`, a política do grupo não vale. `*/*` = qualquer projeto e qualquer app.
- **Contas locais: login × apiKey** (2026-12-15, Argo CD): A conta nasce em `argocd-cm` (`accounts.<nome>: login`, `apiKey` ou os dois). A senha se define com `argocd account update-password` e fica em hash no `argocd-secret`. Token de API exige `apiKey`. Permissões ficam em `argocd-rbac-cm` (`policy.csv`, `policy.default`). O Argo CD não tem gestão de usuários própria além do `admin` e dessas contas (ou SSO). Papéis embutidos: `role:readonly` e `role:admin`.
- **Rollback exige auto-sync desligado e não muda o Git** (2026-12-15, Argo CD): `argocd app history` lista os syncs bem-sucedidos com ID; `argocd app rollback APP [ID]` volta àquela revisão. Com `automated` ligado o rollback é recusado (a UI pede para desativar). Depois dele o app fica OutOfSync, porque o Git continua na versão nova. `--prune` remove recursos que não existiam naquela revisão.
- **Exclusão: foreground, background e non-cascade** (2026-12-15, Argo CD): `argocd app delete` é em cascata por padrão. `--propagation-policy foreground|background` escolhe a ordem (foreground apaga os filhos antes do Application; é o padrão). `--cascade=false` apaga só o Application e deixa os recursos no cluster. Com `kubectl delete`, a cascata depende do finalizer `resources-finalizer.argocd.argoproj.io` (sufixo `/background` troca a política).
- **workloadRef e scaleDown na migração** (2026-12-15, Argo Rollouts): O Rollout referencia um Deployment em `spec.workloadRef` (apiVersion, kind, name) e não tem `template` próprio; `selector` continua obrigatório. `workloadRef.scaleDown` aceita `never`, `onsuccess` e `progressively`. Sem ele você fica com pods duplicados (Deployment + Rollout) até zerar o Deployment. A versão nova continua sendo definida no template do Deployment.
- **Blue-green: Services precisam existir e undo exige promote** (2026-12-15, Argo Rollouts): Sem os Services de `activeService`/`previewService` o Rollout fica Degraded com `InvalidSpec`. Com `autoPromotionEnabled: false`, a nova versão fica Paused (BlueGreenPause) até `kubectl argo rollouts promote`. `undo` volta a revisão anterior como preview e também pede `promote`. O Service ativo troca o selector `rollouts-pod-template-hash`.
- **Pulsar: corpo em base64 e jsonBody** (2026-12-15, Argo Events): O dado do evento do Pulsar tem `body`, `publishTime` e `key`. Sem `jsonBody`, `body` chega em base64 (o `cowsay` do curso imprime `VGVzdA==`, que decodifica para `Test`). Com `jsonBody: true`, e mensagem JSON válida, dá para usar `dataKey: body.campo`. O Sensor referencia o nome do EventSource (`eventSourceName`) e a chave do evento (`eventName`).
- **templateRef × workflowTemplateRef e o auth-mode do servidor** (2026-12-15, Argo Workflows): `templateRef` (em tarefa/step) chama um template de um WorkflowTemplate; `workflowTemplateRef` (em `spec`) usa o WorkflowTemplate inteiro como base. Com `templateRef`, vale o `serviceAccountName` do Workflow, não o do WorkflowTemplate. O Argo Server usa por padrão `--auth-mode=client` (token do Kubernetes); `server` só em laboratório. O CLI no modo Kubernetes API não precisa do Argo Server, mas não suporta workflows grandes nem o archive.
- **Notifications: trigger, template, service e subscription** (2026-12-15, Argo CD): Quatro peças: trigger (QUANDO: condição sobre a Application), template (O QUÊ), service (PARA ONDE: slack, email, webhook...) e subscription (QUEM). Tudo em `argocd-notifications-cm`; credenciais em `argocd-notifications-secret`, citadas como `$chave`. Assinatura por anotação: `notifications.argoproj.io/subscribe.<trigger>.<service>: <destinatários separados por ;>`. Anotação no AppProject assina todas as apps do projeto; `subscriptions` no ConfigMap assina globalmente. `oncePer` evita repetição; `?.` acessa campo opcional (`operationState`).
- **Plugins do slide: o que cada um faz de verdade** (2026-12-15, Argo CD): Image Updater: atualiza imagens dos manifestos automaticamente. Autopilot: CLI opinativa que instala o Argo CD via GitOps (`repo bootstrap`) e organiza o repositório GitOps. Interlace: segurança da cadeia de suprimentos (procedência in-toto, assinatura, Sigstore; CRD `ApplicationProvenance`). O slide do curso descreve Autopilot como Helm releases e Interlace como UI, o que não bate com os repositórios; na dúvida, use a definição do repositório.
- **Autenticação: três emissores de JWT** (2026-12-15, Argo CD): A API do Argo CD só aceita JWT. Usuário local: emitido pelo Argo CD (24 h, senha em bcrypt no `argocd-secret`). SSO: emitido pelo IdP (Dex ou OIDC; o RBAC lê as claims de `scopes`, como `groups`). Automação: token de conta com `apiKey` ou de papel de AppProject, com `--expires-in`; sem ele o token não expira.
- **SSO: dex.config × oidc.config e o segredo do cliente** (2026-12-15, Argo CD): `url` em `argocd-cm` é obrigatório para SSO. `dex.config` configura conectores do Dex embutido (GitHub, OIDC, LDAP...); `oidc.config` conecta direto a um IdP OIDC. O segredo do cliente não vai no ConfigMap: fica em `argocd-secret` e entra como `$dex.<nome>.clientSecret` (outro Secret precisa do label `app.kubernetes.io/part-of: argocd`). CLI: `argocd login --sso`.
- **Papéis de AppProject e tokens de projeto** (2026-12-15, Argo CD): A política dentro de `spec.roles` precisa seguir `p, proj:<projeto>:<papel>, <recurso>, <ação>, <objeto>, allow`, senão não vale. O token (`argocd proj role create-token`) só é mostrado na criação, é escopado ao projeto e se revoga com `delete-token` pelo ID (issued at). `groups` no papel liga grupos do SSO.
- **Segredos: no cluster de destino, não na geração do manifesto** (2026-12-15, Argo CD): Recomendado: criar o segredo no cluster de destino (Sealed Secrets, External Secrets Operator, Secrets Store CSI, Vault Secrets Operator), sem que o Argo CD o veja. Desencorajado: injetar na geração por plugin, porque o Argo CD guarda os manifestos gerados em texto puro no cache (Redis). Base64 não é criptografia; nunca commite Secret com valor real.
- **Hardening do Argo CD (slide Securing Argo CD)** (2026-12-15, Argo CD): RBAC com menor privilégio e `policy.default` mínimo; desativar o `admin` (`admin.enabled: "false"`) depois de existir outro administrador; limitar tentativas de login (`ARGOCD_SESSION_FAILURE_MAX_FAIL_COUNT`, padrão 5, janela de 300 s); sem acesso anônimo; tokens curtos; NetworkPolicies já vêm no manifesto; TLS entre os componentes; manter o Argo CD atualizado, testando antes em staging.
- **ignoreDifferences só vale no diff, a menos que use RespectIgnoreDifferences** (2026-12-16, Argo CD): `ignoreDifferences` aceita `jsonPointers`, `jqPathExpressions` e `managedFieldsManagers`. Por padrão só afeta a comparação (Synced/OutOfSync); durante o sync o manifesto do Git é aplicado por inteiro. A opção `RespectIgnoreDifferences=true` faz o campo ignorado ser preservado também no sync. `allowEmpty` padrão é false (impede sync automático que apagaria tudo). Rastreio padrão: anotação `argocd.argoproj.io/tracking-id`.
- **Sync windows: deny × allow e manualSync** (2026-12-16, Argo CD): `syncWindows` fica no AppProject (`kind: allow|deny`, `schedule` em cron, `duration`). Janela `deny` bloqueia o sync (automático e, com `manualSync: false`, também o manual); `manualSync: true` libera o sync manual. Janela `allow` só permite sync dentro dela. `--sync-overrun` deixa um sync iniciado terminar depois da janela. Outros campos do AppProject: `namespaceResourceBlacklist` (proíbe recursos de namespace), `clusterResourceWhitelist` (libera recursos de cluster), `orphanedResources`, `signatureKeys` (commits assinados por GPG).
- **Resultado da análise: Successful continua, Failed aborta, Inconclusive pausa** (2026-12-16, Argo Rollouts): Com `successCondition` e `failureCondition`, um valor que não satisfaz nenhuma das duas é Inconclusive (limite em `inconclusiveLimit`) e o Rollout **pausa**. Métrica em `dryRun` roda mas não afeta o resultado. `setHeaderRoute`, `setMirrorRoute` e `setCanaryScale` exigem `trafficRouting`. `progressDeadlineSeconds` (padrão 600) marca falha de progresso; `progressDeadlineAbort: true` aborta.
- **failFast, Omitted e o que cada limite apaga** (2026-12-16, Argo Workflows): No DAG, `failFast` padrão é true: após uma falha, o DAG para de agendar tarefas novas. Tarefa cuja `depends` não foi satisfeita fica **Omitted**; passo com `when` falso fica **Skipped**. `ttlStrategy` apaga o objeto Workflow; `podGC` apaga pods. `activeDeadlineSeconds` existe no Workflow e no template. `nodeSelector`, `tolerations`, `affinity` e `schedulerName` são de template.
- **EventBus padrão, authSecret e submit-from** (2026-12-16, Argo Events): Sem `eventBusName`, EventSource e Sensor usam o EventBus chamado `default` do próprio namespace; outro nome exige `spec.eventBusName` nos dois. `authSecret` (Secret com nome e chave) protege o webhook. Trigger `argoWorkflow` com `operation: submit-from` cria o Workflow a partir de WorkflowTemplate, ClusterWorkflowTemplate ou CronWorkflow existente. Dados do webhook: `body.*` e `header.*`.

## Dicas gerais de prova

- Quando houver 'default', 'maximum' ou número exato, desconfie: confirme no YAML que você já escreveu no lab.
- Alternativas com 'always', 'never', 'only' costumam estar erradas.
- Elimine primeiro as opções que misturam ferramentas (ex.: `helm install` no Argo CD, `kubectl apply` para fazer promote).
- Se duas opções parecem iguais, procure a diferença de uma palavra: stop/terminate, Refresh/Hard Refresh, AnalysisTemplate/AnalysisRun.
