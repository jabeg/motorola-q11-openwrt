#!/bin/bash
# ============================================================
# Motorola Q11 AX1800 (MH7601/MH7603) — Deploy Script
# Usage: bash deploy.sh <router-ip> <root-password>
# ============================================================
set -e

ROUTER_IP="${1}"
ROUTER_PASS="${2}"
DIR="$(cd "$(dirname "$0")" && pwd)"

if [ -z "$ROUTER_IP" ] || [ -z "$ROUTER_PASS" ]; then
    echo "Usage: bash deploy.sh <router-ip> <root-password>"
    echo "Example: bash deploy.sh 10.10.60.210 MyWifiPassword"
    exit 1
fi

if ! command -v sshpass &>/dev/null; then
    echo "ERROR: sshpass is required."
    echo "  macOS:  brew install sshpass"
    echo "  Ubuntu: apt install sshpass"
    exit 1
fi

SSH_OPTS="-o StrictHostKeyChecking=no -o PreferredAuthentications=password -o ConnectTimeout=10"
SSH="sshpass -p '$ROUTER_PASS' ssh $SSH_OPTS root@$ROUTER_IP"

run() {
    sshpass -p "$ROUTER_PASS" ssh $SSH_OPTS root@$ROUTER_IP "$1"
}

upload() {
    local src="$1" dst="$2"
    echo "  → $dst"
    python3 -c "
import sys
data = open('$src','r').read()
lines = data.split('\n')
cmds = ['> $dst']
for line in lines:
    escaped = line.replace(\"'\", \"'\\\"'\\\"'\")
    cmds.append(\"printf '%s\\\\n' '\" + escaped + \"' >> $dst\")
sys.stdout.write(';'.join(cmds))
" | sshpass -p "$ROUTER_PASS" ssh $SSH_OPTS root@$ROUTER_IP sh
}

echo ""
echo "╔══════════════════════════════════════════════╗"
echo "║   Motorola Q11 AX1800 — Deploy               ║"
echo "╚══════════════════════════════════════════════╝"
echo "  Target : $ROUTER_IP"
echo ""

echo "▶ [1/6] Testing SSH connection..."
run "echo '  SSH OK — hostname: $(cat /proc/sys/kernel/hostname)'"

echo "▶ [2/6] Disabling Minim cloud services..."
run '
for svc in unum unum-support unum-updater minim_inits; do
    if [ -f "/etc/init.d/$svc" ]; then
        /etc/init.d/$svc stop 2>/dev/null
        /etc/init.d/$svc disable 2>/dev/null
        echo "  disabled: $svc"
    fi
done
'

echo "▶ [3/6] Enabling internet access on router (route + DNS)..."
run '
ip route add default via 10.10.60.1 2>/dev/null || ip route add default via 192.168.1.1 2>/dev/null || true
grep -q "8.8.8.8" /etc/resolv.conf || echo "nameserver 8.8.8.8" >> /etc/resolv.conf
echo "  done"
'

echo "▶ [4/6] Enabling HTTP on ports 80 and 8080..."
run '
uci add_list uhttpd.main.listen_http="0.0.0.0:80" 2>/dev/null || true
uci add_list uhttpd.main.listen_http="[::]:80" 2>/dev/null || true
uci add_list uhttpd.main.listen_http="0.0.0.0:8080" 2>/dev/null || true
uci commit uhttpd
/etc/init.d/uhttpd restart
echo "  uhttpd listening on :80 and :8080"
'

echo "▶ [5/6] Enabling ttyd web terminal on port 7681..."
run '
uci set ttyd.@ttyd[0].enable="1"
uci set ttyd.@ttyd[0].port="7681"
uci commit ttyd
/etc/init.d/ttyd start 2>/dev/null || true
echo "  ttyd running on :7681"
'

echo "▶ [6/6] Uploading admin scripts..."
upload "$DIR/scripts/admin.sh"         "/www/cgi-bin/admin.sh"
upload "$DIR/scripts/router.sh"        "/www/cgi-bin/router.sh"
upload "$DIR/scripts/wet_bridge.sh"    "/usr/sbin/wet_bridge.sh"
upload "$DIR/scripts/wetbridge_init.sh" "/etc/init.d/wetbridge"

run '
chmod +x /www/cgi-bin/admin.sh /www/cgi-bin/router.sh /usr/sbin/wet_bridge.sh /etc/init.d/wetbridge
/etc/init.d/wetbridge enable 2>/dev/null || true
echo "  permissions set"
'

echo ""
echo "╔══════════════════════════════════════════════╗"
echo "║   Deploy complete!                            ║"
echo "╚══════════════════════════════════════════════╝"
echo ""
echo "  Admin panel  →  http://$ROUTER_IP:8080/cgi-bin/router.sh"
echo "  Dashboard    →  http://$ROUTER_IP:8080/cgi-bin/admin.sh"
echo "  Web terminal →  http://$ROUTER_IP:7681"
echo "  SSH          →  ssh root@$ROUTER_IP"
echo ""
