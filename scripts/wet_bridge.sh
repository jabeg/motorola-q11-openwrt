#!/bin/sh
# WET Bridge - Transparent L2 WiFi passthrough (no NAT)
# wl1 (5GHz) connects to upstream as STA in WET mode.
# eth0 (WAN port) is bridged with wl1 transparently.
# Devices on eth0 appear directly on upstream network — no NAT.

CONF_FILE="/etc/wetbridge.conf"
WPA_CONF="/tmp/wpa_uplink.conf"
WPA_PID="/var/run/wpa_sup_wl1.pid"
BRIDGE="br-pass"
LOG_TAG="wet_bridge"

log() { logger -t "$LOG_TAG" "$1"; echo "$1"; }

is_active() { brctl show "$BRIDGE" >/dev/null 2>&1; }

get_wl1_hostapd_pid() {
    for pid in $(pgrep hostapd); do
        grep -q "wl1" /proc/$pid/cmdline 2>/dev/null && echo $pid && return
    done
}

start() {
    local ssid="$1"
    local pass="$2"
    local enc="$3"

    if [ -z "$ssid" ]; then
        log "ERROR: SSID is required"
        exit 1
    fi

    if is_active; then
        log "WET bridge already active. Run stop first."
        exit 1
    fi

    log "Starting WET bridge to SSID: $ssid"

    # Save config for persistence
    cat > "$CONF_FILE" << CFGEOF
SSID="$ssid"
PASS="$pass"
ENC="$enc"
CFGEOF

    # Build wpa_supplicant config
    if [ "$enc" = "none" ]; then
        cat > "$WPA_CONF" << WPAEOF
ctrl_interface=/var/run/wpa_supplicant
network={
    ssid="$ssid"
    key_mgmt=NONE
    scan_ssid=1
}
WPAEOF
    else
        cat > "$WPA_CONF" << WPAEOF
ctrl_interface=/var/run/wpa_supplicant
network={
    ssid="$ssid"
    psk="$pass"
    key_mgmt=WPA-PSK
    scan_ssid=1
}
WPAEOF
    fi

    # Kill Broadcom daemons that fight wpa_supplicant for radio control
    log "Stopping Broadcom WiFi management daemons..."
    kill $(pgrep acsd2) 2>/dev/null && log "  acsd2 stopped (was hopping channels)"
    kill $(pgrep openwrt_wifi_agent) 2>/dev/null && log "  openwrt_wifi_agent stopped"
    kill $(pgrep wlssk) 2>/dev/null && log "  wlssk stopped"
    sleep 2

    # Stop hostapd on wl1 (5GHz AP)
    local hpid
    hpid=$(get_wl1_hostapd_pid)
    if [ -n "$hpid" ]; then
        log "Stopping hostapd on wl1 (pid $hpid)"
        kill "$hpid" 2>/dev/null
        sleep 2
    fi

    # Remove wl1 from br-lan
    brctl delif br-lan wl1 2>/dev/null && log "Removed wl1 from br-lan"

    # Configure Broadcom wl1: STA mode + WET (transparent bridge)
    wl -i wl1 ap 0       # disable AP mode -> STA
    wl -i wl1 wet 1      # enable WET mode (MAC translation at driver level)
    ip link set wl1 up

    # Start wpa_supplicant for WPA authentication
    wpa_supplicant -D nl80211 -i wl1 -c "$WPA_CONF" -B -P "$WPA_PID" 2>/dev/null \
        || wpa_supplicant -D wext -i wl1 -c "$WPA_CONF" -B -P "$WPA_PID" 2>/dev/null
    log "wpa_supplicant started, waiting for association..."
    local i=0
    while [ $i -lt 20 ]; do
        sleep 1
        local state
        state=$(wpa_cli -i wl1 status 2>/dev/null | grep "^wpa_state=" | cut -d= -f2)
        [ "$state" = "ASSOCIATED" ] || [ "$state" = "COMPLETED" ] && break
        i=$((i+1))
    done
    state=$(wpa_cli -i wl1 status 2>/dev/null | grep "^wpa_state=" | cut -d= -f2)
    log "Association state: ${state:-unknown}"

    # Create transparent bridge: wl1 (upstream WiFi) + eth0 (WAN port)
    brctl addbr "$BRIDGE" 2>/dev/null
    brctl setfd "$BRIDGE" 0       # no STP forwarding delay
    brctl stp "$BRIDGE" off
    brctl addif "$BRIDGE" wl1
    brctl addif "$BRIDGE" eth0
    ip link set eth0 up
    ip link set "$BRIDGE" up

    # Assign management IP directly to wl1 so Q11 is reachable from upstream
    # (br-pass shows NO-CARRIER when eth0 is unplugged; wl1 direct IP works regardless)
    local mgmt_ip mgmt_mask
    mgmt_ip=$(ip addr show br-lan | awk '/inet /{print $2}' | cut -d/ -f1 | head -1)
    mgmt_mask=$(ip addr show br-lan | awk '/inet /{print $2}' | cut -d/ -f2 | head -1)
    [ -z "$mgmt_ip" ] && mgmt_ip="10.10.60.210"
    [ -z "$mgmt_mask" ] && mgmt_mask="24"
    ip addr add "${mgmt_ip}/${mgmt_mask}" dev wl1 2>/dev/null
    echo "MGMT_IP=${mgmt_ip}" >> "$CONF_FILE"

    log "WET bridge active: wl1 <-> eth0 (br-pass). Devices on WAN port get upstream IPs."
    log "Q11 management reachable at $mgmt_ip from upstream (via wl1) AND local (via br-lan)"
}

stop() {
    log "Stopping WET bridge..."

    # Kill wpa_supplicant
    if [ -f "$WPA_PID" ]; then
        kill "$(cat $WPA_PID)" 2>/dev/null
        rm -f "$WPA_PID"
    fi
    wpa_cli -i wl1 terminate 2>/dev/null

    # Tear down bridge
    ip link set "$BRIDGE" down 2>/dev/null
    brctl delif "$BRIDGE" wl1 2>/dev/null
    brctl delif "$BRIDGE" eth0 2>/dev/null
    brctl delbr "$BRIDGE" 2>/dev/null

    # Restore wl1: back to AP mode
    wl -i wl1 wet 0
    wl -i wl1 ap 1
    ip link set wl1 up
    brctl addif br-lan wl1 2>/dev/null

    # Restart hostapd on wl1
    local hapd_conf="/tmp/wl1_hapd.conf"
    if [ -f "$hapd_conf" ]; then
        hostapd -B "$hapd_conf" 2>/dev/null
        log "hostapd restarted on wl1"
    else
        wifi reload >/dev/null 2>&1 &
    fi

    rm -f "$CONF_FILE" "$WPA_CONF"
    log "WET bridge stopped. wl1 restored to AP mode."
}

status() {
    if is_active; then
        local ssid state wl1_mac
        ssid=$(grep 'SSID=' "$CONF_FILE" 2>/dev/null | cut -d'"' -f2)
        state=$(wpa_cli -i wl1 status 2>/dev/null | grep "^wpa_state=" | cut -d= -f2)
        wl1_mac=$(cat /sys/class/net/wl1/address 2>/dev/null)
        echo "ACTIVE=1"
        echo "SSID=$ssid"
        echo "WPA_STATE=${state:-unknown}"
        echo "WL1_MAC=$wl1_mac"
        echo "BRIDGE_MEMBERS=$(brctl show $BRIDGE 2>/dev/null | awk 'NR>1{print $NF}' | tr '\n' ' ')"
    else
        echo "ACTIVE=0"
        [ -f "$CONF_FILE" ] && cat "$CONF_FILE"
    fi
}

case "$1" in
    start)  start "$2" "$3" "$4" ;;
    stop)   stop ;;
    status) status ;;
    *)      echo "Usage: $0 {start <ssid> <pass> <enc>|stop|status}"; exit 1 ;;
esac
