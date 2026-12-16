# 00 — Preparação e verificação do ambiente

Antes de qualquer lab, confirme que a base está saudável (leva 5 minutos).

```bash
# login shell para carregar KUBECONFIG
exec sh -l

kubectl get nodes -o wide                        # capa-lab  Ready
kubectl get pods -A                              # tudo Running/Completed
free -h                                          # memória disponível (deve sobrar > 5 GiB só com Argo CD)
sh ~/lab-prep/03-argo.sh status                  # (ajuste o caminho onde estão seus scripts) mostra o que está instalado

argocd login 192.168.56.105:30443 --username admin --insecure     # senha: kubectl -n argocd get secret argocd-initial-admin-secret -o jsonpath='{.data.password}' | base64 -d
argocd app list
argo version ; kubectl argo rollouts version
```

## Instalar o que falta
```bash
sh 03-argo.sh workflows     # só uma opção por vez
sh 03-argo.sh rollouts
sh 03-argo.sh events        # precisa do Argo Events apenas nos labs 04-events
```

## Boas práticas durante os labs
- **Um lab por vez**; limpe no final (seção *Limpeza*).
- Anote no seu caderno qualquer divergência entre o README e o que acontece (versões mudam).
- Antes de desligar: pare os `port-forward` (`pkill -f port-forward`) e use o procedimento de desligamento seguro que já combinamos.
- Snapshot da VM no VirtualBox **antes** de experimentos arriscados (o "banco quebrado" do lab de waves, por exemplo).
