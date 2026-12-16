# capa-labs — laboratórios para a certificação CAPA (Argo) e para a Alura

Repositório de estudo do Fabio. Cada pasta é um lab com **README (passo a passo + o que observar + perguntas)** e os **manifestos prontos**.

> **Status geral:** todos os YAMLs foram validados por sintaxe e, quando possível, contra o schema dos CRDs (Application, Rollout, AnalysisTemplate) e `argo lint` (Workflows). **Nenhum foi executado no seu cluster ainda.** Ao executar, anote o que divergir — é material de estudo.

## 1. Publicar este repositório no GitHub (uma vez só)
1. Crie um repositório **público** vazio chamado `capa-labs` no seu GitHub (público evita configurar credenciais no Argo CD; para privado, use `argocd repo add` com token).
2. Na pasta que contém este README:
   ```bash
   git init && git branch -M main
   sh scripts/set-repo.sh https://github.com/<SEU_USUARIO>/capa-labs.git      # troca REPO_URL_PLACEHOLDER pela sua URL
   git add . && git commit -m "labs CAPA"
   git remote add origin https://github.com/<SEU_USUARIO>/capa-labs.git
   git push -u origin main
   ```
3. Nada nos manifestos depende de um usuário específico além dessa URL.

## 2. Levar os arquivos para a VM
Do seu PC (onde você tem o `~/.ssh/config` com o host `vm-capa-exam`):
```bash
scp -r capa-labs vm-capa-exam:~/
# ou: git clone https://github.com/<SEU_USUARIO>/capa-labs.git   (direto na VM)
```
Ou abra a pasta no VS Code Remote-SSH (`File → Open Folder → /home/ops/capa-labs`).

## 2b. Simulados e estudo
- `00-estudo/termos-e-pegadinhas.md` — pontos de atenção por domínio (mesmo conteúdo da aba "Pontos de atenção para a prova" do artefato).
- `00-estudo/cobertura-simulados.md` — qual lab cobre cada tema cobrado nos simulados (regra: tudo o que cai nos simulados está em um lab).
- `00-estudo/ambiente-e-validacao.md` — ambiente da VM (Alpine/BusyBox), o que foi validado e onde, o que ainda não foi testado.
- `99-simulados-fontes/exam1..5.json` — fonte dos 5 simulados (a página publicada é o jeito normal de usar).

## 2c. Treinamento oficial LFS256
`00-lfs256-treinamento/` guarda o ponto em que você está no curso, anotações e os blocos de código de cada lição, além do guia `exercicios-oficiais.md` com os 9 labs do PDF *Lab Exercises* e o lab equivalente aqui.

## 3. Ordem de estudo (alinhada aos pesos da prova)
| # | Lab | Domínio (peso) | Tempo |
|---|---|---|---|
| 0 | `00-preparacao` | verificação do ambiente | 10 min |
| 1 | `01-argocd/01-gitops-basico` | Argo CD (34%) | 35 min |
| 1b | `01-argocd/06-rollback-e-delecao` | Argo CD | 40 min |
| 2 | `01-argocd/02-sync-waves-hooks` ⭐ | Argo CD | 60–90 min |
| 3 | `01-argocd/03-helm-kustomize` | Argo CD | 35 min |
| 4 | `01-argocd/04-applicationset` | Argo CD | 35 min |
| 4b | `01-argocd/05-rbac-contas-locais` → `08-autenticacao-tokens-sso` | Argo CD (segurança, extra do LFS256) | 30 + 60 min |
| 4c | `01-argocd/07-notifications` | Argo CD (extensões, extra do LFS256) | 45 min |
| 4d | `01-argocd/09-mini-lab-3-2-app-do-curso` e `10-mini-lab-3-3-rbac-do-curso` | Argo CD (labs 3.2 e 3.3 do curso, na UI) | 40 + 30 min |
| 4e | `01-argocd/11-sync-options-diff-tracking` → `12-appproject-restricoes-e-settings` (+ Parte C do 03) | Argo CD (cobertura dos simulados) | 45 + 50 min |
| 5 | `03-workflows/01-fundamentos` → `06-ci-cd-steps` → `07-controle-limites-e-recursos` | Argo Workflows (36%) | ~5 h |
| 6 | `02-rollouts/01-bluegreen` → `04-workloadref-migracao` → `05-canary-avancado-e-analise` | Argo Rollouts (18%) | ~3 h |
| 7 | `04-events/01-...` → `03-pulsar` → `04-eventbus-auth-submit-from` | Argo Events (12%) | ~2 h |
| 8 | `05-integracao` | todos | depois |

> ⭐ O lab de Sync Waves/Hooks foi escrito com mais detalhe, a seu pedido.
> Sugestão: 1h30 por dia = ~1 lab por dia. Intercale com os simulados (artefato "Simulados CAPA") a cada fim de domínio.

## 4. Estudo complementar
- `00-estudo/termos-e-pegadinhas.md` — termos principais e "pontos de atenção" por domínio (a mesma lista da aba do artefato dos simulados).

## 5. Planejamento de memória (cluster de 10 GB)
| Combinação ligada | Estimativa |
|---|---|
| K3s + Argo CD | ~2,3 GiB |
| + Workflows (minimal) | +0,3 GiB |
| + Rollouts + app de demo | +0,3 GiB |
| + Events (EventBus 3 réplicas) | +0,5 GiB |
Cabe tudo, mas **rode um lab por vez** e limpe ao final (`Limpeza` de cada README).

## 6. Memória do que você quer fazer (para entrevistas)
Você quer poder dizer que **conhece de fato** Sync Waves/Hooks, Blue-Green, Canary + Analysis, Workflows (steps/DAG/loops/templates/cron) e Events (EventSource → EventBus → Sensor → Trigger). Cada lab acima mapeia para uma frase de entrevista.

## Estrutura
```
capa-labs/
├── 00-preparacao/          verificação do ambiente
├── 00-estudo/              termos e pegadinhas
├── 01-argocd/              01 gitops · 02 sync waves/hooks · 03 helm/kustomize · 04 applicationset · 05 rbac · 06 rollback/exclusão · 07 notifications · 08 autenticação/tokens/SSO · 09 mini lab 3.2 (app do curso) · 10 mini lab 3.3 (RBAC do curso) · 11 sync options/diff/tracking · 12 AppProject restrito/ajustes
├── 02-rollouts/            01 blue-green · 02 canary · 03 analysis/rollback · 04 workloadRef · 05 canary avançado e análise
├── 03-workflows/           01 fundamentos · 02 params/outputs · 03 fan-out/in · 04 templates/cron/retry · 05 artifacts · 06 ci/cd com steps · 07 controle, limites e recursos
├── 04-events/              01 webhook→workflow · 02 calendar/filtros/conditions · 03 pulsar · 04 eventbus/auth/submit-from
├── 05-integracao/          desenho do fluxo completo
└── scripts/                verificar.sh (ambiente pronto para o lab?) · set-repo.sh · validar-alpine.sh (confere o Alpine, só leitura)
```
