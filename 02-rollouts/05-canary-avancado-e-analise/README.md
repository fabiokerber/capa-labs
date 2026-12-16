# Lab 02.05 — Canary avançado, blue-green com análise e métricas com condições

> **Domínio:** Argo Rollouts (18%) — *maxSurge/maxUnavailable, progressDeadline, canaryMetadata/stableMetadata, análise com `successCondition`/`failureCondition`/`inconclusiveLimit`/`dryRun`, `podTemplateHashValue`, pré e pós promoção, `scaleDownDelay*`, `abortScaleDownDelaySeconds`, HPA, Experiment, steps de traffic routing*.
> **Cobre as questões** dos simulados sobre esses campos e sobre `setCanaryScale`, `setHeaderRoute`, `setMirrorRoute` e `trafficRouting`.
> **Tempo:** 60 min · **Memória extra:** ~300 MiB. **Status:** manifestos validados por schema do CRD (inclusive Experiment); **não executado no cluster ainda**. O comportamento que descrevo vem da documentação do Argo Rollouts; confirme o que observar.
> **Pré-requisito:** plugin `kubectl argo rollouts` (lab 02-rollouts/01).

## Passo 1 — Base: métrica falsa + AnalysisTemplate
```bash
kubectl apply -f 00-namespace.yaml
kubectl apply -n rollouts-lab -f 01-metrics-fake.yaml -f 02-analysis-template.yaml
```
`metrics-fake` é um nginx que serve `{"ok": 0.99}`. O `score-check` consulta esse JSON com o provedor **web** e aplica as condições:

| Campo | Valor | Leitura |
|---|---|---|
| `successCondition` | `result >= 0.95` | a medição é **Successful** |
| `failureCondition` | `result < 0.5` | a medição é **Failed** |
| nenhuma das duas | `0.5 <= result < 0.95` | **Inconclusive** |
| `failureLimit` / `inconclusiveLimit` | `0` | quantas medições Failed/Inconclusive são toleradas |
| `interval` / `count` | `10s` / `3` | 3 medições, uma a cada 10 s |
| `dryRun` (métrica `sempre-falha`) | | roda e aparece no resultado, mas **não afeta** o AnalysisRun |
| `args.canary-hash` | padrão `none` | o Rollout do canary injeta o hash real |

## Passo 2 — Canary com análise em background
```bash
kubectl apply -n rollouts-lab -f 03-services-canary.yaml -f 04-rollout-canary.yaml
kubectl argo rollouts get rollout av-canary -n rollouts-lab -w
```
Leia o `04-rollout-canary.yaml`:
| Campo | O que faz |
|---|---|
| `maxSurge: 1` / `maxUnavailable: 0` | quantos pods **a mais** e quantos **a menos** podem existir durante a atualização (número ou %) |
| `canaryMetadata` / `stableMetadata` | rótulos/anotações só nos pods canary / só nos stable (veja `kubectl get pods -n rollouts-lab --show-labels`) |
| `analysis` + `startingStep: 1` | análise em **background**, começa no step 1 e vale até o fim |
| `valueFrom.podTemplateHashValue: Latest` | arg com o hash do ReplicaSet **novo**; `Stable` pega o do estável |
| `progressDeadlineSeconds: 120` + `progressDeadlineAbort: true` | prazo sem progresso (padrão 600) e **aborta** quando estoura |

### 2a. Versão boa
```bash
kubectl argo rollouts set image av-canary rollouts-demo=argoproj/rollouts-demo:yellow -n rollouts-lab
kubectl get analysisrun -n rollouts-lab
kubectl describe analysisrun -n rollouts-lab | grep -iE -A3 "sempre-falha|score"
```
✔ **Veja:** o AnalysisRun termina **Successful** apesar de `sempre-falha` falhar (dry-run), e o Rollout chega a 100%.

### 2b. Versão ruim (Failed → abort)
```bash
kubectl -n rollouts-lab patch cm metric-json --type merge -p '{"data":{"metric.json":"{\"ok\": 0.4}"}}'
kubectl rollout restart deploy/metrics-fake -n rollouts-lab            # recarrega o JSON (a subPath não atualiza sozinha)
kubectl argo rollouts set image av-canary rollouts-demo=argoproj/rollouts-demo:green -n rollouts-lab
```
✔ **Veja:** a medição fica **Failed**, o AnalysisRun falha e o Rollout é **abortado** (volta para o estável).

### 2c. Versão duvidosa (Inconclusive → pausa)
Com `{"ok": 0.7}` (entre 0.5 e 0.95), reinicie o `metrics-fake` e lance uma imagem nova (`:purple`).
✔ **Veja:** o resultado é **Inconclusive** e o Rollout **pausa**, esperando você decidir (`promote` ou `abort`). Resumo:
| Resultado do AnalysisRun | Efeito no Rollout |
|---|---|
| Successful | continua |
| Failed (ou Error) | aborta e volta ao estável |
| Inconclusive | **pausa** |

Volte o JSON para `0.99` (e reinicie o `metrics-fake`) ao terminar.

## Passo 3 — Reiniciar sem mudar a spec
```bash
kubectl argo rollouts restart av-canary -n rollouts-lab     # preenche spec.restartAt; os pods são recriados gradualmente
```

## Passo 4 — Prazo sem progresso (`progressDeadlineSeconds`)
```bash
kubectl argo rollouts set image av-canary rollouts-demo=argoproj/rollouts-demo:nao-existe -n rollouts-lab
kubectl argo rollouts get rollout av-canary -n rollouts-lab -w
```
✔ **Veja:** os pods ficam em `ImagePullBackOff`; depois de ~120 s o Rollout informa **ProgressDeadlineExceeded** e, com `progressDeadlineAbort: true`, é **abortado**. Sem esse campo ele só reporta o estouro do prazo e continua parado. Corrija com `kubectl argo rollouts undo` ou lance uma imagem boa.

## Passo 5 — HPA apontando para o Rollout
```bash
kubectl apply -n rollouts-lab -f 05-hpa.yaml
kubectl get hpa -n rollouts-lab
```
O `scaleTargetRef` tem `kind: Rollout` (apiVersion `argoproj.io/v1alpha1`), **não** Deployment.

## Passo 6 — Blue-green com análise antes e depois da troca
```bash
kubectl apply -n rollouts-lab -f 06-services-bluegreen.yaml -f 07-rollout-bluegreen-analise.yaml
kubectl argo rollouts set image av-bg rollouts-demo=argoproj/rollouts-demo:yellow -n rollouts-lab
kubectl argo rollouts get rollout av-bg -n rollouts-lab -w
```
| Campo | Efeito (segundo a documentação) |
|---|---|
| `previewReplicaCount: 1` | o preview sobe com 1 réplica até a promoção |
| `prePromotionAnalysis` | roda **antes** da troca do `activeService`; se falhar, a troca não acontece |
| `postPromotionAnalysis` | roda **depois** da troca; se falhar, o Rollout volta para a versão anterior |
| `scaleDownDelaySeconds: 30` | o ReplicaSet antigo continua vivo 30 s após a troca (rollback rápido) |
| `scaleDownDelayRevisionLimit: 1` | quantos ReplicaSets antigos ficam escalados durante esse atraso |
| `abortScaleDownDelaySeconds: 20` | após um **abort**, o ReplicaSet novo desce em 20 s; **0** = nunca desce; sem o campo, desce em 30 s |

Teste o abort: com o JSON em `0.4`, lance uma imagem nova e veja a pré-análise falhar: o Service ativo **não** muda e o ReplicaSet novo desce depois de 20 s.

## Passo 7 — Experiment
```bash
kubectl apply -n rollouts-lab -f 08-experiment.yaml
kubectl get experiment,analysisrun,rs -n rollouts-lab
```
O **Experiment** cria ReplicaSets efêmeros (`baseline` e `canary`) por `duration: 1m`, roda a análise e depois descarta tudo. Serve para comparar versões sem mexer no Rollout (também pode ser um step `experiment` dentro do canary).

## Passo 8 — Leitura: steps que exigem `trafficRouting`
O arquivo `09-canary-istio.exemplo.yaml` **não se aplica** na VM (precisa de Istio). Ele mostra:
| Step | Efeito | Exige |
|---|---|---|
| `setCanaryScale` (`replicas`, `weight` ou `matchTrafficWeight`) | escala o canary **sem** mudar o peso do tráfego | trafficRouting |
| `setHeaderRoute` | quem manda o header combinado (ex.: `version: 2`) vai 100% para o canary; sem `match`, **remove** a rota | trafficRouting (Istio e provedores Gateway API via plugin) |
| `setMirrorRoute` | espelha uma porcentagem das requisições para o canary, sem alterar a resposta ao usuário; sem `match`, remove | trafficRouting (Istio) |
| `managedRoutes` | lista os nomes das rotas criadas pelos steps acima | obrigatório para header/mirror |

Sem traffic router o canary é "básico": o peso é aproximado pelo número de réplicas.

## Notificações em Rollouts
O mesmo motor de notificações do Argo CD (lab 01-argocd/07) funciona com Rollouts: o controller de notificações do Rollouts usa anotações `notifications.argoproj.io/subscribe.<gatilho>.<serviço>` no recurso Rollout.

## O que memorizar
1. `maxSurge`/`maxUnavailable` limitam pods a mais/a menos durante o canary; aceitam número ou %.
2. Condições de métrica: `successCondition`, `failureCondition`; fora das duas = **Inconclusive** (limite em `inconclusiveLimit`).
3. Failed aborta, Inconclusive **pausa**, Successful continua. `dryRun` não afeta o resultado.
4. `valueFrom.podTemplateHashValue: Latest|Stable` injeta o hash do ReplicaSet no arg.
5. Blue-green: `prePromotionAnalysis` (antes da troca) e `postPromotionAnalysis` (depois); `scaleDownDelaySeconds`, `scaleDownDelayRevisionLimit`, `abortScaleDownDelaySeconds`.
6. `progressDeadlineSeconds` padrão 600; `progressDeadlineAbort` aborta quando estoura.
7. HPA referencia o **Rollout**. `restart` usa `spec.restartAt`.
8. `setHeaderRoute`, `setMirrorRoute` e `setCanaryScale` exigem `trafficRouting`.

## Perguntas
1. Que resultado do AnalysisRun faz o Rollout pausar?
2. O que muda ao usar `progressDeadlineAbort: true`?
3. Como uma métrica pode aparecer no resultado sem afetá-lo?
4. Qual step envia ao canary só as requisições com um header específico?

<details><summary>Respostas</summary>

1. Inconclusive.
2. Quando o prazo sem progresso estoura, o Rollout é abortado automaticamente.
3. Com `dryRun` na lista do AnalysisTemplate (ou do Rollout).
4. `setHeaderRoute`.
</details>

## Limpeza
```bash
kubectl delete -n rollouts-lab -f 08-experiment.yaml -f 07-rollout-bluegreen-analise.yaml -f 06-services-bluegreen.yaml -f 05-hpa.yaml -f 04-rollout-canary.yaml -f 03-services-canary.yaml -f 02-analysis-template.yaml -f 01-metrics-fake.yaml --ignore-not-found
```
