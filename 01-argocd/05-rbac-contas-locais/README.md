# Lab 01.05 — RBAC e contas locais (equivale ao *Lab 3.3* do PDF oficial)

> **Domínio:** Argo CD (34%) — *usuários locais, `argocd-cm`, `argocd-rbac-cm`, `policy.csv`, `policy.default`, papéis embutidos*.
> **Tempo:** 30 min · **Memória extra:** nenhuma.
> **Status:** YAMLs validados por sintaxe; **não executado no seu cluster ainda**.

## O que você vai provar
Criar o usuário `developer`, dar a ele **só** o direito de `sync` e confirmar que `delete` é negado.

## Passo 0 — Entrar como admin
```bash
argocd login 192.168.56.105:30443 --username admin --insecure \
  --password "$(kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d)"
```

## Passo 1 — Criar a conta local (ConfigMap `argocd-cm`)
```bash
kubectl -n argocd patch cm argocd-cm --type merge --patch-file argocd-cm-developer.patch.yaml
argocd account list                       # developer aparece com a capacidade "login"
```
> O PDF usa `kubectl edit cm argocd-cm`; o `patch --patch-file` faz o mesmo e deixa o passo registrado em arquivo.

## Passo 2 — Definir a senha
```bash
argocd account update-password --account developer --new-password 'Developer123'
```
O CLI pede a senha do **admin** (a atual). A senha fica em hash no Secret `argocd-secret`, não no ConfigMap.

## Passo 3 — Regras de RBAC (ConfigMap `argocd-rbac-cm`)
```bash
kubectl -n argocd patch cm argocd-rbac-cm --type merge --patch-file argocd-rbac-cm.patch.yaml
```
Leia cada linha:

| Linha | Significado |
|---|---|
| `p, role:synconly, applications, sync, */*, allow` | **política**: papel `synconly` pode a ação `sync` em `applications`, objeto `projeto/app` = `*/*` |
| `g, developer, role:synconly` | **grupo**: o sujeito `developer` recebe o papel `synconly` |
| `policy.default: role:readonly` | papel padrão de **todo** usuário autenticado |

Formato geral: `p, <sujeito/papel>, <recurso>, <ação>, <objeto>, <allow|deny>` e `g, <usuário/grupo>, <papel>`.

## Passo 4 — Testar **antes** de logar (offline)
```bash
argocd admin settings rbac validate --policy-file policy-test.csv
argocd admin settings rbac can developer sync   applications 'default/rbac-alvo' --policy-file policy-test.csv   # Yes
argocd admin settings rbac can developer delete applications 'default/rbac-alvo' --policy-file policy-test.csv   # No
```
Testado: `validate` responde `Policy is valid.`, `sync` responde `Yes` e `delete` responde `No` (com código de saída 1). Com `--default-role role:readonly`, `get` também responde `Yes`. O comando precisa de um kubeconfig válido na máquina, mesmo usando `--policy-file`.

## Passo 5 — Testar logado como `developer`
```bash
kubectl apply -f app-alvo.yaml                       # como admin (já com REPO_URL ajustada)
argocd logout 192.168.56.105:30443
argocd login 192.168.56.105:30443 --username developer --password 'Developer123' --insecure
argocd account can-i sync   applications 'default/rbac-alvo'    # yes
argocd account can-i delete applications 'default/rbac-alvo'    # no
argocd app sync rbac-alvo                                        # funciona
argocd app delete rbac-alvo                                      # PermissionDenied
```
Na UI (https://192.168.56.105:30443) o botão **Sync** funciona e **Delete** falha com permissão negada.

## O que memorizar (cai em prova)
1. O Argo CD **não tem gestão de usuários própria**: só o `admin` embutido, contas locais (`accounts.<nome>` em `argocd-cm`) ou SSO.
2. Capacidades de conta local: `login` (UI/CLI) e `apiKey` (gerar tokens). Para automação use uma conta só com `apiKey`.
3. Papéis embutidos: `role:readonly` e `role:admin`.
4. **`policy.default` vale para todo usuário autenticado e não pode ser bloqueado por `deny`.** Por isso o ideal é um papel mínimo, não `role:readonly` aberto.
5. `p` concede permissão; `g` liga usuário/grupo a papel. Sem `g`, a `p` para um grupo não é considerada.
6. Ação `sync` em `applications` **não** inclui `get`; quem sincroniza precisa também enxergar o app (aqui vem do `policy.default: role:readonly`).
7. Há outro lugar para RBAC: `roles` dentro do **AppProject**, com escopo só naquele projeto.

## Perguntas
1. Qual ConfigMap cria a conta e qual define as permissões?
2. Por que o `developer` consegue **ver** os apps mesmo sem uma regra `get`?
3. Como gerar um token de API para um robô de CI?
4. O que significa `*/*` no objeto da política?

<details><summary>Respostas</summary>

1. `argocd-cm` cria (`accounts.developer`); `argocd-rbac-cm` define permissões (`policy.csv`, `policy.default`).
2. Porque `policy.default: role:readonly` dá leitura a todos os autenticados.
3. Conta com `apiKey` em `argocd-cm`, depois `argocd account generate-token --account <nome>`.
4. `<projeto>/<aplicação>`: qualquer projeto, qualquer aplicação.
</details>

## Limpeza
```bash
argocd login 192.168.56.105:30443 --username admin --insecure --password "$(kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d)"
argocd app delete rbac-alvo -y
kubectl -n argocd patch cm argocd-cm --type json -p '[{"op":"remove","path":"/data/accounts.developer"}]'
kubectl -n argocd patch cm argocd-rbac-cm --type json -p '[{"op":"remove","path":"/data/policy.csv"},{"op":"remove","path":"/data/policy.default"}]'
```
