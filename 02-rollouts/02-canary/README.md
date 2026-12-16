# Lab 02.02 — Canary com Argo Rollouts

> **Domínio:** Argo Rollouts (18%) — *strategy.canary, steps (setWeight, pause), canaryService/stableService, promote, abort, retry*.
> **Tempo:** 30–40 min · **Memória extra:** ~100 MiB (5 pods pequenos).
> **Status:** validado por sintaxe/schema do CRD; **não executado no cluster ainda**.

## Conceito
No canary a versão nova recebe uma **fração** do tráfego/réplicas e vai crescendo por **steps**. Sem um *traffic router* (Istio, NGINX, ALB…), o peso é **aproximado pelo número de réplicas**: com 5 réplicas, `setWeight: 20` = 1 pod canary + 4 stable. Com traffic router o peso é **exato** (independe do número de pods).

| | Blue-Green | Canary |
|---|---|---|
| Versões simultâneas | 2 completas | stable + fração canary |
| Virada | instantânea (selector do Service) | gradual (steps) |
| Custo | ~2× réplicas durante a troca | só a fração extra |
| Risco exposto | 0% até promover (só preview) | % pequeno de usuários reais |

## Passo 1 — Instalar
```bash
kubectl apply -f 00-namespace.yaml           # idempotente (mesmo namespace do lab anterior)
kubectl apply -n rollouts-lab -f services.yaml -f rollout.yaml
kubectl argo rollouts get rollout ca-demo -n rollouts-lab -w
```
Acesso: `kubectl -n rollouts-lab port-forward --address 0.0.0.0 svc/ca-root 8083:80 &` → <http://192.168.56.105:8083> (a página mostra quadradinhos coloridos, um por requisição).

> `ca-root` seleciona **todos** os pods (`app: ca-demo`), então simula o tráfego real dividido pelo número de réplicas. Já `ca-stable` e `ca-canary` são **gerenciados pelo Rollout**: o controller injeta `rollouts-pod-template-hash` no selector, e cada um enxerga só a sua versão. Teste: `port-forward svc/ca-canary 8084:80` mostra sempre a cor nova.

## Passo 2 — Lançar versão nova
```bash
kubectl argo rollouts set image ca-demo -n rollouts-lab rollouts-demo=argoproj/rollouts-demo:yellow
kubectl argo rollouts get rollout ca-demo -n rollouts-lab -w
```
Steps do `rollout.yaml`: `setWeight 20` → `pause {}` (infinito, aguarda promoção) → `setWeight 60` → `pause 30s` → 100% (final).

**Observe:**
- [ ] Após o primeiro step: **1 pod yellow + 4 blue**; `Status: Paused (CanaryPauseStep)`.
- [ ] Na página do `ca-root`, ~20% dos quadradinhos aparecem amarelos (proporção ≈ réplicas: 1 de 5).
- [ ] `kubectl argo rollouts promote ca-demo -n rollouts-lab` → vai para 60% (3 yellow/2 blue), espera 30 s e termina em 100%.

## Passo 3 — Abort, retry, undo
1. Nova versão (`:green`), deixe parar em 20% e rode `kubectl argo rollouts abort ca-demo -n rollouts-lab` → o canary é reduzido a 0 e o stable volta a 100%.
2. `kubectl argo rollouts retry rollout ca-demo -n rollouts-lab` → retoma a tentativa da mesma versão abortada.
3. `kubectl argo rollouts undo ca-demo -n rollouts-lab` → volta para a revisão anterior.
4. `kubectl argo rollouts promote ca-demo -n rollouts-lab --full` → pula todos os steps e vai a 100% direto.

## Perguntas
1. Em que situação o `setWeight: 20` NÃO é exato? (sem traffic management → aproximado por réplicas)
2. O que significa `pause: {}` sem duração? (pausa indefinida até `promote`)
3. Diferença de `abort` e `undo`?
4. Para que servem `canaryService` e `stableService`? (apontam para canary/stable pods — necessários com traffic routers e úteis para testes/analysis)
5. O que `promote --full` faz?

## Limpeza
```bash
pkill -f port-forward; kubectl delete -n rollouts-lab rollout ca-demo; kubectl delete -n rollouts-lab -f services.yaml
```
