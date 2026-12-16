# LFS256 — Exercícios oficiais (Lab Exercises), guia por lab

> **PDF:** `LFS256-v11.07.2025 Lab Exercises` (77 páginas, 9 labs). O arquivo original você baixa pelo chat, porque o artefato não hospeda PDF. O texto do PDF é protegido pela Linux Foundation; aqui está o **roteiro em palavras próprias**, os comandos essenciais, as diferenças para o nosso ambiente e **onde praticar cada lab** na versão melhorada deste repositório.
>
> **Versões do curso:** Argo CD CLI **v3.1.8**, Argo Workflows **v3.7.3**, Argo Rollouts **v1.8.3**. No nosso lab: Argo CD 3.6.3, Workflows 4.1.7, Rollouts 1.10.2. Os conceitos de prova são os mesmos; só mudam detalhes de flags e UI.
>
> **Ambiente do curso × o nosso:** o curso usa `kubectl port-forward` e `localhost`; nós usamos NodePort e o IP `192.168.56.105` (host-only). O curso instala Workflows com `install.yaml` (**cluster-wide**); nós usamos `quick-start-minimal` (**só no namespace argo**).

## Mapa: lab do PDF → onde praticar aqui
| Lab do PDF | Assunto | Equivale a | Cobertura |
|---|---|---|---|
| 3.1 | Instalar Argo CD, UI e CLI | `00-preparacao/` (`03-argo.sh`) | completa |
| 3.2 | Gerenciar apps: criar, sync, atualizar, rollback, excluir | `01-argocd/01-gitops-basico` + `06-rollback-e-delecao` + **`09-mini-lab-3-2-app-do-curso`** (usa o repositório do curso, na UI) | completa |
| 3.3 | Segurança e RBAC | `01-argocd/05-rbac-contas-locais` + **`10-mini-lab-3-3-rbac-do-curso`** (roteiro do PDF na UI) | completa |
| 4.1 | Instalar Argo Workflows, UI e CLI | `00-preparacao/` + `03-workflows/01-fundamentos` | completa |
| 4.2 | DAG simples com WorkflowTemplate | `03-workflows/01-fundamentos` (extra **templateRef**, novo) | completa |
| 4.3 | Pipeline CI/CD com Workflows | **`03-workflows/06-ci-cd-steps`** (novo) | completa |
| 5.1 | Instalar Argo Rollouts, plugin e dashboard | `00-preparacao/` + `02-rollouts/01-bluegreen` | completa |
| 5.2 | Blue-green | `02-rollouts/01-bluegreen` | completa |
| 5.3 | Migrar Deployment para Rollout | **`02-rollouts/04-workloadref-migracao`** (novo) | completa |
| 6.1 | Argo Events: webhook → Workflow | `04-events/01-webhook-para-workflow` | completa |
| 6.2 | Argo Events + Apache Pulsar | **`04-events/03-pulsar`** (novo) | completa |

---

## Lab 3.1 — Instalar o Argo CD
**Objetivo:** ter o Argo CD rodando, com acesso pela UI e pelo CLI.

**Roteiro**
1. Criar o namespace `argocd`.
2. Aplicar o manifesto de instalação `stable` do repositório do Argo CD no namespace.
3. Conferir os pods.
4. Expor o `argocd-server` com `kubectl port-forward svc/argocd-server -n argocd 8080:443 --address 0.0.0.0`.
5. Obter a senha inicial do `admin` no Secret `argocd-initial-admin-secret` (campo `password`, em base64).
6. Abrir `https://localhost:8080` e aceitar o certificado autoassinado.
7. Instalar o CLI `argocd` e fazer `argocd login localhost:8080 --username admin --password <senha>`.

**Comandos-chave**
```bash
kubectl create namespace argocd
kubectl apply -n argocd -f https://raw.githubusercontent.com/argoproj/argo-cd/stable/manifests/install.yaml
kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath="{.data.password}" | base64 -d; echo
argocd login localhost:8080 --username admin --password <SENHA>
```
**Pegadinhas**
- A UI usa **HTTPS**. Abrir `http://` dá erro no servidor e **derruba o port-forward**.
- O login do CLI avisa de certificado desconhecido (`x509`); por isso o `--insecure` ou a resposta `y`.
- O usuário embutido é `admin`; a senha inicial é gerada e fica num Secret.

**Aqui:** o `03-argo.sh` instala tudo e publica a UI em `https://192.168.56.105:30443`. Veja `00-preparacao/README.md`.

---

## Lab 3.2 — Gerenciar aplicações com o Argo CD
**Objetivo:** implantar um app com GitOps, atualizar, fazer rollback e excluir.

**Roteiro**
1. Fazer *fork* do repositório de exemplo do curso (`lftraining/LFS256-code`). No fork, em `argocd/example-app/service.yaml`, mudar `targetPort` para `80`.
2. Na UI, **+ New App**: nome (ex.: `example-app`), projeto `default`, opção **Auto-Create Namespace**, URL do seu fork, *path* `argocd/example-app`, cluster `https://kubernetes.default.svc`, namespace de sua escolha, **Create**.
3. O app nasce **OutOfSync**. Clicar **Sync → Synchronize**; vira *Synced* e *Healthy/Progressing*.
4. Abrir o app: `replicas: 2` do Deployment dá **2 pods**. O Service chama `argocd-example-app-service`.
5. `kubectl port-forward svc/argocd-example-app-service 9090:3000 --address 0.0.0.0` e abrir `http://localhost:9090` → "Application Version: 1.0.0".
6. **Atualizar:** no fork, mudar a tag da imagem (`liquidreply/argocd-example-app:1` → `:2`), commit e push. **Refresh** na UI → OutOfSync → sync. Refaça o port-forward → "2.0.0".
7. **Auto-Sync:** *App Details → Enable Auto-Sync*. Daí em diante, qualquer mudança no Git sincroniza sozinha.
8. **Rollback:** botão **History and Rollback**, menu (⋮) da revisão desejada → *Rollback*. Com auto-sync ligado, a UI pede para **desativá-lo**. O app fica OutOfSync e volta a responder 1.0.0.
9. **Excluir:** botão **Delete** e escolher a política:
   - **Foreground:** apaga os filhos primeiro, depois o Application.
   - **Background:** apaga o Application e deixa o Kubernetes limpar os filhos.
   - **Do not touch:** apaga só o Application; os recursos ficam no cluster (non-cascade).

**Pegadinhas**
- Rollback **não muda o Git**: o app fica OutOfSync.
- Rollback com auto-sync ligado não é permitido.
- O Application "dono" dos recursos: apagar o Application com cascata remove deployments e services.

**Aqui:** `01-argocd/01-gitops-basico` (sync, drift, selfHeal, prune) e **`01-argocd/06-rollback-e-delecao`** (atualizar pela Git, histórico, rollback, as 3 políticas e o finalizer).

---

## Lab 3.3 — Segurança e RBAC
**Objetivo:** criar um usuário local e limitar o que ele pode fazer.

**Roteiro**
1. `kubectl edit cm argocd-cm -n argocd` e, em `data`, criar `accounts.developer: login`.
2. Logar como admin e definir a senha: `argocd account update-password --account developer --new-password ...`.
3. `kubectl edit cm argocd-rbac-cm -n argocd` e criar:
   - `p, role:synconly, applications, sync, */*, allow`
   - `g, developer, role:synconly`
   - `policy.default: role:readonly`
4. Recriar o app do lab 3.2 como admin (se tiver sido excluído).
5. Entrar como `developer`: **sync funciona**; **delete e outras ações são negadas**.

**Como ler a regra**
- `p` = política (papel, recurso, ação, objeto, efeito). `g` = liga um usuário/grupo a um papel.
- `*/*` = `projeto/app`.
- `policy.default` = papel de todo usuário autenticado.

**Pegadinhas**
- `accounts.<nome>: login` só dá acesso por UI/CLI; para token de API a capacidade é `apiKey`.
- O `policy.default` **não pode ser bloqueado por `deny`**.
- A senha não fica no ConfigMap.
- O trecho `policy.csv: |` precisa estar dentro de `data:`.

**Aqui:** `01-argocd/05-rbac-contas-locais`, com testes offline (`argocd admin settings rbac validate` e `can`) e na conta real (`argocd account can-i`).

---

## Lab 4.1 — Instalar o Argo Workflows
**Objetivo:** instalar, acessar a UI e instalar o CLI.

**Roteiro**
1. Criar o namespace `argo` e aplicar o `install.yaml` da versão v3.7.3.
2. Conferir os pods: `argo-server` e `workflow-controller`.
3. A UI usa por padrão o modo de autenticação **client** (exige token do Kubernetes). Para o laboratório, trocar para **server** com um `kubectl patch` nos `args` do Deployment: `["server","--auth-mode=server"]`.
4. `kubectl -n argo port-forward deployment/argo-server 2746:2746 --address 0.0.0.0` e abrir `https://localhost:2746` (HTTPS).
5. Instalar o CLI `argo` (`.gz` do release, `gunzip`, `chmod +x`) e conferir `argo version`.
6. Comandos mais usados: `argo list`, `argo get <wf>`, `argo submit <arquivo>`, `argo watch <wf>`, `argo template list`, `argo logs <wf>`.

**Pegadinhas**
- O CLI tem **dois modos**: *Kubernetes API* (padrão; não precisa do Argo Server, mas **não** suporta workflows grandes nem o arquivo/archive) e via **Argo Server**.
- `--auth-mode=server` é só para laboratório (a UI passa a agir com a permissão da ServiceAccount do servidor).
- O curso recomenda um namespace por ferramenta (`argocd`, `argo`, `argo-rollouts`, `argo-events`).

**Aqui:** `03-argo.sh workflows` e `03-workflows/01-fundamentos`.

---

## Lab 4.2 — DAG simples com WorkflowTemplate
**Objetivo:** montar o diamante A → (B, C) → D reaproveitando um template.

**Roteiro**
1. Criar um **WorkflowTemplate** `echo-template` com um template `echo` (parâmetro `message`).
2. Criar um **Workflow** com `dag`: A sem dependência; B e C dependem de A; D depende de B e C. Cada tarefa chama o template pelo `templateRef` e passa `message`.
3. Dar `admin` à ServiceAccount `default` do namespace só para o laboratório: `kubectl create rolebinding default-admin --clusterrole=admin --serviceaccount=argo:default -n argo`.
4. `kubectl apply` do template; `kubectl create -f` do workflow (usa `generateName`).
5. Conferir com `kubectl get workflowtemplates`, `kubectl get workflow`, `argo list`, `argo get`, `argo logs`.
6. Limpar o workflow e o template.

**Resultado esperado:** A primeiro; B e C **em paralelo**; D por último. Um pod por tarefa.

**Pegadinhas**
- Use `kubectl create` (não `apply`) para `generateName`.
- `templateRef` ≠ `workflowTemplateRef`.
- O `serviceAccountName` do WorkflowTemplate não é herdado por quem o chama via `templateRef`.

**Aqui:** `03-workflows/01-fundamentos` (`echo-workflowtemplate.yaml` e `dag-diamond-templateref.yaml`).

---

## Lab 4.3 — CI/CD com Argo Workflows
**Objetivo:** pipeline Python com **build → test → deploy** em `steps`.

**Roteiro**
1. Definir o Workflow `python-app` com três etapas sequenciais; cada uma é um template de container com imagem Python.
2. A etapa **test** monta um volume com os testes e roda `python -m unittest discover`.
3. A etapa **deploy** apenas imprime "deploy" (no mundo real: push da imagem e deploy).
4. Aplicar no namespace `argo`, conferir com `argo get`, `kubectl get pods -n argo` e `argo logs`.

**Pegadinhas**
- No PDF o diretório de testes é um `hostPath` fictício, então o teste roda **0 testes** e passa.
- `volumes` é campo do template; `volumeMounts` do container.
- Em `steps`, etapas são sequenciais e itens da mesma etapa rodam em paralelo.

**Aqui:** `03-workflows/06-ci-cd-steps` (testes num ConfigMap e experimento de falha).

---

## Lab 5.1 — Instalar o Argo Rollouts
**Objetivo:** cluster local, controller, plugin do kubectl e dashboard.

**Roteiro**
1. (Se ainda não tiver) instalar Docker, `kind` e `kubectl`; `kind create cluster`.
2. Criar o namespace `argo-rollouts` e aplicar o `install.yaml` v1.8.3 (CRDs + controller).
3. Instalar o **plugin** `kubectl-argo-rollouts` (Rollouts usa um plugin do kubectl como CLI).
4. `kubectl argo rollouts dashboard` → UI em `http://localhost:3100`.
5. Comandos: `kubectl get rollout`, `kubectl argo rollouts get rollout`, `promote`, `undo`.

**Pegadinhas**
- O CLI do Rollouts **não** é um binário `argo`: é o plugin `kubectl argo rollouts`.
- O dashboard mostra "Loading…" se não houver Rollouts, e "connection refused" no log inicial é normal.

**Aqui:** `03-argo.sh rollouts` e `02-rollouts/01-bluegreen` (dashboard via túnel SSH).

---

## Lab 5.2 — Blue-green com Argo Rollouts
**Objetivo:** ver o fluxo: criar, atualizar, promover e reverter.

**Roteiro**
1. Criar um `Rollout` (2 réplicas, imagem `rollouts-demo:blue`) com `strategy.blueGreen`: `activeService`, `previewService` e `autoPromotionEnabled: false`.
2. Sem os Services, o Rollout fica **Degraded** com `InvalidSpec` (service não encontrado). Criar os dois Services (selector `app: rollout-bluegreen`) → vira **Healthy**.
3. **Atualizar** a imagem para `:green`: o Rollout fica **Paused** (`BlueGreenPause`); existem **2 ReplicaSets**; o novo é o *preview*.
4. `kubectl argo rollouts promote` → o novo vira *stable, active* e o selector do Service ganha o `rollouts-pod-template-hash` novo; o antigo escala para zero após um atraso.
5. **Rollback:** `kubectl argo rollouts undo` → volta a **Paused** (a versão antiga vira preview). É preciso `promote` de novo.
6. Limpar o Rollout e os Services.

**Pegadinhas**
- `undo` sozinho **não** reativa a versão antiga; com `autoPromotionEnabled: false` ainda falta o `promote`.
- Os Services do PDF usam `targetPort: 80`, mas o container escuta na `8080`. Os *endpoints* aparecem com `:80`, então o tráfego real não chegaria ao app. Em nosso lab os Services apontam para `8080`.
- Os Services **precisam existir**; o Rollout não os cria.

**Aqui:** `02-rollouts/01-bluegreen`.

---

## Lab 5.3 — Migrar um Deployment para Rollout
**Objetivo:** adotar Rollouts sem reescrever o Deployment.

**Roteiro**
1. Criar um Deployment `nginx-deployment` com 3 réplicas.
2. Criar um `Rollout` com `workloadRef` apontando para esse Deployment e `strategy.canary` (`setWeight: 20`, `pause: {duration: 10s}`).
3. Resultado: **6 pods** (3 do Deployment + 3 do Rollout).
4. **Zerar o Deployment** à mão (`kubectl scale ... --replicas=0`).
5. Repetir com `workloadRef.scaleDown: onsuccess` para o controller fazer isso sozinho. Opções: `never`, `onsuccess`, `progressively`.
6. Limpar.

**Pegadinhas**
- O Rollout **não tem `template`**: ele usa o do Deployment.
- `scaleDown` fica dentro de `workloadRef`.
- Mudanças de versão continuam no **Deployment**.

**Aqui:** `02-rollouts/04-workloadref-migracao`.

---

## Lab 6.1 — Argo Events: webhook dispara um Workflow
**Objetivo:** um `curl` dispara um Workflow.

**Roteiro**
1. Instalar o Argo Workflows (como no lab 4.1) e abrir a UI.
2. Criar o namespace `argo-events` e aplicar o `install.yaml` do Argo Events.
3. Aplicar o **validating webhook** do Argo Events.
4. Criar o **EventBus** nativo (`native.yaml` de exemplo).
5. Criar o **EventSource** de webhook (exemplo oficial).
6. Aplicar o **RBAC** de Sensor e de Workflow no namespace `argo-events`.
7. Criar o **Sensor** `webhook`: dependência `test-dep` (`eventSourceName: webhook`, `eventName: example`) e trigger `k8s` com `operation: create` de um Workflow `cowsay`. O `parameters` copia `body` do evento para `spec.arguments.parameters.0.value`.
8. Fazer `port-forward` do pod do EventSource para a porta 12000 e `curl -d '{"message":"..."}' -H "Content-Type: application/json" -X POST http://localhost:12000/example`.
9. Na UI do Workflows, escolher o namespace `argo-events` e ver o Workflow e o parâmetro `message`.

**Pegadinhas**
- Fluxo: **EventSource → EventBus → Sensor → trigger**.
- O Sensor precisa de **ServiceAccount com permissão** para criar Workflows (erro clássico: *forbidden*).
- No curso o Workflow nasce em `argo-events` (Workflows cluster-wide). No nosso lab nasce em `argo`.
- `dataKey: body` entrega o corpo inteiro; `body.message` navega no JSON.

**Aqui:** `04-events/01-webhook-para-workflow` e `04-events/02-calendar-e-filtros`.

---

## Lab 6.2 — Argo Events com Apache Pulsar
**Objetivo:** usar um sistema de mensagens externo como fonte de eventos.

**Roteiro**
1. Subir o Pulsar (standalone) em `argo-events`.
2. (Opcional, cliente externo) `port-forward` da porta `6650`.
3. Criar o **EventSource** `pulsar` (evento `example`, tópico `test`).
4. Criar o **Sensor** `pulsar` com o mesmo desenho do lab 6.1.
5. Publicar a mensagem `Test` no tópico `test` com `pulsar-client produce`.
6. Ver o Workflow e os logs do pod.
7. A saída mostra `VGVzdA==`: o corpo vem em **base64**; `echo ... | base64 -d` mostra `Test`.

**Pegadinhas**
- Corpo em base64 é comportamento do Pulsar no Argo Events; `jsonBody: true` (com mensagem JSON válida) permite `body.campo`.
- O Sensor referencia o **nome do EventSource** e o **nome do evento**.

**Aqui:** `04-events/03-pulsar`.

---

## Roteiro de estudo sugerido com este PDF
1. Faça os labs **na ordem do PDF** (3.1 → 6.2), mas nas versões deste repositório (marcadas em negrito na tabela de mapa).
2. Depois de cada módulo, rode o simulado do domínio (aba *Mock exams*, sets 1–5 e o set 7).
3. Anote dúvidas na aba *Pontos de atenção*: as dicas deste PDF já estão lá com a data de hoje.
