# Ambiente e validação

Esta página reúne tudo sobre o ambiente de laboratório: **como a VM foi preparada, comando a comando**, onde cada coisa foi validada, o que ainda não foi testado, como atualizar o repositório e como validar na VM Alpine. Ela existe porque um erro real apareceu: o `set-repo.sh` foi verificado numa máquina com `grep` GNU e falhou na sua VM Alpine, que usa o `grep` do BusyBox.

## 1. O ambiente alvo

| Item | Valor | De onde vem a informação |
|---|---|---|
| Sistema | Alpine Linux 3.24.4, com BusyBox v1.37.0 | **Confirmado por você em 2026-12-16** com `/etc/os-release` e `busybox` (primeira linha) na própria VM |
| Kubernetes | K3s, nó único, rodando **dentro do próprio Alpine** (não há outra máquina) | Confirmado por você; instalação no `02-base.sh` |
| VM no VirtualBox | `capa-exam`, 4 vCPU, 10240 MB de RAM, disco de 60 GB | Guia de instalação da VM |
| Rede | Adapter 1 host-only `vboxnet0` (eth0), Adapter 2 em bridge `wlo1` (eth1) | Guia de instalação da VM |
| Hostname e usuário | `capa-lab`, usuário `ops` | Prompt e mensagem do `git commit` que você colou |
| IP do lab | `192.168.56.105` (o guia propunha `.20`) | Os labs e os manifestos usam o `.105` |
| Versões instaladas | K3s v1.36.6, Argo CD 3.6.3, Workflows 4.1.7, Rollouts 1.10.2, Events 1.9.11 | `02-base.sh` e `03-argo.sh` |
| Versões do curso LFS256 | CLI do Argo CD v3.1.8, Workflows v3.7.3, Rollouts v1.8.3 | PDF de exercícios do curso |

**Como o Alpine foi confirmado:** eu não tenho acesso à sua VM, então a confirmação é a saída dos comandos que você rodou e colou no chat. Até esse dia, o "é um Alpine" vinha só do que você tinha me contado no início do estudo. Isso explica por que o erro do `grep` passou: eu tinha a informação, mas testei os scripts num sistema GNU.

## 2. Preparação do ambiente: todos os comandos, em ordem

> **Esta VM já está preparada.** Esta seção serve para recriar a VM do zero ou para consulta; **não rode estes passos de novo** só para fazer os labs. Para conferir se o ambiente está pronto antes de um lab, use `sh scripts/verificar.sh` (seção 7).

**Atenção:** esta sequência foi reconstruída a partir do guia "Lab CAPA — VM Alpine no VirtualBox" e dos scripts de `00-preparacao`. Ela não é o seu histórico real. Se você fez algo à mão que não está aqui, rode `history | tail -300` na VM, **apague senhas e tokens** e cole no chat que eu acrescento.

### 2.1 VirtualBox (no notebook, com a VM desligada)

```bash
free -h; nproc      # o notebook tem folga para 10 GB e 4 vCPU?
VBoxManage modifyvm capa-exam --memory 10240 --cpus 4
VBoxManage showvminfo capa-exam | grep -Ei 'memory|cpus|NIC [12]|vdi|vmdk'
```

1. Baixe em alpinelinux.org/downloads a imagem **Virtual x86_64 3.24.4** e confira o SHA256 com `sha256sum`.
2. Em Settings, Storage, monte a ISO no drive óptico. O disco deve ter 60 GB (dinâmico).
3. Confirme a ordem dos adaptadores: Adapter 1 = Host-only `vboxnet0`, Adapter 2 = Bridged `wlo1`.

Use a 3.24.4 ou mais nova: em novembro de 2026 o Alpine publicou essa versão junto com um alerta de bypass de senha no `openssh-server`.

### 2.2 Instalar o Alpine (console da VM)

Entre como `root` (sem senha), rode `setup-alpine` e responda:

| Pergunta | Resposta |
|---|---|
| Keymap | o do seu teclado (`pt` ou `br`) |
| Hostname | `capa-lab` |
| Interfaces | `eth0` = dhcp, depois `eth1` = dhcp, `done`; sem configuração manual |
| Senha de root | uma senha forte |
| Timezone | `Europe/Lisbon` |
| Proxy e NTP | `none` e o padrão |
| Mirror | `f` (mais rápido) ou o padrão |
| Usuário | `ops`, com senha |
| Chave SSH do `ops` | o conteúdo de `~/.ssh/id_ed25519.pub` do notebook, ou `none` |
| SSH server | `openssh` |
| Disco e modo | `sda` e `sys`, confirme com `y` |

Ao terminar: `poweroff`, remova a ISO do drive óptico e ligue a VM.

### 2.3 Fixar o IP e acessar por SSH

Na console da VM, anote o que o DHCP entregou:

```bash
ip -4 addr show eth0    # host-only, esperado: 192.168.56.101 a .254
ip -4 addr show eth1    # IP da sua rede Wi-Fi
```

No notebook, copie os scripts para o IP atual. Na console, como `ops`, fixe o IP (aqui, o `.105` que você usa) e reinicie:

```bash
scp 01-rede.sh 02-base.sh 03-argo.sh ops@IP_ATUAL:
doas sh 01-rede.sh 192.168.56.105
doas reboot
# depois do boot
ip -4 addr; ip route; ping -c 3 dl-cdn.alpinelinux.org
```

O `01-rede.sh` guarda um backup de `/etc/network/interfaces` e grava `eth0` estático, sem gateway, e `eth1` por DHCP. A rota padrão deve sair pela `eth1`. Se a rede Wi-Fi bloquear a bridge, use NAT no Adapter 2, com a VM desligada: `VBoxManage modifyvm capa-exam --nic2 nat`.

O `.105` está dentro do pool DHCP do VirtualBox (101 a 254), e o script avisa disso. Para evitar que outra VM receba o mesmo endereço, suba o *Lower Address Bound* do `vboxnet0` acima do `.105`, depois de confirmar que o IP `.104` da outra VM (Debian) é fixo.

No notebook, acrescente ao `~/.ssh/config`:

```
Host vm-capa-exam
    HostName 192.168.56.105
    User ops
    IdentityFile ~/.ssh/id_ed25519
    IdentitiesOnly yes
    AddKeysToAgent yes
```

Sem chave cadastrada na instalação, rode `ssh-copy-id -i ~/.ssh/id_ed25519.pub vm-capa-exam`. Teste com `ssh vm-capa-exam`.

### 2.4 Base: Docker, K3s e CLIs com o `02-base.sh`

```bash
ssh vm-capa-exam
doas sh 02-base.sh      # pode ser rodado mais de uma vez
exit                    # saia e entre de novo (grupo docker e KUBECONFIG)
ssh vm-capa-exam
kubectl get nodes       # capa-lab deve estar Ready
```

O que o script faz, na ordem:

1. Confere que é root, que o usuário `ops` existe e que a `eth0` tem IP estático.
2. Habilita o repositório `community` em `/etc/apk/repositories` (com `sed -i -E`).
3. `apk update`, `apk upgrade` e `apk add bash bash-completion curl git jq make openssl nano htop ca-certificates coreutils findutils util-linux iptables helm docker docker-cli-buildx docker-cli-compose`.
4. Carrega os módulos `br_netfilter` e `overlay` (`modprobe`) e os grava em `/etc/modules`.
5. Cria `/etc/sysctl.d/90-k3s.conf` com `ip_forward`, `bridge-nf-call-iptables` e limites do `inotify`, e aplica com `sysctl -p`.
6. Define `rc_cgroup_mode="unified"` em `/etc/rc.conf` e inicia o serviço `cgroups`.
7. Desliga o swap (`swapoff -a`) e remove a linha de swap do `/etc/fstab`.
8. Muda `AllowTcpForwarding` para `yes` no `sshd_config` e reinicia o `sshd` (túneis do VS Code e do dashboard do Rollouts).
9. Ativa o Docker no boot e coloca `ops` no grupo `docker`.
10. Instala o K3s `v1.36.6+k3s1` com `--node-ip`, `--flannel-iface=eth0`, `--tls-san` e `--kube-proxy-arg=nodeport-addresses=192.168.56.0/24`, que deixa os NodePorts só na rede host-only.
11. Espera o nó ficar `Ready`.
12. Baixa os CLIs `argocd` v3.6.3, `argo` v4.1.7 e `kubectl-argo-rollouts` v1.10.2 para `/usr/local/bin`.
13. Copia o kubeconfig do K3s para `~ops/.kube/config` e cria `/etc/profile.d/capa.sh` com `KUBECONFIG` e o alias `k=kubectl`.

Antes de instalar o Argo, faça no notebook o snapshot da base: `VBoxManage snapshot capa-exam take base-limpa`.

### 2.5 Componentes Argo com o `03-argo.sh`

Como `ops`, um componente de cada vez, acompanhando o curso:

```bash
sh 03-argo.sh argocd      # namespace argocd, manifesto oficial, NodePort 30443
sh 03-argo.sh workflows   # namespace argo, quick-start-minimal (só lab), NodePort 30746
sh 03-argo.sh rollouts    # namespace argo-rollouts
sh 03-argo.sh events      # precisa do Workflows; instala EventBus e RBAC de exemplo
sh 03-argo.sh status      # nós, pods, memória e disco
```

O script aplica os manifestos com `kubectl apply --server-side --force-conflicts` e espera os Deployments ficarem `Available`. O manifesto *quick-start* do Workflows serve só para laboratório.

### 2.6 Interfaces e primeira validação

| Interface | Endereço no navegador do notebook |
|---|---|
| Argo CD | `https://192.168.56.105:30443`, usuário `admin` |
| Argo Workflows | `https://192.168.56.105:30746`, sem login |
| Dashboard do Rollouts | `ssh -L 3100:localhost:3100 vm-capa-exam`, depois `kubectl argo rollouts dashboard` e `http://localhost:3100` |

Os certificados são autoassinados, então o navegador mostra um aviso. Senha inicial do Argo CD: `argocd admin initial-password -n argocd`.

O lab está pronto quando o app de exemplo aparece como `Synced` e `Healthy`:

```bash
argocd login 192.168.56.105:30443 --username admin --insecure
argocd app create guestbook --repo https://github.com/argoproj/argocd-example-apps.git \
  --path guestbook --dest-server https://kubernetes.default.svc --dest-namespace default
argocd app sync guestbook
argocd app get guestbook
# depois de instalar o Workflows
argo submit -n argo --watch https://raw.githubusercontent.com/argoproj/argo-workflows/v4.1.7/examples/hello-world.yaml
```

Snapshots sugeridos no notebook: `base-limpa` (antes do Argo) e `argocd-ok` (com o guestbook em `Synced` e `Healthy`).

Para exportar a VM para outro notebook, com ela desligada: `VBoxManage export capa-exam -o capa-lab.ova`.

## 3. Onde cada coisa foi validada

Tudo abaixo rodou no meu ambiente de trabalho (Ubuntu 24.04, comandos GNU), **não** na sua VM.

| Verificação | Resultado | O que prova | O que não prova |
|---|---|---|---|
| Validação dos manifestos contra os CRDs oficiais (Application, ApplicationSet, AppProject, Rollout, AnalysisTemplate, Experiment) | 174 documentos, 0 erros | Os campos e tipos existem no esquema do projeto | Que o recurso funciona no cluster |
| `argo lint --offline` (argo 4.1.7) nos Workflows dos labs 01 e 07 | sem erros | Sintaxe e referências internas do Workflow | Que o Workflow roda |
| Testes de RBAC offline com `argocd admin settings rbac` (kubeconfig fictício) | resultados esperados nos labs 05 e 10 | A política `policy.csv` dá e nega o que o lab diz | O login e a UI reais |
| Leitura do código-fonte dos projetos Argo (repositórios clonados) | campos, valores padrão e opções do CLI conferidos | Que o campo ou a flag existe naquela versão | O comportamento em execução |
| Análise de sintaxe dos scripts `.sh` (`sh -n`, num sistema com dash) | sem erros | Sintaxe POSIX | Execução no Alpine |
| `validar-alpine.sh` rodado **por você na VM Alpine** em 2026-12-16 | 51 ok, 0 falhas, 4 avisos | O sistema, as ferramentas e o comportamento dos comandos do BusyBox funcionam como os labs assumem (seção 7) | O comportamento dos labs no cluster |
| Interface da página (Playwright) | sem erros de página | Que o artefato abre e navega | — |

## 4. O que ainda NÃO foi validado

- **Nenhum lab foi executado num cluster por mim.** O que está nos READMEs como comportamento esperado vem da documentação ou do código, e os pontos mais incertos estão marcados nos próprios READMEs.
- Os componentes Workflows, Rollouts e Events ainda **não estão instalados** na VM (só o Argo CD): os labs deles precisam do `03-argo.sh` correspondente antes.
- Que a imagem `apachepulsar/pulsar:3.3.3` **funciona** no lab de Events: só se confirmou que a tag existe no Docker Hub. As outras imagens de exemplo de terceiros também não foram verificadas.
- O conector `mockCallback` do Dex (lab 08) e o formato do cabeçalho de `authSecret` no webhook.
- Os scripts `00-preparacao` foram escritos para Alpine, mas eu não os executei nela.

Quando um passo divergir na VM, **a VM é a fonte da verdade**: me diga o que apareceu e eu ajusto o lab.

## 5. O que muda no Alpine

| Tema | No Alpine/BusyBox | Impacto nos labs |
|---|---|---|
| `grep` | O BusyBox só tem `-H -h -n -l -L -c -o -q -v -s -r -R -i -w -x -F -E -m -A -B -C -e -f`. Não existe `--include` nem `-P` | O `set-repo.sh` usava `--include` e falhou. Foi reescrito com `find` e `grep -l` |
| `grep` com alternância (`a` ou `b`) | Alternância no regex básico não é garantida | O lab 02-rollouts/05 passou a usar `grep -E`, que é padrão e funciona nos dois |
| Pacotes | `apk add`, não `apt` | `02-base.sh` já usa `apk` |
| `coreutils` e `findutils` | O `02-base.sh` instala as versões GNU de `ls`, `sort`, `find` e afins | O `find` da VM é o GNU. O pacote `grep` **não** está instalado (`apk info -e grep` não mostrou nada), então o `grep` é o do BusyBox |
| Shell | Os scripts usam `#!/bin/sh` (ash do BusyBox). O `bash` também é instalado | Scripts escritos em POSIX |

Varredura que fiz nos scripts e em todos os comandos dos READMEs: **só um** uso incompatível (o `grep --include` do `set-repo.sh`, já corrigido). Os demais comandos (`base64 -d`, `pkill -f`, `watch -n`, `free -h`, `grep -A` e `-i`) foram conferidos pelo script da seção 7, que você rodou na VM: todos passaram.

## 6. Atualizar o repositório com o `capa-labs-delta`

O `capa-labs-delta.tar.gz` traz 4 ficheiros: esta página (`00-estudo/ambiente-e-validacao.md`), o `README.md` da raiz, o README do lab `02-rollouts/05-canary-avancado-e-analise` e o novo `scripts/validar-alpine.sh`. Ele **não** traz o `set-repo.sh`, que você já corrigiu.

O `.tar.gz` guarda os caminhos já relativos à raiz do repositório, então ele tem de ser extraído **para dentro** da pasta do repositório (a que tem a pasta `.git`), seja qual for a pasta onde o `.tar.gz` estiver. Por isso o comando usa `-C`. Na VM:

```sh
cd ~/vscode/lab-manifests/capa-labs-repo        # raiz do repositório
git rev-parse --show-toplevel                   # deve mostrar esta mesma pasta; se der erro, você não está no repositório

# identidade do autor (uma vez). Troque o e-mail pelo REAL, sem aspas de exemplo
git config --global user.name "Fabio Kerber"
git config --global user.email "o-seu-email@exemplo.com"

# extrair o delta para dentro do repositório (ajuste o caminho do .tar.gz)
tar xzf ../capa-labs-delta.tar.gz -C .
git status --short          # deve listar exatamente os 4 ficheiros acima

git add -A
git commit -m "pagina ambiente e validacao; validar-alpine.sh; grep -E no lab rollouts 05"
git push
```

Se o `git status` responder `not a git repository`, você não está na raiz do repositório. Se listar outros ficheiros, pare e veja o que foi extraído no lugar errado: `tar tzf ../capa-labs-delta.tar.gz` mostra os 4 caminhos que o `tar` cria, e só esses podem ser removidos do lugar errado. O `.tar.gz` pode ser apagado depois do commit.

## 7. Validar na sua VM Alpine

### 7.0 Conferir se está pronto para o próximo lab (rápido)

```bash
cd ~/vscode/lab-manifests/capa-labs-repo
sh scripts/verificar.sh              # base + Argo CD
sh scripts/verificar.sh workflows    # depois de instalar o Workflows (idem rollouts, events)
sh scripts/verificar.sh tudo         # mostra tudo e o que ainda não está instalado
```

Só lê. Termina com **PRONTO** ou **NAO PRONTO** e diz o que falta. A aba Labs mostra o comando certo em cada lab, no quadro "O ambiente está pronto?".

### 7.1 Validação completa do Alpine

O `scripts/validar-alpine.sh` só **lê**: usa uma pasta temporária e não altera o cluster nem o repositório. Na raiz do repositório:

```sh
sh scripts/validar-alpine.sh | tee /tmp/validacao.txt
cat /tmp/validacao.txt          # cole esta saída no chat
```

O que ele confere, por seção:

1. Sistema: Alpine, BusyBox, shell e se o `grep` é o do BusyBox ou o GNU.
2. Ferramentas dos labs: `kubectl`, `k3s`, `argocd`, `argo`, `kubectl-argo-rollouts`, `git`, `curl`, `jq`, `base64`, `openssl`, `helm`, `docker`, `watch`, `pkill`, `free` e outras.
3. Comportamento dos comandos: `grep -E`, `grep -i -E -A1`, `find -exec grep -l`, `sed -i -E`, `base64 -d`, `free -h`, `pkill -f` e `watch -n1`.
4. Repositório: sintaxe dos scripts, ficheiros `.yaml` que ainda tenham `REPO_URL_PLACEHOLDER` e um teste do `set-repo.sh` numa cópia temporária.
5. Git: identidade configurada e os últimos commits (para ver o autor).
6. Rede: `eth0` em `192.168.56.105` e rota padrão pela `eth1`.
7. Cluster: nó `Ready`, pods fora de `Running` ou `Completed`, NodePorts 30443 e 30746 e os CRDs de cada componente.
8. Versões de `kubectl`, `argocd`, `argo`, Rollouts e K3s.
9. A tag `apachepulsar/pulsar:3.3.3` no Docker Hub (precisa de internet).

Como ler: `[OK]` passou, `[AVISO]` merece atenção mas pode ser normal (por exemplo, o Workflows ainda não instalado) e `[FALHOU]` precisa de ajuste. No fim há um resumo com as contagens.

**Resultado de 2026-12-16 na sua VM:** 51 verificações ok, 0 falhas e 4 avisos. Os 4 avisos são esperados: o `argo-server` (NodePort 30746) e os CRDs `rollouts`, `workflows` e `eventsources` não existem porque só o Argo CD está instalado. O shell é o `ash` do BusyBox (`/bin/sh` aponta para `/bin/busybox`), o `grep` é o do BusyBox e a tag `apachepulsar/pulsar:3.3.3` existe no Docker Hub.

**Precisa instalar mais alguma coisa no Alpine?** Pela varredura dos comandos dos labs, **não**: depois do `02-base.sh` e do `03-argo.sh` estão lá o `kubectl` (do K3s), `argocd`, `argo`, `kubectl-argo-rollouts`, `git`, `curl`, `jq`, `helm`, `docker` e `openssl`, e `base64`, `watch`, `pkill` e `free` vêm do BusyBox. O script acima mostra se algum falta de verdade. Opcionais: `doas apk add grep` para ter o `grep` GNU, e `openssh-client` só se quiser usar `ssh` de dentro da VM (os labs não precisam).

## 8. Git na VM: identidade do autor

No primeiro commit a VM avisou `Committer: ops <ops@capa-lab.my.domain>`: sem `user.name` e `user.email`, o Git inventa a identidade a partir do usuário e do hostname. Os dois commits que já estão no GitHub saíram assim. A seção 6 já configura a identidade para os próximos commits. Para corrigir os que já existem:

Só o **último** commit:

```sh
git commit --amend --reset-author --no-edit && git push --force-with-lease
```

**Todos** os commits (o primeiro também saiu com `ops`):

```sh
git rebase --root --exec 'git commit --amend --no-edit --reset-author' && git push --force-with-lease
```

- Faça isso **depois** do commit da seção 6 e com a identidade já configurada: o `rebase --root` reescreve também o commit novo, e o `--amend` só reescreve o último, que passa a ser o novo.
- `--reset-author` reescreve o autor e o committer com a identidade configurada. Isso muda os identificadores (hash) dos commits.
- `--force-with-lease` é necessário porque o histórico publicado foi reescrito, e só sobrescreve o GitHub se ninguém mais tiver enviado nada depois do seu último `fetch`. Num repositório só seu, é seguro.
- Use o e-mail da sua conta do GitHub (ou o endereço `noreply` que ela mostra em Settings, Emails) para os commits aparecerem ligados ao seu perfil.
- Teste de ambos os comandos feito num repositório de teste com GNU Git, não na VM.

## 9. Regra prática

Se um comando falhar com `unrecognized option`, `applet not found` ou se sair sem resultado quando deveria ter, suspeite do BusyBox. Duas saídas: instalar a versão GNU (`doas apk add <pacote>`) ou me enviar a saída para eu reescrever o passo no lab.
