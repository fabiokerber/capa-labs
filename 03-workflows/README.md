# Argo Workflows — labs (domínio com maior peso na prova: 36%)

Todos os Workflows rodam no namespace **`argo`** (a instalação *quick-start-minimal* é *namespaced*: o controller só observa o namespace `argo`).

UI: <https://192.168.56.105:30746> (o argo-server do quick-start sobe com `--auth-mode server` e `--auth-mode client`: normalmente entra direto, usando a ServiceAccount do próprio servidor; se o navegador pedir token, a opção "client" aceita um token Bearer de ServiceAccount).

## Comandos que você vai usar o tempo todo
```bash
argo submit -n argo --watch arquivo.yaml        # envia e acompanha
argo list -n argo                               # lista workflows
argo get -n argo @latest                        # detalhes do último (árvore de nós)
argo logs -n argo @latest                       # logs
argo delete -n argo --all                       # limpa tudo
argo lint arquivo.yaml                          # valida sintaxe/estrutura
argo submit -n argo --from workflowtemplate/NOME
argo resume -n argo @latest                     # destrava um step "suspend"
```

## Ordem sugerida
| Lab | Tema | Conceitos cobrados na prova |
|---|---|---|
| 01-fundamentos | container template, `steps`, `dag` | Workflow spec, entrypoint, templates, `steps` vs `dag`, `dependencies`/`depends` |
| 02-parametros-outputs | parâmetros, outputs, `when` | `inputs`/`outputs`, `valueFrom.path`, `outputs.result`, `{{workflow.parameters.x}}`, condicionais |
| 03-fanout-fanin | `withItems`, `withParam`, `parallelism` | loops, fan-out/fan-in, agregação de outputs |
| 04-templates-cron-retry | WorkflowTemplate, CronWorkflow, retry, exit handler, suspend, resource | reuso, `templateRef`, `retryStrategy`, `onExit`, `suspend`, `resource` template |
| 05-artifacts-minio | MinIO, artifact repository, input/output artifacts, `archive`, `artifactGC` | competência *Generating and Consuming Artifacts* |

## Observações importantes
- **Artifacts:** o *quick-start-minimal* não traz repositório de artifacts. Os labs 01 a 04 usam só parâmetros e outputs; o lab **05-artifacts-minio** sobe um MinIO (~150 MiB) e configura o repositório. Conceitualmente: artifact = arquivo/pasta transferido entre steps via repositório (S3, GCS, Artifactory, Git, HTTP…).
- Status: todos os YAMLs são validados com `argo lint --offline` quando possível; **não foram executados no seu cluster**.
