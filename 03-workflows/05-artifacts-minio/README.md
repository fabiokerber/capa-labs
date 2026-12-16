# Lab 03.05 — Artifacts com MinIO (Argo Workflows)

> **Domínio da prova:** Argo Workflows (36%) — competência oficial *Generating and Consuming Artifacts*. **Tempo:** ~45 min. **Memória extra:** ~150 MiB (MinIO). **Status:** YAML validado com `argo lint`; **não foi executado no seu cluster**.

## 0. O conceito
- **Parâmetro** = valor pequeno (string). **Artifact** = arquivo ou pasta, guardado num **repositório de artifacts** (S3/MinIO, GCS, Azure Blob, Artifactory, HDFS...). Também há artifacts de entrada vindos de **Git** e **HTTP**.
- Saída: `outputs.artifacts[].path` (caminho dentro do container). Entrada: `inputs.artifacts[].path` + `arguments.artifacts[].from: "{{steps.X.outputs.artifacts.nome}}"`.
- Por padrão o artifact vai **compactado (tar+gzip)**; `archive: none: {}` envia o arquivo como está.
- O repositório padrão é configurado no ConfigMap `workflow-controller-configmap` (`artifactRepository`) **ou** num ConfigMap `artifact-repositories` (com a anotação `workflows.argoproj.io/default-artifact-repository`). Um Workflow pode escolher outro com `spec.artifactRepositoryRef`.
- `artifactGC` (strategy `OnWorkflowCompletion` ou `OnWorkflowDeletion`) apaga os artifacts do repositório. Não confundir com `podGC` (pods) e `ttlStrategy` (objetos Workflow).

## 1. Subir o MinIO e o bucket
```bash
kubectl apply -f 00-minio.yaml
kubectl -n argo rollout status deploy/minio
kubectl apply -f 01-bucket-job.yaml
kubectl -n argo logs job/minio-make-bucket
```
Esperado: o log mostra `Bucket created successfully` e `my-bucket/` listado.

## 2. Configurar o repositório padrão
```bash
kubectl apply -f 02-artifact-repositories.yaml
kubectl -n argo get cm artifact-repositories -o yaml | head -20
```

## 3. Artifact básico (output → input)
```bash
argo submit -n argo --watch artifact-basico.yaml
argo logs -n argo @latest
```
Observe: o passo `consumir` imprime o conteúdo gerado pelo passo `gerar`. Na UI do Argo, abra o nó `gerar` → aba *Artifacts*.

**Se o passo falhar com erro de permissão** (por exemplo `workflowtaskresults` ... forbidden): o ServiceAccount usado pelo pod do Workflow não tem as permissões do executor. Confira com `kubectl -n argo get rolebinding` quais ServiceAccounts já têm a Role `executor` do quick-start e use `argo submit --serviceaccount NOME`. Anote a mensagem exata, porque ela mostra bem o que o executor precisa gravar.

## 4. Sem compactar, opcional e HTTP
```bash
argo submit -n argo --watch artifact-sem-compactar.yaml
```
Perguntas: (a) o que muda no objeto salvo no MinIO com `archive.none`? (b) o que acontece com `optional: true` quando o arquivo não existe? (c) de onde vem o artifact de entrada do passo `baixar-http`? (O último passo precisa de acesso à internet a partir do cluster.)

## 5. Garbage collection
```bash
argo submit -n argo --watch artifact-gc.yaml
argo delete -n argo @latest
```
**Atenção:** o `artifactGC` roda com o ServiceAccount indicado em `artifactGC.serviceAccountName` e precisa de permissões extras (objetos `workflowartifactgctasks`). Se ele não tiver, o delete do Workflow fica preso num finalizer — remova com `kubectl -n argo patch wf NOME --type merge -p '{"metadata":{"finalizers":null}}'` e anote o que aprendeu. Confira no console do MinIO (`kubectl -n argo port-forward svc/minio 9001:9001`, depois http://localhost:9001, usuário `admin`, senha `password123`) que o objeto sumiu depois do `delete`.

## 6. O que memorizar
| Pergunta de prova | Resposta |
|---|---|
| Arquivo grande entre passos? | artifact, não parameter nem `result` (256 kb) |
| Onde se configura o repositório? | `workflow-controller-configmap` ou `artifact-repositories` |
| Como evitar tar.gz? | `archive: none: {}` |
| Arquivo pode não existir? | `optional: true` |
| Limpar artifacts do repositório? | `artifactGC` |
| Fontes de input além do repositório? | `git`, `http`, `s3`... |

## 7. Limpeza
```bash
argo delete -n argo --all
kubectl delete -f 02-artifact-repositories.yaml -f 01-bucket-job.yaml -f 00-minio.yaml
```
