# Cobertura dos simulados pelos labs

> **Regra de estudo:** tudo o que cai nos simulados tem de estar coberto em um lab. Em 2026-12-16 conferi as **385 questões** dos 7 simulados contra os labs: cada termo de código citado nas questões (campos, comandos, anotações, variáveis) foi procurado no texto dos labs. Antes da conferência havia cerca de **100 termos sem lab**; os labs novos (marcados com ★) cobrem esses termos. As questões puramente conceituais (o que é um EventSource, qual componente faz o quê) são cobertas pelos READMEs de base de cada domínio.
> **Limite da conferência:** ela procura **termos**, não prova que o lab explica o conceito certo. Se uma questão errada não estiver clara depois de ver o lab indicado, avise para eu reforçar o lab.

## Argo CD
| Tema cobrado nos simulados | Lab |
|---|---|
| Sync, drift, selfHeal, prune, status Synced/OutOfSync, saúde | `01-argocd/01-gitops-basico` |
| Sync waves, hooks (PreSync, PostSync, SyncFail), hook-delete-policy | `01-argocd/02-sync-waves-hooks` |
| Helm (parameters, valueFiles, precedência), Kustomize, detecção da ferramenta | `01-argocd/03-helm-kustomize` |
| Helm `releaseName`, `skipCrds`, `fileParameters`, múltiplas fontes (`sources`/`ref`), Kustomize `images`/`namePrefix`/`commonLabels` | ★ `01-argocd/03-helm-kustomize` (Parte C) |
| ApplicationSet: List, Git, Matrix | `01-argocd/04-applicationset` |
| ApplicationSet `applicationsSync` (create-only...), gerador Pull Request | ★ `01-argocd/12-appproject-restricoes-e-settings` |
| RBAC, contas locais, `policy.default`, `apiKey` | `01-argocd/05-rbac-contas-locais` |
| Rollback, exclusão em cascata/foreground/background/non-cascade, finalizer | `01-argocd/06-rollback-e-delecao` |
| Notifications (trigger, template, service, subscription, `oncePer`), Image Updater, Autopilot, Interlace | ★ `01-argocd/07-notifications` |
| JWT, tokens de conta e de projeto, SSO (Dex/OIDC), segredos, hardening | ★ `01-argocd/08-autenticacao-tokens-sso` |
| `ignoreDifferences` (jsonPointers, jqPathExpressions, managedFieldsManagers), `RespectIgnoreDifferences`, `PruneLast`, `ServerSideApply`, `ApplyOutOfSyncOnly`, `allowEmpty`, `IgnoreExtraneous`, rastreio (`tracking-id`), `targetRevision` | ★ `01-argocd/11-sync-options-diff-tracking` |
| AppProject (whitelists/blacklists, `orphanedResources`, `syncWindows`, `signatureKeys`), `directory.recurse`, `timeout.reconciliation`, `resource.exclusions`, webhook, `in-cluster`, `argocd-manager` | ★ `01-argocd/12-appproject-restricoes-e-settings` |
| Labs 3.1, 3.2 e 3.3 do curso na UI | ★ `01-argocd/09-mini-lab-3-2-app-do-curso`, `10-mini-lab-3-3-rbac-do-curso` |

## Argo Rollouts
| Tema | Lab |
|---|---|
| Blue-green básico, Services ativo/preview, promote, undo | `02-rollouts/01-bluegreen` |
| Canary, steps `setWeight`/`pause`, abort/retry | `02-rollouts/02-canary` |
| AnalysisTemplate/AnalysisRun, provider job, rollback automático | `02-rollouts/03-analysis-rollback` |
| `workloadRef`, `scaleDown` | `02-rollouts/04-workloadref-migracao` |
| `maxSurge`/`maxUnavailable`, `progressDeadlineSeconds/Abort`, `canaryMetadata`/`stableMetadata`, `successCondition`/`failureCondition`/`inconclusiveLimit`/`dryRun`, `podTemplateHashValue`, `prePromotionAnalysis`/`postPromotionAnalysis`, `scaleDownDelay*`, `abortScaleDownDelaySeconds`, HPA, Experiment, `restart`, `setCanaryScale`/`setHeaderRoute`/`setMirrorRoute`/`trafficRouting` | ★ `02-rollouts/05-canary-avancado-e-analise` |

## Argo Workflows
| Tema | Lab |
|---|---|
| Workflow, steps, DAG, templateRef, `entrypoint` | `03-workflows/01-fundamentos` |
| Parâmetros, outputs, `when`, `outputs.result` | `03-workflows/02-parametros-outputs` |
| `withItems`, `withParam`, fan-out/fan-in | `03-workflows/03-fanout-fanin` |
| WorkflowTemplate, CronWorkflow, exit handler, `retryStrategy`, suspend, resource template | `03-workflows/04-templates-cron-retry` |
| Artifacts, repositório (MinIO), GC | `03-workflows/05-artifacts-minio` |
| CI/CD com steps | `03-workflows/06-ci-cd-steps` |
| `activeDeadlineSeconds`, `ttlStrategy`, `podGC`, `podMetadata`, `podSpecPatch`, agendamento (`nodeSelector`...), `failFast`, `depends` com `.Omitted`, `exitCode`, `withSequence`, `globalName`, `memoize`, `volumeClaimTemplates`, `sidecars`, `daemon`, mutex/semáforo, `retryStrategy.expression`/`backoff`, `timezone`, `workflow.scheduledTime`, WorkflowEventBinding, `workflowDefaults`, `namespaceParallelism`, `enum`, flags do CLI, archive | ★ `03-workflows/07-controle-limites-e-recursos` |

## Argo Events
| Tema | Lab |
|---|---|
| EventSource webhook, EventBus, Sensor, trigger k8s, `parameters` | `04-events/01-webhook-para-workflow` |
| Calendar, filtros, `conditions` | `04-events/02-calendar-e-filtros` |
| Filtros `data` com `number`/`comparator`, `exprs`, `time`, operadores lógicos | ★ `04-events/02-calendar-e-filtros` (Parte B2) |
| Pulsar, `jsonBody` | `04-events/03-pulsar` |
| `eventBusName`, `authSecret`, `submit-from`, `body`/`header`, `spec.triggers` | ★ `04-events/04-eventbus-auth-submit-from` |
