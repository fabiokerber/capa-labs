# Mini lab 01.10 — Lab 3.3 do curso na nossa VM: usuário `developer` só com `sync`

> **Para quê:** refazer, amanhã e com o curso aberto, o *Lab 3.3 — Argo CD Security and RBAC* usando o app `example-app` do mini lab 09 e a **UI**.
> **Tempo:** 30 min · **Domínio:** Argo CD (34%) · **Status:** roteiro escrito a partir do PDF; as regras foram testadas offline com `argocd admin settings rbac`, mas **o lab não foi executado no cluster**.
> O lab `05-rbac-contas-locais` cobre o mesmo conteúdo pela linha de comando; aqui o foco é seguir o curso e ver as telas.

## Antes de começar
- Tenha o app `example-app` criado (mini lab `09-mini-lab-3-2-app-do-curso`, Parte 2). O PDF avisa: se você o apagou no Lab 3.2, recrie como **admin**.
- Estar logado como admin:
```bash
argocd login 192.168.56.105:30443 --username admin --insecure \
  --password "$(kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d)"
```
- **Se você já aplicou o lab 08** (`argocd-rbac-cm-auth.patch.yaml`), o `policy.csv` atual é o dele. Os patches abaixo **substituem** o `policy.csv` inteiro; tudo bem, mas lembre-se disso.

## Passo 1 — Criar a conta `developer` (ConfigMap `argocd-cm`)
Como no PDF, com `kubectl edit`:
```bash
kubectl edit cm argocd-cm -n argocd
```
Em `data:` acrescente `accounts.developer: login`. (Alternativa sem editor: `kubectl -n argocd patch cm argocd-cm --type merge --patch-file ../05-rbac-contas-locais/argocd-cm-developer.patch.yaml`.)
```bash
argocd account list                         # developer com capacidade "login"
```

## Passo 2 — Definir a senha
```bash
argocd account update-password --account developer --new-password 'Developer123'
```
O CLI pede a senha do **admin** (a atual). A do `developer` fica em hash no `argocd-secret`.

## Passo 3 — Regras de RBAC (ConfigMap `argocd-rbac-cm`)
```bash
kubectl edit cm argocd-rbac-cm -n argocd
```
Acrescente a seção `data:` (o ConfigMap pode vir sem ela):
```yaml
data:
  policy.csv: |
    p, role:synconly, applications, sync, */*, allow
    g, developer, role:synconly
  policy.default: role:readonly
```
(Alternativa: `kubectl -n argocd patch cm argocd-rbac-cm --type merge --patch-file ../05-rbac-contas-locais/argocd-rbac-cm.patch.yaml`.)

| Linha | Leitura |
|---|---|
| `p, role:synconly, applications, sync, */*, allow` | o papel `synconly` pode **sync** em `applications`, objeto `projeto/app` = qualquer um |
| `g, developer, role:synconly` | o **usuário** `developer` recebe esse papel (o PDF diz "grupo", mas é um sujeito: usuário ou grupo) |
| `policy.default: role:readonly` | todo usuário autenticado ganha, no mínimo, leitura |

## Passo 4 — Testar
**Antes de logar (offline):**
```bash
printf 'p, role:synconly, applications, sync, */*, allow\ng, developer, role:synconly\n' > /tmp/p.csv
argocd admin settings rbac can developer sync   applications 'default/example-app' --policy-file /tmp/p.csv   # Yes
argocd admin settings rbac can developer delete applications 'default/example-app' --policy-file /tmp/p.csv   # No
```
(O comando precisa de um kubeconfig válido na máquina, mesmo com `--policy-file`.)

**Na UI** (`https://192.168.56.105:30443`): saia do admin, entre como `developer` / `Developer123`.
1. Você **vê** o `example-app` (vem do `policy.default: role:readonly`).
2. **Sync** funciona.
3. **Delete** (e outras ações, como editar) dá **permissão negada**.

**No CLI:**
```bash
argocd logout 192.168.56.105:30443
argocd login 192.168.56.105:30443 --username developer --password 'Developer123' --insecure
argocd account can-i sync   applications 'default/example-app'   # yes
argocd account can-i delete applications 'default/example-app'   # no
argocd app delete example-app                                     # PermissionDenied
```

## Desafio (10 min) — só um app
Troque a regra para que o `developer` possa sincronizar **apenas** `default/example-app`:
```bash
# volte a ser admin antes
kubectl -n argocd patch cm argocd-rbac-cm --type merge --patch-file desafio-so-um-app.patch.yaml
```
Teste offline (já conferido: `Yes` para `example-app`; `No` para outro app e para `delete`):
```bash
argocd admin settings rbac can developer sync applications 'default/example-app' --policy-file policy-test.csv   # Yes
argocd admin settings rbac can developer sync applications 'default/outro-app'   --policy-file policy-test.csv   # No
```
Sem `policy.default: role:readonly`, o `developer` ficaria sem permissão de leitura, porque `sync` não inclui `get`; por isso a linha continua no patch.

## O que memorizar
1. Usuário local: `accounts.<nome>: login` no **`argocd-cm`**; permissões no **`argocd-rbac-cm`**.
2. `p, papel, recurso, ação, projeto/app, allow|deny` concede; `g, usuário-ou-grupo, papel` liga ao papel.
3. `policy.default` vale para **todo** autenticado e não é derrubado por `deny`.
4. A ação `sync` não inclui `get`: a leitura do `developer` vem do `policy.default`.
5. Teste offline: `argocd admin settings rbac validate|can`; logado: `argocd account can-i`.

## Perguntas
1. Em qual ConfigMap fica a conta e em qual ficam as permissões?
2. Por que o `developer` enxerga o app sem regra de `get`?
3. Como limitar o `sync` a um único app?
4. Que comando confere uma permissão sem entrar na UI?

<details><summary>Respostas</summary>

1. Conta: `argocd-cm`. Permissões: `argocd-rbac-cm`.
2. Pelo `policy.default: role:readonly`.
3. Trocar o objeto `*/*` por `projeto/app`, como `default/example-app`.
4. `argocd admin settings rbac can ...` (offline) ou `argocd account can-i ...` (logado).
</details>

## Limpeza
```bash
kubectl -n argocd patch cm argocd-cm --type json -p '[{"op":"remove","path":"/data/accounts.developer"}]'
kubectl -n argocd patch cm argocd-rbac-cm --type json -p '[{"op":"remove","path":"/data/policy.csv"},{"op":"remove","path":"/data/policy.default"}]'
argocd login 192.168.56.105:30443 --username admin --insecure   # volte ao admin
```
