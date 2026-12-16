# Lab 01.08 — Autenticação no Argo CD: contas, tokens, SSO, segredos e hardening

> **Domínio:** Argo CD (34%) — *segurança, autenticação × autorização, RBAC, tokens de automação, SSO, gestão de segredos*. Complementa o **lab 05** (contas locais e RBAC) e a lição *Best Practices → Securing Argo CD*.
> **Tempo:** 60 min · **Memória extra:** nenhuma.
> **Status:** YAMLs validados por sintaxe e schema; comandos conferidos na documentação do Argo CD e no CLI. **Não executado no seu cluster ainda.** A parte de SSO com IdP real não dá para executar sem uma conta externa; há um experimento opcional com conector de teste, marcado como experimental.

## O mapa: **autenticação** (quem é você) × **autorização** (o que pode)
Toda chamada à API do Argo CD usa um **JWT**. A diferença está em **quem emite** o token:

| Caminho | Quem emite o JWT | Validade | Observações |
|---|---|---|---|
| **Usuário local** (`admin` e `accounts.*` com `login`) | o próprio Argo CD (usuário/senha → `/api/v1/session`) | 24 h | senha em **bcrypt** no `argocd-secret`; trocar a senha do admin revoga os tokens dele |
| **SSO** (Dex embutido ou OIDC direto) | o provedor de identidade (IdP) | definida pelo IdP (Dex: 24 h) | o RBAC lê as **claims** do token (ex.: `groups`) |
| **Tokens de automação** | o próprio Argo CD | você escolhe (`--expires-in`) ou **sem expiração** (padrão do CLI) | de conta local com `apiKey`, ou de **papel de AppProject** |

**Autorização:** o Argo CD compara cada grupo do token com as regras do RBAC (`argocd-rbac-cm`) e com os papéis dos AppProjects. Qualquer regra que combine libera a ação.

## Parte 1 — Conta de robô com token de API
```bash
kubectl apply -f appproject-auth.yaml -f app-auth.yaml           # (REPO_URL_PLACEHOLDER já ajustada)
kubectl -n argocd patch cm argocd-cm --type merge --patch-file argocd-cm-contas.patch.yaml
kubectl -n argocd patch cm argocd-rbac-cm --type merge --patch-file argocd-rbac-cm-auth.patch.yaml
argocd account list                                              # ci-bot com capacidade apiKey; ops com login
```
Login como admin (como no lab 05) e gere o token **curto**:
```bash
TOKEN=$(argocd account generate-token --account ci-bot --expires-in 1h)
S=192.168.56.105:30443
argocd app get  auth-alvo --server $S --insecure --auth-token "$TOKEN"     # permitido (get)
argocd app sync auth-alvo --server $S --insecure --auth-token "$TOKEN"     # permitido (sync)
argocd app delete auth-alvo -y --server $S --insecure --auth-token "$TOKEN" # PermissionDenied
```
Revogar: `argocd account get --account ci-bot` mostra os tokens e seus IDs; remova com `argocd account delete-token --account ci-bot <ID>`.

**Pontos de atenção**
- Sem `--expires-in` o token **nunca expira**. Se vazar (log de CI, commit), vale para sempre até ser revogado.
- A conta do robô tem só `apiKey`: **não** entra pela UI (`login`).
- Quem manda é o RBAC: o `ci-bot` só tem `get` e `sync` em `auth-lab/auth-alvo` (formato `<projeto>/<app>`). Atenção: o `policy.default: role:readonly` ainda se aplica a todo autenticado.

## Parte 2 — Papel do **AppProject** (JWT escopado ao projeto)
O `appproject-auth.yaml` define o papel `deployer` com políticas no formato obrigatório `proj:<projeto>:<papel>`.
```bash
argocd proj role list auth-lab
TOKEN2=$(argocd proj role create-token auth-lab deployer --expires-in 30m)
argocd app sync auth-alvo --server $S --insecure --auth-token "$TOKEN2"    # permitido
argocd proj role get auth-lab deployer                                      # mostra o token pelo "issued at" (ID)
argocd proj role delete-token auth-lab deployer <ISSUED-AT>                 # revoga
argocd app sync auth-alvo --server $S --insecure --auth-token "$TOKEN2"    # agora falha
```
**Diferenças para a conta local (`ci-bot`)**
| | Conta local `apiKey` | Papel do AppProject |
|---|---|---|
| Onde se define | `argocd-cm` + `argocd-rbac-cm` (global) | dentro do AppProject (`spec.roles`) |
| Alcance | o que o RBAC global permitir | **só** aquele projeto; não ganha permissão fora dele |
| Revogação | `argocd account delete-token` | `argocd proj role delete-token` |
| Uso típico | automação ampla (admin do cluster) | pipeline de CI de **um** time |

Os tokens não ficam guardados no Argo CD: só aparecem **na criação**. Alterar as políticas do papel vale imediatamente para o token já emitido.

`groups:` dentro do papel (aqui `auth-devs`) liga um **grupo do SSO** ao papel; a regra gerada é `g, auth-devs, proj:auth-lab:deployer`.

## Parte 3 — SSO (Dex e OIDC)
Duas formas, ambas em `argocd-cm`:

| Opção | Chave | Quando usar |
|---|---|---|
| **Dex embutido** | `dex.config` (lista de `connectors`: GitHub, OIDC, LDAP, SAML...) | vários IdPs, ou IdP que o Dex já sabe conectar |
| **OIDC direto** | `oidc.config` (`name`, `issuer`, `clientID`, `clientSecret`) | IdP OIDC padrão (Okta, Keycloak, Entra...) sem Dex |

Requisitos e armadilhas
1. `url` em `argocd-cm` **é obrigatório** e deve ser o endereço que o navegador usa; a URL de callback do IdP é `<url>/api/dex/callback`.
2. O segredo do cliente fica em **`argocd-secret`** e entra como `$dex.github.clientSecret` (ou `$<outro-secret>:chave`; esse outro Secret precisa do label `app.kubernetes.io/part-of: argocd`).
3. Depois de logar, o RBAC lê as claims escolhidas em `scopes` (padrão do exemplo: `[groups, email]`). `g, <grupo>, role:...` associa o grupo do IdP a um papel.
4. No CLI: `argocd login <servidor> --sso`; para ver o que o token carrega: `argocd account get-user-info`.

`sso-github.exemplo.yaml` mostra a configuração completa de referência (não aplique sem um OAuth App).

### Experimento opcional e **experimental** — usuário de teste
O `sso-mock.experimental.patch.yaml` usa o conector de teste do Dex (`mockCallback`), que faz login de um usuário fictício sem IdP real. Ele **não aparece na documentação do Argo CD**; confirme na sua versão.
```bash
kubectl -n argocd patch cm argocd-cm --type merge --patch-file sso-mock.experimental.patch.yaml
kubectl -n argocd rollout restart deploy/argocd-dex-server deploy/argocd-server
kubectl -n argocd logs deploy/argocd-dex-server --tail=20      # sem erro de "unknown connector type"?
```
Na UI aparece o botão **Log in via Usuario de teste**. Depois de logar, rode `argocd account get-user-info` (via `argocd login ... --sso`) e veja o usuário e os grupos que vieram. Para voltar: remova as chaves `url` e `dex.config` do `argocd-cm` e reinicie os dois deployments.

## Parte 4 — Segredos (o ponto "Manage Secrets Securely" do slide)
### 4a. Base64 **não** é criptografia
```bash
kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}'; echo       # texto em base64
kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d; echo
```
Quem pode **ler Secrets** no namespace lê a senha. Proteja o acesso ao `argocd` com RBAC do Kubernetes e use criptografia em repouso no datastore do cluster (no K3s há opção própria para isso; confira a documentação do K3s).

### 4b. O que cada Secret do Argo CD guarda
| Secret | Conteúdo |
|---|---|
| `argocd-secret` | hash bcrypt das senhas locais, `server.secretkey` (assina os tokens), segredos de SSO |
| `argocd-initial-admin-secret` | senha inicial do admin (pode apagar depois de trocar a senha) |
| Secrets com label `argocd.argoproj.io/secret-type` (`repository`, `repo-creds`, `cluster`) | credenciais de repositório e de cluster |
| `argocd-notifications-secret` | tokens de Slack, e-mail etc. (lab 07) |

### 4c. Como entregar segredos às **aplicações** (GitOps)
O Argo CD documenta duas famílias de abordagem:

| Abordagem | Exemplos | Avaliação da documentação |
|---|---|---|
| **No cluster de destino** — o segredo é criado lá e o Argo CD nunca o vê | Sealed Secrets, External Secrets Operator, Secrets Store CSI Driver, Vault Secrets Operator | **recomendada** |
| **Na geração do manifesto** — um plugin injeta o segredo ao renderizar | plugins de gerenciamento de configuração (ex.: argocd-vault-plugin) | **desencorajada**: o Argo CD guarda manifestos gerados em texto puro no cache (Redis) |

Regra de ouro: **nunca** commite um `Secret` com valor real no Git.

## Parte 5 — Hardening (os três pontos do slide e mais)
| Prática | Como verificar/aplicar aqui |
|---|---|
| **RBAC com menor privilégio** | `policy.default` mínimo, papéis por função, auditar `argocd-rbac-cm`; testar com `argocd admin settings rbac can ...` (lab 05) |
| **Desativar o `admin`** depois de ter outro administrador | `argocd-cm-disable-admin.patch.yaml` (só depois de testar o login da conta `ops`; para voltar: `admin.enabled: "true"`) |
| **Limitar tentativas de login** | variáveis `ARGOCD_SESSION_FAILURE_MAX_FAIL_COUNT` (padrão 5) e `ARGOCD_SESSION_FAILURE_WINDOW_SECONDS` (padrão 300) |
| **Sem acesso anônimo** | `users.anonymous.enabled` ausente/false; se ligar, crie um papel mínimo em `policy.default` |
| **Tokens curtos** | sempre `--expires-in`; rotacione pela CI |
| **Rede** | a instalação traz **NetworkPolicies**: `kubectl -n argocd get networkpolicy` (7 no manifesto da versão que conferi) |
| **TLS** | toda comunicação interna usa TLS; `--tlsminversion 1.2` no `argocd-server` |
| **Superfície da API** | `server.disable.swagger.ui: "true"` em `argocd-cmd-params-cm` desliga o Swagger |
| **Manter atualizado** | rotina de checar versões, testar em *staging*, aplicar com estratégia de rollout padrão; `argocd version` mostra cliente e servidor |
| **Auditoria** | logs dos componentes (`kubectl -n argocd logs deploy/argocd-server`) e eventos do Kubernetes; envie para um coletor central |

## O que memorizar
1. A API só aceita **JWT**; muda quem emite: o Argo CD (local/automação) ou o IdP (SSO).
2. Token de conta local: capacidade **`apiKey`**; sem `--expires-in` **não expira**.
3. Papel de AppProject: políticas `proj:<projeto>:<papel>`, token escopado ao projeto, `groups` liga grupos do SSO.
4. SSO: `url` obrigatório; **Dex** (`dex.config`) ou **OIDC direto** (`oidc.config`); segredo do cliente em `argocd-secret` com `$chave`.
5. RBAC avalia as **claims** definidas em `scopes` (ex.: `groups`).
6. Segredos de apps: preferir **no cluster de destino** (Sealed Secrets, External Secrets); evitar injeção na geração de manifesto.
7. Desative o `admin` quando houver outro administrador; limite tentativas de login; mantenha o Argo CD atualizado.

## Perguntas
1. Qual a diferença de quem emite o JWT de um usuário SSO e o de um papel de AppProject?
2. Por que `argocd account generate-token` sem `--expires-in` é arriscado?
3. Onde fica o segredo do cliente de um conector do Dex e como o `argocd-cm` o referencia?
4. Qual abordagem de segredos o Argo CD recomenda e por que a outra é desencorajada?
5. Que formato precisa ter a política dentro de um papel de AppProject?

<details><summary>Respostas</summary>

1. SSO: o IdP emite; papel de AppProject: o próprio Argo CD emite, com escopo limitado ao projeto.
2. O token nunca expira; se vazar, continua válido até ser revogado.
3. No `argocd-secret`; o `argocd-cm` usa `$dex.<nome>.clientSecret`.
4. Segredos criados no cluster de destino, sem que o Argo CD os veja; a injeção na geração guarda manifestos com segredo em texto puro no cache.
5. `p, proj:<projeto>:<papel>, <recurso>, <ação>, <objeto>, allow`.
</details>

## Limpeza
```bash
argocd app delete auth-alvo --cascade -y
kubectl delete appproject auth-lab -n argocd
kubectl -n argocd patch cm argocd-cm --type json -p '[{"op":"remove","path":"/data/accounts.ci-bot"},{"op":"remove","path":"/data/accounts.ops"}]'
# se aplicou os experimentos opcionais, remova também admin.enabled, url e dex.config do argocd-cm
# e restaure o policy.csv do lab 05 (ou apague-o como na limpeza do lab 05)
```
