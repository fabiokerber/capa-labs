# Lab 02.04 — Migrar um Deployment para Argo Rollouts com `workloadRef` (equivale ao *Lab 5.3* do PDF oficial)

> **Domínio:** Argo Rollouts (18%) — *Fundamentos, migração, `workloadRef`, `scaleDown`*.
> **Tempo:** 25 min · **Status:** YAMLs validados contra o CRD; **não executado no seu cluster ainda**.

## Ideia
Você já tem um Deployment em produção. Em vez de reescrevê-lo como Rollout, o Rollout **aponta** para ele (`workloadRef`) e passa a ser o dono das réplicas. O *template* do pod continua no Deployment.

## Passo 1 — Deployment legado
```bash
kubectl apply -f 00-namespace.yaml -f 01-deployment.yaml
kubectl -n rollouts-lab get deploy,po
```
O PDF faz o mesmo com `kubectl create deploy nginx-deployment --image=nginx --replicas=3`.

## Passo 2 — Rollout com `workloadRef`
```bash
kubectl apply -f 02-rollout-workloadref.yaml
kubectl -n rollouts-lab get ro,deploy,po
kubectl argo rollouts get rollout nginx-rollout -n rollouts-lab
```
Resultado esperado: **6 pods** (3 do Deployment + 3 do Rollout). Os dois controladores convivem; o Deployment não foi tocado.

## Passo 3 — Zerar o Deployment (migração manual)
```bash
kubectl -n rollouts-lab scale deployment/nginx-deployment --replicas=0
kubectl -n rollouts-lab get ro,deploy,po        # só os 3 pods do Rollout
```

## Passo 4 — Deixar o controller zerar sozinho
```bash
kubectl -n rollouts-lab scale deployment/nginx-deployment --replicas=3
kubectl apply -f 03-rollout-scaledown-onsuccess.yaml
kubectl -n rollouts-lab get ro,deploy,po -w
```
Mesmo resultado, sem intervenção manual.

| `scaleDown` | Comportamento |
|---|---|
| `never` | o Deployment **não** é reduzido (padrão) |
| `onsuccess` | reduzido **depois** que o Rollout fica saudável |
| `progressively` | reduzido **à medida** que o Rollout sobe |

## Passo 5 — Atualizar depois da migração
O *template* continua no Deployment. Para lançar uma versão nova, mude a imagem **no Deployment** e acompanhe o canary no Rollout:
```bash
kubectl -n rollouts-lab set image deployment/nginx-deployment nginx=nginx:1.26-alpine
kubectl argo rollouts get rollout nginx-rollout -n rollouts-lab -w
```
(Com o Deployment em 0 réplicas, o `set image` só altera o template. O Rollout detecta o novo template e executa os steps.)

## O que memorizar
1. `workloadRef` referencia um Deployment; o Rollout **não** tem `template` próprio.
2. `scaleDown` fica **dentro** de `workloadRef`.
3. `spec.selector` do Rollout ainda é obrigatório e deve casar com os labels dos pods.
4. Sem `scaleDown` (ou com `never`) você tem pods duplicados até zerar o Deployment.
5. É a rota de migração **gradual**: dá para voltar atrás, bastando apagar o Rollout e escalar o Deployment de volta.

## Perguntas
1. Quantos pods existem logo após criar o Rollout (sem `scaleDown`)?
2. Em que campo fica `scaleDown`?
3. Onde se altera a imagem depois da migração com `workloadRef`?

<details><summary>Respostas</summary>

1. Seis: três do Deployment e três do Rollout.
2. `spec.workloadRef.scaleDown`.
3. No Deployment referenciado.
</details>

## Limpeza
```bash
kubectl -n rollouts-lab delete rollout nginx-rollout
kubectl -n rollouts-lab delete deployment nginx-deployment
```
