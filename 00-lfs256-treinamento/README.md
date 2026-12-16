# Treinamento oficial LFS256 — acompanhamento

> Aqui ficam o **ponto em que você está** no curso *DevOps and Workflow Management with Argo (LFS256)*, anotações em português e os **blocos de código** das lições, prontos para copiar. Cada lição nova que você enviar entra nesta pasta.
>
> O texto das lições é conteúdo protegido da Linux Foundation; por isso aqui estão resumos próprios e os manifestos (que são os exemplos padrão da documentação do Argo CD), revisados.

## Onde você está
| Módulo | Lição | Status |
|---|---|---|
| 03. Argo CD | Introduction, Overview, The Architecture, Core Components, Reconciliation and Synchronization Control | concluídas |
| 03. Argo CD | **Objects & Resources → Simplifying Application Management** | **em andamento (esta página)** |
| 03. Argo CD | **Argo CD Extensions & Integrations** (Plugins in Action: Notifications and Beyond) | **em andamento: lab `01-argocd/07-notifications`** |
| 03. Argo CD | **Best Practices** (Securing Argo CD: RBAC, segredos, atualização) | **página enviada: lab `01-argocd/08-autenticacao-tokens-sso`** |
| 03. Argo CD | Note on Helm and Kustomize | pendente (lab 01-argocd/03-helm-kustomize) |
| Todos | **Lab Exercises (PDF com 9 labs: 3.1 a 6.2)** | **recebido e mapeado: veja `exercicios-oficiais.md`** |
| 03. Argo CD | Lab 3.1 Installing Argo CD, Lab 3.2 Managing Applications | vistos no curso (marcados no portal); refazer na VM com `01-argocd/09-mini-lab-3-2-app-do-curso` |
| 03. Argo CD | **Lab 3.3 Security and RBAC** | **em andamento; fazer amanhã com `01-argocd/10-mini-lab-3-3-rbac-do-curso`** |
| 03. Argo CD | Knowledge Check (Chapter 3 Quiz) | pendente; depois dele o capítulo 3 termina |
| 04. Argo Workflows | Introduction, Core Concepts, Architecture, Use Cases, Lab Exercises, Knowledge Check | **próximo módulo** (labs: `03-workflows/`) |

---

> **Exercícios oficiais:** o roteiro completo dos 9 labs do PDF, com comandos, pegadinhas e o lab equivalente aqui, está em **`exercicios-oficiais.md`** (menu à esquerda, nesta pasta).

---

## Lição: Objects & Resources — Simplifying Application Management

Ideia central: o Argo CD é configurado por **CRDs e por Secrets/ConfigMaps rotulados**, todos no namespace do Argo CD (`argocd`). Dá para gerenciar tudo de forma declarativa, inclusive o próprio Argo CD.

### Os quatro objetos da lição
| Objeto | Para que serve | O que cai na prova |
|---|---|---|
| **Application** (CRD) | uma instância a implantar: `source` (repo, revisão, path), `destination` (cluster + namespace), `project`, `syncPolicy`, overrides | vive no namespace `argocd`; `destination` e `source` são campos de `spec` |
| **AppProject** (CRD) | agrupa Applications e restringe o que elas podem usar: `sourceRepos`, `destinations`, `clusterResourceWhitelist/Blacklist`, roles, sync windows | o projeto `default` é permissivo; restrição vem do AppProject |
| **Secret de repositório** | credenciais para repositório privado | label `argocd.argoproj.io/secret-type: repository` |
| **Secret de cluster** | credenciais de um cluster externo | label `argocd.argoproj.io/secret-type: cluster`; campos `name`, `server`, `config` (JSON com `bearerToken` e `tlsClientConfig`) |

Complementos úteis para a prova (não estão nesta página do curso): existe também o label `repo-creds` (credencial-modelo que vale para vários repositórios com o mesmo prefixo de URL), e `argocd cluster add` cria a ServiceAccount `argocd-manager` e registra o cluster por você.

### Dois cuidados com o exemplo do curso
1. No exemplo de **Application** do material, a indentação extraída mostra `destination` fora de `spec` e `path` desalinhado. Num YAML real, `destination` fica **dentro** de `spec`, no mesmo nível de `source`. Os manifestos desta pasta já estão corrigidos.
2. O exemplo de Secret de cluster não mostra `namespace`. O Secret precisa estar no namespace `argocd`, senão o Argo CD não o enxerga.

Também vale lembrar que `sourceRepos: ['*']` e `clusterResourceWhitelist` com `'*'` deixam o projeto aberto demais para produção real; há uma versão restrita ao lado.

### Manifestos desta lição
Os arquivos estão em `manifests/` (abra pelo menu à esquerda):
- `01-application.yaml` — Application `guestbook-lfs` (corrigida)
- `02-appproject-production.yaml` — AppProject do exemplo
- `03-appproject-production-restrito.yaml` — versão restrita
- `04-app-no-projeto-production.yaml` — Application que o projeto deve **bloquear**
- `05-repo-secret.yaml` — Secret de repositório (placeholders)
- `06-cluster-secret.yaml` — Secret de cluster (dados fictícios)

### Mini-lab (20 min)
```bash
kubectl apply -f manifests/01-application.yaml
argocd app sync guestbook-lfs
argocd app get guestbook-lfs
```
1. Confira em `argocd app get` o **Project**, **Repo**, **Target** e **Destination**.

```bash
kubectl apply -f manifests/02-appproject-production.yaml
kubectl apply -f manifests/04-app-no-projeto-production.yaml
argocd app get guestbook-prod
argocd app sync guestbook-prod
```
2. O Argo CD deve recusar o destino, porque o namespace não é permitido no projeto `production` (provavelmente como condição de erro na Application, como `InvalidSpecError`, ou recusando o sync). Anote a mensagem exata. Depois edite o manifesto trocando o namespace para `production`, aplique de novo e sincronize.

```bash
kubectl apply -f manifests/06-cluster-secret.yaml
argocd cluster list
kubectl -n argocd get secret -l argocd.argoproj.io/secret-type
```
3. O cluster fictício aparece, mas com falha de conexão. O segundo comando lista todos os Secrets rotulados (repository, cluster...).

```bash
# edite o 05 com um repositório privado seu (ou deixe como está só para ver a estrutura)
kubectl apply -f manifests/05-repo-secret.yaml
argocd repo list
```
4. Confira que o repositório aparece em `argocd repo list`. Com dados falsos o status será `Failed`.

### Limpeza
```bash
argocd app delete guestbook-lfs guestbook-prod -y
kubectl -n argocd delete secret private-repo-creds external-cluster-creds --ignore-not-found
kubectl -n argocd delete appproject production production-restrito --ignore-not-found
```

### Para memorizar
- Application, AppProject, Secrets de repo e de cluster: **tudo no namespace `argocd`**.
- Rótulos: `secret-type: repository` e `secret-type: cluster`.
- Não guarde credenciais reais em Git sem criptografia (use Sealed Secrets, External Secrets ou aplique fora do Git).
- O `default` project é permissivo; restrinja com um AppProject próprio.
