#!/bin/sh
# Fixa o IP da rede host-only (eth0) e mantem a bridge (eth1) em DHCP.
# Uso (como root, de preferencia na consola do VirtualBox):
#   sh 01-rede.sh 192.168.56.20
set -eu

IP="${1:-}"
[ "$(id -u)" -eq 0 ] || { echo "Execute como root (doas sh $0 <IP>)"; exit 1; }

echo "$IP" | grep -Eq '^192\.168\.56\.([0-9]{1,3})$' || {
    echo "Uso: sh $0 192.168.56.X"; exit 1; }
LAST="${IP##*.}"
if [ "$LAST" -lt 2 ] || [ "$LAST" -gt 254 ] || [ "$LAST" -eq 100 ]; then
    echo "IP invalido: .1 e o host, .100 e o servidor DHCP do VirtualBox."; exit 1
fi
if [ "$LAST" -ge 101 ]; then
    echo "AVISO: $IP esta no intervalo DHCP padrao (101-254)."
    echo "Suba o 'Lower Address Bound' do vboxnet0 acima deste IP, ou use um abaixo de .100."
fi

for IF in eth0 eth1; do
    ip link show "$IF" >/dev/null 2>&1 || { echo "Interface $IF nao encontrada"; exit 1; }
done

BKP="/etc/network/interfaces.bak.$(date +%Y%m%d-%H%M%S)"
cp /etc/network/interfaces "$BKP"

cat > /etc/network/interfaces <<EOF
auto lo
iface lo inet loopback

# Adapter 1 - Host-only (vboxnet0): IP fixo, sem gateway
auto eth0
iface eth0 inet static
    address $IP
    netmask 255.255.255.0

# Adapter 2 - Bridge: saida para a internet por DHCP
auto eth1
iface eth1 inet dhcp
EOF

echo "Backup guardado em $BKP"
echo "Configuracao gravada. Reinicie agora:  reboot"
echo "Depois confirme:  ip -4 addr ; ip route ; ping -c 3 dl-cdn.alpinelinux.org"
