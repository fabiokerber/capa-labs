# Lab 01.07 — Argo CD Notifications e plugins do ecossistema (lição *Extensions & Integrations*)

> **Domínio:** Argo CD (34%) — *extensões e integrações*; o conteúdo é mais de entrevista e de operação do que de prova, mas o fluxo **trigger → template → service → subscription** cai como conceito.
> **Tempo:** 45 min · **Memória extra:** ~30 MiB (um pod de teste).
> **Status:** YAMLs validados por sintaxe; os campos foram conferidos na documentação do Argo CD. **Não executado no seu cluster ainda.**
> **Fontes:** documentação atual do Argo CD (pasta `notifications` do repositório) e os repositórios do Autopilot e do Interlace. A página antiga em `argocd-notifications.readthedocs.io` não abriu para mim; o Notifications hoje faz parte do próprio Argo CD (o `install.yaml` já traz o `argocd-notifications-controller`).

## A ideia em uma frase
O controller observa as **Applications**. Quando a condição de um **trigger** fica verdadeira, ele monta uma mensagem com um **template** e a envia por um **service** (Slack, e-mail, webhook...) para quem **assinou** o trigger (**subscription**).

```
Application muda de estado
        │
   TRIGGER  (QUANDO?)  ── condição: app.status.operationState.phase in ['Succeeded']
        │
   TEMPLATE (O QUÊ?)   ── texto/corpo, usa {{.app...}} {{.context...}}
        │
   SERVICE  (PARA ONDE?) ── slack | email | webhook | github ...
        │
   SUBSCRIPTION (QUEM?) ── anotação na Application/AppProject, ou "subscriptions" no ConfigMap
```

| Peça | Onde mora | Exemplo |
|---|---|---|
| **service** | `argocd-notifications-cm`, chave `service.<tipo>[.<nome>]` | `service.webhook.lab-receiver` |
| **template** | `argocd-notifications-cm`, chave `template.<nome>` | `template.lab-sync-succeeded` |
| **trigger** | `argocd-notifications-cm`, chave `trigger.<nome>` | `trigger.lab-on-sync-failed` |
| **context** | `argocd-notifications-cm`, chave `context` | `environmentName: staging` |
| **credenciais** | Secret `argocd-notifications-secret`, citado como `$chave` | `token: $slack-token` |
| **subscription** | anotação em Application/AppProject, ou `subscriptions` no ConfigMap | `notifications.argoproj.io/subscribe.<trigger>.<service>: <destinatários>` |

## Preparação — o que este lab usa
Como não vamos criar conta em Slack ou e-mail, o destino é um **webhook** apontando para um pequeno servidor dentro do cluster que só imprime o que recebe (`00-receiver.yaml`). Assim você vê a notificação chegar.

```bash
kubectl -n argocd get deploy argocd-notifications-controller     # já vem no install.yaml
kubectl apply -f 00-receiver.yaml
kubectl -n notif-lab rollout status deploy/receiver
kubectl -n notif-lab logs deploy/receiver -f                     # deixe aberto em outro terminal
```

## Passo 1 — Configurar service, templates, triggers e context
```bash
kubectl -n argocd patch cm argocd-notifications-cm --type merge --patch-file 01-notifications-cm.patch.yaml
argocd admin notifications trigger get          # lista os triggers
argocd admin notifications template get         # lista os templates
```
Leia o `01-notifications-cm.patch.yaml` na ordem: `context`, `service`, `template`, `trigger`. O template `lab-context-demo` usa a mensagem do slide do curso (*"Something happened in staging in the east data center!"*), montada a partir do `context`.

> O comando `argocd admin notifications` usa o seu kubeconfig e o namespace `argocd`; se precisar, acrescente `-n argocd`.

## Passo 2 — Renderizar um template sem enviar nada
Crie a Application (passo 3) e depois rode:
```bash
argocd admin notifications template notify lab-context-demo notif-lab -n argocd
```
Sem `--recipient`, o comando só **mostra** a notificação gerada no terminal. É o jeito de depurar um template.

## Passo 3 — Assinar e disparar (sucesso)
```bash
kubectl apply -f 02-app-notificada.yaml          # (REPO_URL_PLACEHOLDER já ajustada)
argocd app sync notif-lab
```
No log do `receiver` deve aparecer uma linha `RECEBIDO POST /sync-succeeded -> {"event":"sync-succeeded","app":"notif-lab",...}`.

A assinatura é só **anotação** na Application:
```yaml
annotations:
  notifications.argoproj.io/subscribe.lab-on-sync-succeeded.lab-receiver: ""
```
Formato: `subscribe.<trigger>.<service>: <destinatários separados por ;>`. No webhook não há destinatário, por isso `""`.

## Passo 4 — `oncePer`: não repetir a notificação
```bash
argocd app sync notif-lab        # sem mudança nenhuma
```
Não chega uma segunda mensagem para a mesma revisão: o trigger tem `oncePer: app.status.operationState?.syncResult?.revision`. Faça um commit qualquer em `manifests-ok/configmap.yaml` (`versao: "2"`), sincronize de novo e a notificação volta, porque a revisão mudou.

## Passo 5 — Falha de sync (trigger de erro)
```bash
argocd app set notif-lab --path 01-argocd/07-notifications/manifests-quebrado
argocd app sync notif-lab
```
O manifesto tem `replicas: -1`, que a API do Kubernetes rejeita. O sync termina em **Failed/Error** e o log do `receiver` mostra `POST /sync-failed`. Volte ao normal com `argocd app set notif-lab --path 01-argocd/07-notifications/manifests-ok`.

## Passo 6 — Outros jeitos de assinar
1. **No AppProject** (vale para todas as Applications do projeto): a mesma anotação, em `metadata.annotations` do AppProject.
2. **Globalmente**, no ConfigMap (vale para todas as Applications, com `selector` opcional por label):
```yaml
subscriptions: |
  - recipients:
    - lab-receiver                    # para webhook, o nome do webhook
    triggers:
    - lab-on-sync-failed
```
3. **Pelo catálogo**: triggers e templates prontos (`on-sync-succeeded`, `on-sync-failed`, `on-health-degraded`, `on-deployed`...).
```bash
kubectl apply -n argocd --server-side --force-conflicts -f https://raw.githubusercontent.com/argoproj/argo-cd/stable/notifications_catalog/install.yaml
argocd admin notifications trigger get
```
Os templates do catálogo usam `{{.context.argocdUrl}}`, por isso o `context` do passo 1 já define `argocdUrl`.

## Passo 7 (opcional) — Slack e e-mail de verdade
Só quando você tiver as contas. Nada disto foi aplicado aqui.
```yaml
# Secret com a credencial (nunca no ConfigMap)
apiVersion: v1
kind: Secret
metadata:
  name: argocd-notifications-secret
  namespace: argocd
stringData:
  slack-token: <OAuth token do bot>
---
# ConfigMap: o service referencia a credencial com $slack-token
data:
  service.slack: |
    token: $slack-token
```
Para o bot do Slack: escopo `chat:write` e **convidar o bot para o canal**, senão a mensagem não chega. Assinatura: `notifications.argoproj.io/subscribe.on-sync-failed.slack: meu-canal`.

## Os outros plugins do slide
O slide cita três projetos. Todos são **complementares**, vivem em `argoproj-labs` ou fora do núcleo e **não** são o foco da prova. Saiba a frase de uma linha de cada:

| Projeto | O que faz (segundo o repositório) |
|---|---|
| **Argo CD Image Updater** | observa registries e atualiza a imagem dos manifestos/Applications automaticamente |
| **Argo CD Autopilot** | CLI *opinativa* que instala o Argo CD **via GitOps** (`repo bootstrap` cria uma Application que gerencia o próprio Argo CD) e organiza o repositório GitOps em projetos e aplicações |
| **Argo CD Interlace** | controller de **segurança da cadeia de suprimentos**: registra a procedência do manifesto (in-toto), pode assinar e envia ao log do Sigstore; guarda o resultado num CRD `ApplicationProvenance` |

Atenção: o texto do slide descreve o Autopilot como automação de releases do Helm e o Interlace como melhoria de UI. Pelos repositórios, nenhum dos dois é isso. Em dúvida numa entrevista, fique com a definição acima.

## O que memorizar
1. Quatro peças: **trigger** (quando), **template** (o quê), **service** (para onde), **subscription** (quem).
2. Tudo fica em `argocd-notifications-cm`; **segredos** ficam em `argocd-notifications-secret` e entram como `$chave`.
3. Assinatura: `notifications.argoproj.io/subscribe.<trigger>.<service>: <destinatário>`.
4. Anotação no **AppProject** assina todas as apps do projeto; `subscriptions` no ConfigMap assina globalmente.
5. `oncePer` evita notificação repetida; `?.` acessa campo opcional (`operationState` só existe depois do primeiro sync).
6. `context` é um mapa de variáveis reutilizáveis nos templates (`{{.context.chave}}`).
7. O catálogo traz triggers e templates prontos; instale com `kubectl apply --server-side --force-conflicts`.
8. Depuração: `argocd admin notifications template notify <template> <app>` e `trigger run <trigger> <app>`; logs do `argocd-notifications-controller`.

## Perguntas
1. O que o service `webhook` precisa configurar no mínimo?
2. Qual anotação faz a Application `meu-app` mandar as falhas de sync para o canal `ops` do Slack?
3. Como assinar **todas** as Applications de um projeto?
4. Por que o trigger não dispara duas vezes para a mesma revisão?

<details><summary>Respostas</summary>

1. A `url`; headers e autenticação são opcionais.
2. `notifications.argoproj.io/subscribe.on-sync-failed.slack: ops`.
3. Pondo a anotação no AppProject, ou usando `subscriptions` no ConfigMap.
4. Por causa do `oncePer` com a revisão do sync.
</details>

## Limpeza
```bash
argocd app delete notif-lab --cascade -y
kubectl delete -f 00-receiver.yaml
kubectl -n argocd patch cm argocd-notifications-cm --type json -p '[
 {"op":"remove","path":"/data/context"},
 {"op":"remove","path":"/data/service.webhook.lab-receiver"},
 {"op":"remove","path":"/data/template.lab-context-demo"},
 {"op":"remove","path":"/data/template.lab-sync-succeeded"},
 {"op":"remove","path":"/data/template.lab-sync-failed"},
 {"op":"remove","path":"/data/trigger.lab-on-sync-succeeded"},
 {"op":"remove","path":"/data/trigger.lab-on-sync-failed"}]'
```
