# Experimento 2 — o banco quebrado

**Hipótese a testar:** se um recurso da wave 0 nunca fica Healthy, a wave 1 nunca começa.

1. Comece do zero (para o `shop-app` não existir de execuções anteriores):
   ```bash
   argocd app delete waves-b --cascade -y
   kubectl get ns waves-demo      # deve dar NotFound (pode levar alguns segundos)
   ```
2. No repositório `capa-labs`, edite `partB-multiwave/02-redis.yaml` e troque a imagem do **Deployment** `redis` por uma tag inexistente:
   ```yaml
   image: redis:7-alpine-nao-existe
   ```
   `git commit` + `git push`.
3. Recrie e sincronize:
   ```bash
   kubectl apply -n argocd -f ../app-partB.yaml
   argocd app sync waves-b --async
   watch -n2 "kubectl -n waves-demo get deploy,pod"
   ```
4. **Observe:**
   - [ ] Pod `redis-...` em `ErrImagePull` / `ImagePullBackOff`.
   - [ ] O Deployment `shop-app` **não existe** (a wave 1 nunca foi iniciada).
   - [ ] `argocd app get waves-b` mostra a operação ainda em andamento (Running) e a saúde `Progressing`/`Degraded`.
   - [ ] O Job `smoke-test` (PostSync) também não rodou.
5. **Corrija** a tag para `redis:7-alpine`, push, e `argocd app sync waves-b` (ou `argocd app terminate-op waves-b` antes, se a operação anterior ainda estiver presa). Agora a wave 1 é aplicada.

**Lição para a prova:** waves dão **ordem + espera por Healthy**. Um recurso que nunca fica Healthy numa wave inicial bloqueia todas as seguintes — e é por isso que o `health` customizado (`resource.customizations`) importa para CRDs.

**Pergunta:** o que acontece com `shop-app` se você **não** usasse waves? (Resposta: ele sobe junto, o `redis-cli ping` falha e o container reinicia em loop até o banco estar pronto.)
