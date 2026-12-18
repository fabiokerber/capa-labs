# Lab 02.03 — Analysis automática e rollback (AnalysisTemplate × AnalysisRun)

> **Domínio:** Argo Rollouts (18%) — *AnalysisTemplate, AnalysisRun, métrica com provider `job`, background analysis, abort automático*.
> **Tempo:** 40 min · **Memória extra:** ~120 MiB (3 pods + Jobs curl efêmeros).
> **Status:** validado por sintaxe/schema; **não executado no cluster ainda**. A taxa exata de erros da imagem `bad-*` não está documentada aqui — o teste faz 20 requisições e falha em **qualquer** resposta diferente de 200.

## Antes de começar
```bash
cd ~/vscode/lab-manifests/capa-labs-repo
sh scripts/verificar.sh rollouts        # deve terminar com: PRONTO para seguir com o lab
cd 02-rollouts/03-analysis-rollback
```
Se o resultado for `NAO PRONTO`, o script diz o que falta (inclusive qual `03-argo.sh` rodar). Os comandos deste lab assumem que você está na pasta do lab.

## Conceito
- **AnalysisTemplate** = *receita* reutilizável (quais métricas, provider, intervalo, limites de falha).
- **AnalysisRun** = *execução* concreta criada pelo Rollout a partir do template (um por rollout/step).
- Provider **`job`**: a métrica é aprovada se o Job termina com **exit 0** e reprovada se for ≠ 0. Aqui o Job faz `curl` no Service do **canary** e falha se houver qualquer erro.
- **Background analysis** (`strategy.canary.analysis`): roda **durante** os steps. Se falhar → o Rollout **aborta sozinho** e volta ao stable.

## Passo 1 — Instalar
```bash
kubectl apply -f 00-namespace.yaml
kubectl apply -n rollouts-lab -f analysis-template.yaml -f services.yaml -f rollout.yaml
kubectl argo rollouts get rollout an-demo -n rollouts-lab -w
```

## Passo 2 — Versão BOA (blue → green): deve promover sozinha
```bash
kubectl argo rollouts set image an-demo -n rollouts-lab rollouts-demo=argoproj/rollouts-demo:green
kubectl -n rollouts-lab get analysisrun -w
```
**Observe:**
- [ ] aparece um `AnalysisRun` `Running` → `Successful`;
- [ ] o Rollout percorre os steps e termina `Healthy`.

## Passo 3 — Versão RUIM (`bad-red`): deve abortar sozinha
```bash
kubectl argo rollouts set image an-demo -n rollouts-lab rollouts-demo=argoproj/rollouts-demo:bad-red
kubectl argo rollouts get rollout an-demo -n rollouts-lab -w
kubectl -n rollouts-lab get analysisrun
```
**Observe:**
- [ ] O AnalysisRun termina `Failed`.
- [ ] O Rollout vira `Degraded` (a mensagem do status cita o abort e a métrica `http-200` que falhou) e o canary é reduzido a 0 — o **stable (green) continua com 100%**.
- [ ] Detalhes: `kubectl -n rollouts-lab describe analysisrun <nome>` e `kubectl -n rollouts-lab logs job/<job-da-analise>`.

Para recuperar o estado: `kubectl argo rollouts set image ... rollouts-demo=argoproj/rollouts-demo:green` (mesma imagem do stable) ou `kubectl argo rollouts undo an-demo -n rollouts-lab`.

## Experimentos
1. Mude `failureLimit` de 0 para 3 e `count` para 5; veja que a métrica tolera algumas falhas.
2. Tente `analysis` **como step** (inline) em vez de background: no `rollout.yaml`, troque por `- analysis: {templates: [{templateName: http-check}]}` dentro de `steps` e observe a diferença (o step só avança quando a análise termina).
3. Troque o provider por `web` (consulta uma URL e avalia o JSON) — veja `docs/analysis/web.md` do projeto.

## Perguntas
1. Qual a diferença entre `AnalysisTemplate`, `ClusterAnalysisTemplate` e `AnalysisRun`?
2. Qual o resultado de um AnalysisRun `Inconclusive`? (o Rollout **pausa**)
3. Quais providers existem? (Prometheus, Datadog, New Relic, Wavefront, Kayenta, CloudWatch, Graphite, InfluxDB, SkyWalking, Job, Web, plugins)
4. Em qual momento o rollback "automático" acontece? (quando a análise **falha**, o Rollout é abortado: volta o stable)
5. Qual a diferença entre *background* analysis e *inline* (step) analysis?

## Limpeza
```bash
kubectl delete -n rollouts-lab rollout an-demo
kubectl delete -n rollouts-lab -f services.yaml -f analysis-template.yaml
```
