# 00 — Preparação e verificação do ambiente (Lab 3.1)

Esta VM **já está preparada**. Os três scripts desta pasta (`01-rede.sh`, `02-base.sh` e `03-argo.sh argocd`) já foram executados e o Argo CD já está instalado.

> **Não rode os scripts de novo.** Eles existem para recriar a VM do zero (ou instalar o Workflows, o Rollouts e o Events quando chegar a vez deles). Neste lab você só **confere** se está tudo certo.

## 1. Conferir se está pronto

Na VM, como `ops`, em qualquer pasta:

```bash
exec sh -l                                   # carrega o KUBECONFIG
cd ~/vscode/lab-manifests/capa-labs-repo
sh scripts/verificar.sh                      # base + Argo CD (somente leitura)
```

O script mostra `[OK]`, `[AVISO]` ou `[FALHOU]` para cada item e termina com **PRONTO** ou **NAO PRONTO**.

| Resultado | O que fazer |
|---|---|
| `>>> PRONTO para seguir com o lab.` | Pode seguir para o Lab 3.2. |
| `[AVISO] CLI sem login` | Só falta entrar no CLI (comando abaixo). Não impede nada. |
| `[FALHOU] ...` | Leia a linha: ela diz o que está fora do ar. Cole a saída no chat. |

### Entrar no CLI do Argo CD
```bash
argocd login 192.168.56.105:30443 --username admin --insecure \
  --password "$(argocd admin initial-password -n argocd | head -n 1)"
argocd account get-user-info                 # confirma que está logado
```

### Conferência manual (é o que o script faz por baixo)
```bash
kubectl get nodes -o wide                    # capa-lab  Ready
kubectl get pods -A                          # tudo Running/Completed
free -m                                      # coluna available: deve sobrar mais de 3000 MiB só com o Argo CD
kubectl -n argocd get deploy                 # todos com READY 1/1
curl -sk -o /dev/null -w '%{http_code}\n' https://192.168.56.105:30443/   # 200
argocd version --client ; argo version ; kubectl argo rollouts version
```

## 2. Instalar o que falta (só quando chegar a vez)

Cada componente se instala **uma vez**, no começo do primeiro lab dele, e se confere com o mesmo `verificar.sh`:

| Quando | Instalar | Conferir |
|---|---|---|
| Labs 4.1 e 4.2 (Workflows) | `sh 00-preparacao/scripts/03-argo.sh workflows` | `sh scripts/verificar.sh workflows` |
| Labs 5.1 e 5.2 (Rollouts) | `sh 00-preparacao/scripts/03-argo.sh rollouts` | `sh scripts/verificar.sh rollouts` |
| Lab 6.1 (Events, precisa do Workflows) | `sh 00-preparacao/scripts/03-argo.sh events` | `sh scripts/verificar.sh events` |

`sh scripts/verificar.sh tudo` mostra o estado de todos de uma vez e diz quais ainda não estão instalados.

## 3. Boas práticas durante os labs
- **Um lab por vez**; limpe no final (seção *Limpeza*).
- Anote qualquer divergência entre o README e o que acontece (versões mudam).
- Antes de desligar: pare os `port-forward` (`pkill -f port-forward`) e use o procedimento de desligamento seguro que já combinamos.
- Snapshot da VM no VirtualBox **antes** de experimentos arriscados (o "banco quebrado" do lab de waves, por exemplo).

## Para recriar a VM do zero (só se for preciso)
Ordem: `01-rede.sh` (como root, ajusta a rede), `02-base.sh` (K3s e ferramentas) e `03-argo.sh argocd`. O passo a passo completo está na aba **Ambiente e validação**.
