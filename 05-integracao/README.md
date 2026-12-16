# 05 — Integração: push no Git → Events → Workflows → Argo CD → Rollouts

> **Status:** desenho de referência para o fim do treinamento (não é um lab executável ainda). Quando chegar a hora, vamos construí-lo em partes, porque o cluster não comporta tudo ligado ao mesmo tempo.

```
 git push (webhook)                 build/teste/atualiza manifesto                 sync                   deploy progressivo
 ───────────────►  EventSource ─► EventBus ─► Sensor ─► Workflow (steps/DAG) ─► commit no Git ─► Argo CD ─► Argo Rollouts
                  (Argo Events)                         (Argo Workflows)                          (GitOps)     (blue-green/canary + Analysis)
```

## Fases sugeridas
1. **Fase 1 (feito pelos labs 04.01):** webhook → Workflow que só imprime.
2. **Fase 2:** o Workflow clona o repo (`git clone` em container `alpine/git`), troca a tag da imagem em um `kustomization.yaml`/`rollout.yaml` e faz `git push` (precisa de um Secret com token).
3. **Fase 3:** o Argo CD (com `automated`) detecta o commit e sincroniza um **Rollout**.
4. **Fase 4:** o Rollout executa canary com **AnalysisTemplate** (lab 02.03); se falhar, aborta.
5. **Fase 5:** notificação (trigger `http`/`slack`) ao fim.

## O que dizer numa entrevista depois dessa trilha
- "Montei um fluxo GitOps ponta a ponta: Argo Events recebe o webhook, Argo Workflows atualiza o manifesto, Argo CD sincroniza e Argo Rollouts faz canary com análise automática e rollback."
- Saber explicar **por que cada ferramenta existe** (Events = gatilhos; Workflows = tarefas/pipelines; CD = estado desejado em Git; Rollouts = entrega progressiva).

## Cuidados de memória
Rode no máximo: Argo CD + (Workflows **ou** Events+Workflows) + Rollouts com o app em 3 réplicas. Em caso de OOM, aumente a RAM da VM (você já planejou um segundo notebook).
