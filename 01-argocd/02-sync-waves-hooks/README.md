# Lab 01.02 — Sync Waves e Resource Hooks (Argo CD)

> **Domínio da prova:** Argo CD (34%) — *Sync Waves, Resource Hooks, sync phases, sync options*.
> **Tempo:** 60–90 min (Parte A ~30 min, Parte B ~40 min, experimentos opcionais ~20 min).
> **Memória extra no cluster:** ~100 MiB (nginx + redis + alguns Jobs que somem sozinhos).
> **Status dos arquivos:** sintaxe YAML validada e campos conferidos contra a documentação do Argo CD v3.6.3 e o schema do CRD `Application`. **Ainda não foram executados no seu cluster** — se algo divergir do descrito aqui, anote: é exatamente o tipo de coisa que vale a pena entender.

---

## 0. O conceito em 5 linhas (releia antes de começar)

1. Uma sync não aplica tudo "ao mesmo tempo": ela passa por **fases** (*phases*): `PreSync` → `Sync` → `PostSync` (e `SyncFail` se algo falhar).
2. Dentro de cada fase, os recursos são aplicados por **wave** (onda): a anotação `argocd.argoproj.io/sync-wave: "N"` — inteiro **como string**, padrão `0`, pode ser **negativo**, executa do **menor para o maior**.
3. O Argo CD **só passa para a próxima wave quando todos os recursos da wave atual estão `Healthy`** (e há uma pausa de 2 s entre as waves — variável `ARGOCD_SYNC_WAVE_DELAY`).
4. Dentro da mesma wave a ordem é: **kind** (Namespaces primeiro, etc.) e depois **nome**.
5. Um **hook** é um recurso (normalmente um `Job`) com a anotação `argocd.argoproj.io/hook: PreSync|Sync|PostSync|SyncFail|Skip|PreDelete|PostDelete`. Ele roda numa fase específica e pode ter a sua própria wave dentro da fase.

Ordem completa de decisão: **phase → wave → kind → name**.
Na exclusão (*prune*) a ordem das waves se **inverte** (wave maior é removida primeiro).

---

## Pré-requisitos

- Argo CD instalado e funcionando (`https://192.168.56.105:30443`) e `argocd login` feito.
- Uma conta no GitHub e **fork** de `https://github.com/argoproj/argocd-example-apps` (botão *Fork*).
- Um clone do seu fork na **sua máquina** (ou na VM, como preferir): `git clone https://github.com/<SEU_USUARIO>/argocd-example-apps.git`
- O repositório de labs (`capa-labs`) com este diretório publicado no GitHub — necessário só para a Parte B (rode `scripts/set-repo.sh` antes, veja o README da raiz).

---

# PARTE A — `guestbook` com waves e hooks (no seu fork)

Objetivo: **ver com os próprios olhos** a ordem `PreSync → wave 0 → wave 1 → PostSync`.

## A.1 Apontar o app `guestbook` para o seu fork

O app `guestbook` que você criou antes aponta para o repositório oficial (somente leitura). Troque para o fork:

```bash
argocd app set guestbook --repo https://github.com/<SEU_USUARIO>/argocd-example-apps.git
argocd app get guestbook          # Repo deve mostrar o seu fork
```

## A.2 Estado de referência (antes de mexer)

```bash
argocd app get guestbook
kubectl get deploy,svc -l app=guestbook-ui     # ou: kubectl get deploy,svc
```

Anote: hoje tudo é wave `0` (padrão), então Service e Deployment sobem "juntos".

## A.3 Editar o fork

No clone do fork, entre em `guestbook/`. Esta pasta (`partA-guestbook/`) contém os arquivos prontos — **copie-os por cima** dos originais:

| Arquivo | O que muda | Por quê |
|---|---|---|
| `guestbook-ui-svc.yaml` | `sync-wave: "0"` no **Service** | sobe primeiro |
| `guestbook-ui-deployment.yaml` | `sync-wave: "1"` no **Deployment** | só depois que a wave 0 estiver Healthy |
| `presync-sleep-job.yaml` (novo) | Job `hook: PreSync`, `sleep 20` | roda **antes de tudo**; o Deployment só é atualizado depois que ele terminar |
| `sync-wave0-slow-job.yaml` (novo) | Job `hook: Sync` na **wave 0**, `sleep 15` | prova que a wave 1 espera um recurso da wave 0 ficar Healthy |
| `postsync-smoke-job.yaml` (novo) | Job `hook: PostSync` que faz `curl` no Service | roda **depois** de tudo ficar Healthy |

> Se o seu `guestbook-ui-deployment.yaml` tiver uma imagem diferente da que está no arquivo daqui, **mantenha a sua imagem** e copie apenas o bloco `annotations:`. O que importa é a anotação, não a imagem.

```bash
cd argocd-example-apps/guestbook
# (copie os 5 arquivos desta pasta para cá)
git add . && git commit -m "lab: sync waves e hooks no guestbook" && git push
```

## A.4 Executar e observar

Abra **dois terminais** (ou o terminal do VS Code dividido) e a UI do Argo CD no navegador.

**Terminal 1 — acompanhe a criação em tempo real:**

```bash
watch -n1 "kubectl get job,deploy,svc,pod"
```

**Terminal 2 — dispare a sync manualmente:**

```bash
argocd app sync guestbook          # sem --async: o comando acompanha e imprime a ordem
argocd app get guestbook           # veja Sync Status / Health Status e a lista de recursos
```

**Na UI:** abra o app → botão **SYNC** → depois clique no estado da operação (*Last Sync* / *Sync Status*) para ver a lista de recursos por fase.

### O que você deve observar (marque ✔ quando ver)

- [ ] Primeiro aparece o Job `presync-sleep` (fase **PreSync**) — nada mais é aplicado durante ~20 s.
- [ ] Quando ele termina com sucesso, começa a fase **Sync**: o Service `guestbook-ui` **e** o Job `sync-wave0-slow` (ambos wave 0).
- [ ] O Deployment `guestbook-ui` (wave 1) **só aparece depois** que o Job `sync-wave0-slow` terminou (~15 s) — pausa extra de ~2 s entre waves.
- [ ] Depois que o Deployment fica `Healthy`, roda o Job `postsync-smoke` (**PostSync**) e a sync termina `Succeeded`.
- [ ] Os Jobs de hook somem sozinhos ao terminar (política `HookSucceeded`).

Para ver os horários exatos (prova da ordem):

```bash
kubectl get job,deploy,svc -o custom-columns=KIND:.kind,NAME:.metadata.name,CREATED:.metadata.creationTimestamp --sort-by=.metadata.creationTimestamp
```

> Dica: como os hooks somem ao terminar, rode o comando acima **durante** a sync, ou remova temporariamente a annotation `hook-delete-policy` para inspecionar os Jobs depois (veja Experimento 1).

## A.5 Perguntas para fixar (responda sem olhar a resposta)

1. Se o Service tivesse `sync-wave: "5"` e o Deployment `"1"`, qual sobe primeiro?
2. O que significa o Job PreSync falhar? A sync continua?
3. Por que o Deployment na wave 1 não começa enquanto o Job da wave 0 está rodando?
4. Qual a diferença entre um `Job` normal no repositório e um `Job` com `hook: PreSync`?

<details><summary>Respostas</summary>

1. O Deployment (wave menor sobe primeiro: 1 antes de 5).
2. A sync **falha** (fase `Failed`), os recursos da fase `Sync` **não** são aplicados e os hooks `SyncFail` são executados.
3. Porque o Argo CD espera todos os recursos da wave atual ficarem `Healthy` — um Job só é Healthy quando completa com sucesso.
4. O Job de hook é executado só na fase indicada, é recriado a cada sync (conforme `hook-delete-policy`) e **não** conta como recurso "gerenciado" permanente do app; um Job normal seria aplicado como qualquer recurso (e Jobs têm spec imutável, o que quebra re-syncs).
</details>

---

# PARTE B — App realista com 5 waves (no repositório `capa-labs`)

Cenário: uma pequena "loja" que precisa de **namespace → config → banco (redis) → aplicação → teste de fumaça**. Se a aplicação subisse antes do banco, ela entraria em crash-loop; as waves resolvem isso **de forma declarativa**, sem scripts.

| Ordem | Fase | Wave | Recurso | Arquivo |
|---|---|---|---|---|
| 1 | Sync | **-2** | Namespace `waves-demo` | `00-namespace.yaml` |
| 2 | Sync | **-1** | ConfigMap `shop-config` | `01-configmap.yaml` |
| 3 | Sync | **0** | Deployment + Service `redis` | `02-redis.yaml` |
| 4 | Sync | **1** | Deployment `shop-app` | `03-app.yaml` |
| 5 | PostSync | — | Job `smoke-test` | `04-postsync-smoke.yaml` |

## B.1 Criar o Application

Depois de rodar `scripts/set-repo.sh` e dar `git push` do `capa-labs`:

```bash
kubectl apply -n argocd -f app-partB.yaml
argocd app get waves-b
```

Ele nasce **sem** sync automática (de propósito, para você controlar o momento).

## B.2 Sincronizar e observar

```bash
# terminal 1
watch -n1 "kubectl -n waves-demo get deploy,svc,pod,job 2>/dev/null"
# terminal 2
argocd app sync waves-b
argocd app get waves-b
```

Observe: o namespace é criado primeiro, depois o ConfigMap, depois o `redis` (e só quando está `Ready`) o `shop-app` e, por último, o Job `smoke-test`.

## B.3 Verificar que a ordem foi respeitada

```bash
kubectl get ns waves-demo -o jsonpath='{.metadata.creationTimestamp}{"\n"}'
kubectl -n waves-demo get cm,deploy,svc -o custom-columns=KIND:.kind,NAME:.metadata.name,CREATED:.metadata.creationTimestamp --sort-by=.metadata.creationTimestamp
kubectl -n waves-demo logs deploy/shop-app --tail=5      # deve mostrar PONG
```

## B.4 Remover e observar a ordem **inversa** (prune)

```bash
argocd app delete waves-b --cascade -y
```

Acompanhe com `kubectl -n waves-demo get all -w`: as waves maiores (`shop-app`) saem **antes** das menores (`redis`).

> Nota: o Namespace é um recurso do app (wave -2), então também é removido no delete. Confira com `kubectl get ns`.

---

# EXPERIMENTOS (opcionais, mas é aqui que se aprende de verdade)

Cada experimento usa arquivos da pasta `experiments/`.

## Experimento 1 — `hook-delete-policy`
Remova (ou troque) a annotation `hook-delete-policy: HookSucceeded` do Job `postsync-smoke` na Parte B, faça push e sincronize duas vezes seguidas.
- Sem a annotation, o padrão é **`BeforeHookCreation`**: o Job anterior só é apagado **antes** de criar o novo — por isso o último Job fica visível após a sync.
- Valores possíveis: `HookSucceeded`, `HookFailed`, `BeforeHookCreation`.
- ⚠️ **Não use `ttlSecondsAfterFinished` em Jobs de hook** — o Job pode ser removido antes do Argo CD ver o resultado.

## Experimento 2 — o banco quebrado (a lição mais importante)
Arquivo: `experiments/broken-db.md`. Você estraga a imagem do redis (wave 0) e verifica que o `shop-app` (wave 1) **nunca é criado**, e que a sync fica em andamento (*Running*) esperando o banco ficar Healthy, até você corrigir ou usar `argocd app terminate-op waves-b`. Anote o que realmente acontece no seu cluster (se a operação expirar sozinha, quanto tempo levou).

## Experimento 3 — hook `SyncFail`
Arquivos: `experiments/failing-presync.yaml` + `experiments/syncfail-notify.yaml`. Copie os dois para a pasta `partB-multiwave/`, faça push e sincronize. O PreSync falha (`exit 1`), a sync é marcada como **Failed**, nenhum recurso da fase Sync é aplicado e o hook `SyncFail` executa.

## Experimento 4 — `Skip` e seleção parcial
Faça `argocd app sync waves-b --resource apps:Deployment:shop-app` (sync seletiva). Hooks **não** rodam em sync seletiva. Confirme.

---

# O que decorar para a prova

| Item | Valor |
|---|---|
| Annotation de wave | `argocd.argoproj.io/sync-wave: "N"` (string; padrão `0`; aceita negativos) |
| Annotation de hook | `argocd.argoproj.io/hook: PreSync \| Sync \| PostSync \| SyncFail \| Skip` (+ `PreDelete`/`PostDelete` nas versões novas) |
| Delete policy | `argocd.argoproj.io/hook-delete-policy: HookSucceeded \| HookFailed \| BeforeHookCreation` |
| Ordem de aplicação | phase → wave → kind → name |
| Entre waves | espera `Healthy` + 2 s (`ARGOCD_SYNC_WAVE_DELAY`) |
| Prune | waves em ordem **inversa** |
| Hook Job vs `ttlSecondsAfterFinished` | **não combinar** |
| Hooks + seleção parcial | hooks **não** executam |
| Um recurso nunca saudável numa wave inicial | o app nunca chega a `Healthy` e as waves seguintes nunca começam |

## Limpeza

```bash
argocd app delete waves-b --cascade -y     # se ainda existir
# Parte A: pode voltar o guestbook ao estado normal reverter o commit no fork
```
