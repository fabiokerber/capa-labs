# Mini lab 01.09 — Lab 3.2 do curso na nossa VM: criar o app, atualizar, rollback e excluir

> **Para quê:** refazer, amanhã e com o curso aberto, o *Lab 3.2 — Managing Applications with Argo CD* (e conferir a instalação do *Lab 3.1*) usando o **repositório de exemplo do curso** e a **UI**, com os ajustes do nosso ambiente.
> **Tempo:** 40 min · **Domínio:** Argo CD (34%) · **Status:** roteiro escrito a partir do PDF; **não executado ainda**. Versões: curso Argo CD v3.1.8, nossa VM 3.6.3 (a UI pode ter pequenas diferenças).
> Os labs `01-gitops-basico` e `06-rollback-e-delecao` já cobrem os mesmos conceitos com o nosso repositório; este usa o app do curso para você acompanhar as telas.

## Diferenças entre o PDF e a nossa VM (leia antes)
| No PDF | Na nossa VM |
|---|---|
| `kubectl port-forward svc/argocd-server 8080:443` e `https://localhost:8080` | O Argo CD já está em **NodePort**: `https://192.168.56.105:30443`. Não precisa de port-forward. |
| `argocd login localhost:8080 ...` | `argocd login 192.168.56.105:30443 --username admin --insecure --password "$(kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' \| base64 -d)"` |
| Namespace do app: `default` (o `kubectl port-forward` do PDF não usa `-n`) | Namespace `example-app`: **o port-forward precisa de `-n example-app`**. |
| `http://localhost:9090` | Rode o port-forward **na VM** com `--address 0.0.0.0` e abra `http://192.168.56.105:9090` no navegador do seu PC (ou use `wget -qO- localhost:9090` na VM). |
| Instalar o CLI com `wget` + `mv` | Já instalado na VM/ferramentas do lab (`argocd version`). |

## Parte 0 — Conferir a instalação (Lab 3.1)
```bash
kubectl get pods -n argocd                 # todos Running
argocd version                           # cliente e servidor
argocd account get-user-info               # logado como admin?
```
Abra a UI: o certificado é autoassinado e a UI é **HTTPS**; `http://` na porta errada dá erro.

## Parte 1 — Fork e ajuste do Service
1. No GitHub, faça **Fork** de `lftraining/LFS256-code` (repositório de exemplo do curso).
2. No seu fork, abra `argocd/example-app/service.yaml` e mude o **`targetPort` para `80`** (o PDF pede isso: o contêiner do exemplo escuta na porta 80). Faça commit.
3. Outros dados do exemplo, segundo o PDF: Deployment com `replicas: 2`, imagem `liquidreply/argocd-example-app:1` e Service `argocd-example-app-service` na porta **3000**.

## Parte 2 — Criar o Application (escolha um caminho)
**a) UI (como no curso):** **+ New App** →
| Campo | Valor |
|---|---|
| Application Name | `example-app` |
| Project Name | `default` |
| Sync Options | marque **Auto-Create Namespace** |
| Repository URL | URL do seu fork |
| Path | `argocd/example-app` |
| Cluster URL | `https://kubernetes.default.svc` |
| Namespace | `example-app` |

**b) CLI:**
```bash
argocd app create example-app --project default \
  --repo https://github.com/SEU_USUARIO/LFS256-code.git --path argocd/example-app \
  --dest-server https://kubernetes.default.svc --dest-namespace example-app \
  --sync-option CreateNamespace=true
```
**c) Declarativo:** ajuste a URL em `app-curso.yaml` e `kubectl apply -f app-curso.yaml`.

✔ **Veja:** o app aparece **OutOfSync** (ainda não foi implantado, e sem `syncPolicy.automated` o sync é manual).

## Parte 3 — Sync e acesso
1. UI: **Sync → Synchronize** (CLI: `argocd app sync example-app`). Esperado: **Synced** e **Healthy**; 2 pods.
2. Em um **segundo terminal**:
```bash
kubectl -n example-app port-forward svc/argocd-example-app-service 9090:3000 --address 0.0.0.0
```
3. Navegador: `http://192.168.56.105:9090` → deve mostrar **Application Version: 1.0.0**.

## Parte 4 — Atualizar pelo Git e ligar o auto-sync
1. No fork, mude a tag para `liquidreply/argocd-example-app:2`, commit e push.
2. UI: **Refresh** → **OutOfSync** → Sync. (CLI: `argocd app get example-app --refresh`, depois `argocd app sync example-app`.)
3. **Refaça o port-forward** (os pods mudaram; o túnel antigo morre) → **Application Version: 2.0.0**.
4. **App Details → Enable Auto-Sync** (CLI: `argocd app set example-app --sync-policy automated`). Mude algo no Git de novo e veja o sync acontecer sozinho (até ~3 min, ou use Refresh).

Se os pods ficarem em `ImagePullBackOff`, confirme que a tag existe no registro (`kubectl -n example-app describe pod`); a imagem é do curso, não nossa.

## Parte 5 — Rollback
1. UI: **History and Rollback** → menu (⋮) da revisão anterior → **Rollback**. Com auto-sync ligado a UI pede para **desativá-lo**; aceite.
2. CLI equivalente:
```bash
argocd app history example-app
argocd app set example-app --sync-policy none
argocd app rollback example-app <ID>
```
3. Refaça o port-forward → **1.0.0** de novo.

✔ **Veja:** o app fica **OutOfSync** depois do rollback. O Git continua com a tag `:2`; o rollback mexeu só no cluster.

## Parte 6 — Excluir (as 3 políticas)
Na UI, **Delete** mostra três opções:
| Opção da UI | O que acontece | CLI |
|---|---|---|
| **Foreground** | apaga os recursos filhos primeiro, depois o Application (padrão do curso) | `argocd app delete example-app --propagation-policy foreground -y` |
| **Background** | apaga o Application e o Kubernetes remove os filhos em seguida | `argocd app delete example-app --propagation-policy background -y` |
| **Do not touch** (non-cascade) | remove só o Application; Deployment e Service **ficam** no cluster | `argocd app delete example-app --cascade=false -y` |

Faça com **Foreground** (como o PDF). Se tiver tempo, recrie o app e repita com *Do not touch*; depois `kubectl -n example-app get all` mostra o que sobrou, e `kubectl delete ns example-app` limpa.

> O Lab 3.3 (RBAC) do curso começa pedindo o `example-app`; **se você apagou agora, recrie-o** (Parte 2) antes do mini lab `10-mini-lab-3-3-rbac-do-curso`.

## O que memorizar
1. Application nasce **OutOfSync** e sem sync automático, a não ser que `syncPolicy.automated` exista.
2. **Auto-Create Namespace** = `CreateNamespace=true` em `syncOptions`.
3. **Refresh** relê o Git; **Sync** aplica no cluster.
4. Rollback **exige auto-sync desligado**, não altera o Git e deixa o app OutOfSync.
5. As 3 formas de apagar: foreground, background e non-cascade (mantém os recursos).

## Perguntas
1. Depois de um rollback pela UI, por que o app aparece OutOfSync?
2. O que muda no cluster ao apagar com *Do not touch*?
3. Qual campo do Application equivale à caixa **Auto-Create Namespace**?

<details><summary>Respostas</summary>

1. O estado desejado (Git) continua na versão nova; o cluster voltou para a antiga.
2. Nada nos recursos: só o objeto Application some, e o Argo CD deixa de gerenciá-los.
3. `spec.syncPolicy.syncOptions: [CreateNamespace=true]`.
</details>

## Limpeza
```bash
argocd app delete example-app --cascade -y 2>/dev/null; kubectl delete ns example-app --ignore-not-found
```
