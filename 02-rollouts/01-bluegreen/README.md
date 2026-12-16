# Lab 02.01 — Blue-Green com Argo Rollouts

> **Domínio:** Argo Rollouts (18%) — *Rollout vs Deployment, strategy.blueGreen, activeService, previewService, promoção manual, abort, undo*.
> **Tempo:** 30–40 min · **Memória extra:** ~80 MiB (2 versões × 2 réplicas de uma app Go minúscula).
> **Imagens:** `argoproj/rollouts-demo:<cor>` (blue, yellow, red, green, orange, purple…), a app de demonstração oficial do projeto — responde `/color` e mostra uma página colorida na raiz.
> **Status:** validado por sintaxe/schema do CRD `Rollout`; **não executado no seu cluster ainda**.

## Conceito
Blue-green mantém **duas versões completas ao mesmo tempo**: a *active* (recebe o tráfego real) e a *preview* (nova versão, testável sem tráfego de produção). A "virada" é **trocar o selector do Service active** para os pods da nova versão — instantâneo e reversível.

```
Service bg-active  ─selector→  ReplicaSet v1 (blue)     ← usuários
Service bg-preview ─selector→  ReplicaSet v2 (yellow)    ← testes
promote:  bg-active passa a apontar para v2; v1 fica 30 s (scaleDownDelaySeconds) e é reduzido a 0.
```

## Passo 1 — Instalar
```bash
kubectl apply -f 00-namespace.yaml
kubectl apply -n rollouts-lab -f services.yaml -f rollout.yaml
kubectl argo rollouts get rollout bg-demo -n rollouts-lab -w     # Ctrl+C para sair
```
Esperado: Rollout `Healthy`, ReplicaSet `revision:1` com 2 pods (blue), `stable` e `active`.

Acesso pelo navegador do seu PC (VM na rede host-only):
```bash
kubectl -n rollouts-lab port-forward --address 0.0.0.0 svc/bg-active  8081:80 &
kubectl -n rollouts-lab port-forward --address 0.0.0.0 svc/bg-preview 8082:80 &
```
- Active: <http://192.168.56.105:8081> · Preview: <http://192.168.56.105:8082>

> Para parar os port-forwards: `kill %1 %2` (ou `pkill -f port-forward`).

## Passo 2 — Lançar a nova versão (blue → yellow)
```bash
kubectl argo rollouts set image bg-demo -n rollouts-lab rollouts-demo=argoproj/rollouts-demo:yellow
kubectl argo rollouts get rollout bg-demo -n rollouts-lab -w
```
**Observe:**
- [ ] Surgem 2 pods novos (yellow); o Rollout fica `Paused` (`BlueGreenPause`) — porque `autoPromotionEnabled: false`.
- [ ] `8081` (active) continua **azul**; `8082` (preview) mostra **amarelo**.
- [ ] `kubectl -n rollouts-lab get svc bg-active bg-preview -o wide` — selectors com `rollouts-pod-template-hash` diferentes.

## Passo 3 — Promover
```bash
kubectl argo rollouts promote bg-demo -n rollouts-lab
```
- [ ] `8081` passa a mostrar **amarelo** imediatamente.
- [ ] O ReplicaSet azul continua existindo ~30 s (`scaleDownDelaySeconds`) e depois vai a 0 pods (permite *rollback instantâneo* nesse intervalo).

## Passo 4 — Abortar e desfazer
1. Lance outra cor: `... set image ... rollouts-demo=argoproj/rollouts-demo:green`.
2. **Sem promover**, rode `kubectl argo rollouts abort bg-demo -n rollouts-lab` → o preview é descartado, o active **não muda**; o Rollout fica `Degraded` (abortado).
3. Volte ao estado saudável: `kubectl argo rollouts undo bg-demo -n rollouts-lab` (ou `set image` de volta para a versão estável).
4. Dashboard (opcional): `kubectl argo rollouts dashboard -n rollouts-lab --port 3100` na VM e, no seu PC, `ssh -L 3100:localhost:3100 vm-capa-exam` → <http://localhost:3100>.

## Experimentos
- Mude `autoPromotionEnabled: true` + `autoPromotionSeconds: 30` no `rollout.yaml`, aplique e lance outra cor → promove sozinho após 30 s.
- Defina `previewReplicaCount: 1` → o preview usa só 1 pod (economiza memória; é uma pegadinha: o preview não tem a mesma capacidade).

## Perguntas
1. Qual a diferença entre `activeService` e `previewService`?
2. Qual campo impede a promoção automática? E qual a promove depois de N segundos?
3. Por que o ReplicaSet antigo não some imediatamente após a promoção?
4. Qual comando promove? Qual descarta a nova versão?
5. O que um Rollout tem que um Deployment não tem? (strategy blueGreen/canary, análise, promoção, abort, integração com traffic routers)

<details><summary>Respostas</summary>

1. `activeService` = tráfego de produção; `previewService` = acesso à nova versão antes da promoção.
2. `autoPromotionEnabled: false` bloqueia; `autoPromotionSeconds` promove depois do tempo (com `autoPromotionEnabled` true).
3. `scaleDownDelaySeconds` (padrão 30 s): janela para rollback rápido e para conexões em andamento terminarem.
4. `kubectl argo rollouts promote <rollout>` / `kubectl argo rollouts abort <rollout>`.
5. Ver acima.
</details>

## Limpeza
```bash
pkill -f "port-forward" ; kubectl delete namespace rollouts-lab
```
