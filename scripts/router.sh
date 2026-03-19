#!/bin/ash
# Router Admin Panel CGI Script
# Motorola Q11 / OpenWrt / BusyBox ash
# Place at /www/cgi-bin/router.sh and chmod +x

# ─── HTTP Header ──────────────────────────────────────────────────────────────
echo "Content-Type: text/html; charset=UTF-8"
echo "Cache-Control: no-cache, no-store"
echo ""

# ─── URL Decode ───────────────────────────────────────────────────────────────
urldecode() {
    local s="${1//+/ }"
    printf '%b' "${s//%/\\x}"
}

# ─── Parse Query String ───────────────────────────────────────────────────────
get_param() {
    local key="$1"
    local val=""
    local pair
    local IFS_BAK="$IFS"
    IFS='&'
    for pair in $QUERY_STRING; do
        IFS='='
        set -- $pair
        IFS='&'
        if [ "$1" = "$key" ]; then
            val="$2"
            break
        fi
    done
    IFS="$IFS_BAK"
    urldecode "$val"
}

# ─── Parse POST Data ──────────────────────────────────────────────────────────
POSTDATA=""
if [ "$REQUEST_METHOD" = "POST" ]; then
    if [ -n "$CONTENT_LENGTH" ] && [ "$CONTENT_LENGTH" -gt 0 ] 2>/dev/null; then
        POSTDATA=$(head -c "$CONTENT_LENGTH" 2>/dev/null)
    fi
fi

post_param() {
    local key="$1"
    local val=""
    local pair
    local IFS_BAK="$IFS"
    IFS='&'
    for pair in $POSTDATA; do
        IFS='='
        set -- $pair
        IFS='&'
        if [ "$1" = "$key" ]; then
            val="$2"
            break
        fi
    done
    IFS="$IFS_BAK"
    urldecode "$val"
}

# ─── Current Page ─────────────────────────────────────────────────────────────
PAGE=$(get_param "page")
[ -z "$PAGE" ] && PAGE="dashboard"

# ─── UCI helpers ──────────────────────────────────────────────────────────────
uci_get() {
    uci get "$1" 2>/dev/null
}

uci_set() {
    uci set "$1"="$2" 2>/dev/null
}

# ─── HTML Helpers ─────────────────────────────────────────────────────────────
html_escape() {
    local s="$1"
    s="${s//&/&amp;}"
    s="${s//</&lt;}"
    s="${s//>/&gt;}"
    s="${s//\"/&quot;}"
    printf '%s' "$s"
}

alert_success() {
    echo "<div class=\"alert alert-success\">$1</div>"
}

alert_error() {
    echo "<div class=\"alert alert-error\">$1</div>"
}

alert_warning() {
    echo "<div class=\"alert alert-warning\">$1</div>"
}

# ─── HTML Head / CSS ──────────────────────────────────────────────────────────
print_head() {
    local title="$1"
    cat <<'HTMLHEAD'
<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="UTF-8">
<meta name="viewport" content="width=device-width, initial-scale=1.0">
HTMLHEAD
    echo "<title>Router Admin - $title</title>"
    cat <<'STYLES'
<style>
  *, *::before, *::after { box-sizing: border-box; margin: 0; padding: 0; }
  body { font-family: 'Segoe UI', Arial, sans-serif; background: #f0f2f5; color: #333; min-height: 100vh; }
  /* Topbar */
  .topbar {
    background: linear-gradient(90deg, #1a1a2e 0%, #16213e 100%);
    color: #fff; padding: 0 24px;
    display: flex; align-items: center; justify-content: space-between;
    height: 56px; box-shadow: 0 2px 8px rgba(0,0,0,0.4);
    position: sticky; top: 0; z-index: 100;
  }
  .topbar .brand { font-size: 1.2rem; font-weight: 700; letter-spacing: 1px; color: #a8d8ea; }
  .topbar .brand span { color: #fff; }
  .topbar .device-info { font-size: 0.78rem; color: #8899aa; }
  /* Nav */
  nav {
    background: #16213e;
    display: flex; flex-wrap: wrap; gap: 2px;
    padding: 0 16px;
    border-bottom: 2px solid #0f3460;
  }
  nav a {
    color: #a0b4c8; text-decoration: none;
    padding: 12px 18px; font-size: 0.88rem; font-weight: 500;
    border-bottom: 3px solid transparent;
    transition: color 0.2s, border-color 0.2s;
    display: flex; align-items: center; gap: 6px;
  }
  nav a:hover { color: #fff; }
  nav a.active { color: #4fc3f7; border-bottom-color: #4fc3f7; }
  /* Layout */
  .container { max-width: 1100px; margin: 0 auto; padding: 24px 16px; }
  .grid-2 { display: grid; grid-template-columns: repeat(2, 1fr); gap: 20px; }
  @media (max-width: 760px) { .grid-2 { grid-template-columns: 1fr; } }
  /* Cards */
  .card {
    background: #fff; border-radius: 10px;
    box-shadow: 0 2px 12px rgba(0,0,0,0.08);
    padding: 20px 24px; margin-bottom: 20px;
  }
  .card-title {
    font-size: 1rem; font-weight: 700; color: #1a1a2e;
    margin-bottom: 16px; padding-bottom: 10px;
    border-bottom: 2px solid #e8edf2;
    display: flex; align-items: center; gap: 8px;
  }
  .card-title .icon { font-size: 1.1rem; }
  /* Forms */
  .form-group { margin-bottom: 14px; }
  .form-group label { display: block; font-size: 0.82rem; font-weight: 600; color: #555; margin-bottom: 5px; }
  .form-group input, .form-group select {
    width: 100%; padding: 8px 12px; border: 1.5px solid #dde3ea;
    border-radius: 6px; font-size: 0.9rem; background: #fafbfc;
    transition: border-color 0.2s;
  }
  .form-group input:focus, .form-group select:focus {
    outline: none; border-color: #4fc3f7; background: #fff;
  }
  .form-row { display: grid; grid-template-columns: 1fr 1fr; gap: 12px; }
  @media (max-width: 500px) { .form-row { grid-template-columns: 1fr; } }
  /* Buttons */
  .btn {
    padding: 8px 20px; border: none; border-radius: 6px;
    font-size: 0.88rem; font-weight: 600; cursor: pointer;
    text-decoration: none; display: inline-block;
    transition: opacity 0.2s, transform 0.1s;
  }
  .btn:active { transform: scale(0.97); }
  .btn-primary { background: #0ea5e9; color: #fff; }
  .btn-primary:hover { background: #0284c7; }
  .btn-danger { background: #ef4444; color: #fff; }
  .btn-danger:hover { background: #dc2626; }
  .btn-warning { background: #f59e0b; color: #fff; }
  .btn-warning:hover { background: #d97706; }
  .btn-secondary { background: #64748b; color: #fff; }
  .btn-secondary:hover { background: #475569; }
  .btn-sm { padding: 5px 12px; font-size: 0.8rem; }
  /* Tables */
  .table-wrap { overflow-x: auto; }
  table { width: 100%; border-collapse: collapse; font-size: 0.87rem; }
  th {
    background: #1a1a2e; color: #a8d8ea;
    padding: 10px 14px; text-align: left; font-weight: 600;
  }
  td { padding: 9px 14px; border-bottom: 1px solid #eef0f3; }
  tr:last-child td { border-bottom: none; }
  tr:nth-child(even) td { background: #f8fafc; }
  tr:hover td { background: #eef6ff; }
  /* Alerts */
  .alert {
    padding: 12px 18px; border-radius: 8px; margin-bottom: 18px;
    font-size: 0.9rem; font-weight: 500;
  }
  .alert-success { background: #dcfce7; color: #166534; border-left: 4px solid #22c55e; }
  .alert-error   { background: #fee2e2; color: #991b1b; border-left: 4px solid #ef4444; }
  .alert-warning { background: #fef9c3; color: #92400e; border-left: 4px solid #f59e0b; }
  /* Stats */
  .stat-grid { display: grid; grid-template-columns: repeat(auto-fill, minmax(160px, 1fr)); gap: 12px; margin-bottom: 4px; }
  .stat-box {
    background: #f0f7ff; border-radius: 8px; padding: 14px 16px;
    border-left: 4px solid #0ea5e9;
  }
  .stat-box .label { font-size: 0.75rem; color: #64748b; font-weight: 600; text-transform: uppercase; }
  .stat-box .value { font-size: 1.2rem; font-weight: 700; color: #1a1a2e; margin-top: 4px; }
  .stat-box.green  { border-left-color: #22c55e; }
  .stat-box.orange { border-left-color: #f59e0b; }
  .stat-box.red    { border-left-color: #ef4444; }
  /* Badge */
  .badge {
    display: inline-block; padding: 2px 9px; border-radius: 99px;
    font-size: 0.75rem; font-weight: 700;
  }
  .badge-green  { background: #dcfce7; color: #166534; }
  .badge-red    { background: #fee2e2; color: #991b1b; }
  .badge-blue   { background: #dbeafe; color: #1e40af; }
  .badge-gray   { background: #f1f5f9; color: #475569; }
  /* Checkbox toggle */
  .toggle-row { display: flex; align-items: center; gap: 10px; margin-bottom: 12px; }
  .toggle-row label { font-size: 0.88rem; color: #555; margin: 0; }
  /* Section header */
  .section-header { font-size: 1.1rem; font-weight: 700; color: #1a1a2e; margin: 24px 0 12px; border-left: 4px solid #0ea5e9; padding-left: 10px; }
  /* Info list */
  .info-list { list-style: none; }
  .info-list li { display: flex; justify-content: space-between; padding: 7px 0; border-bottom: 1px solid #f0f2f5; font-size: 0.9rem; }
  .info-list li:last-child { border-bottom: none; }
  .info-list .key { color: #64748b; font-weight: 600; }
  .info-list .val { color: #1a1a2e; font-weight: 500; }
  /* Divider */
  hr.divider { border: none; border-top: 1px solid #e8edf2; margin: 18px 0; }
  /* Terminal link */
  .terminal-link {
    display: inline-flex; align-items: center; gap: 8px;
    background: #0f172a; color: #4ade80; padding: 10px 18px;
    border-radius: 8px; text-decoration: none; font-family: monospace;
    font-size: 0.9rem; font-weight: 600; margin-top: 8px;
    transition: background 0.2s;
  }
  .terminal-link:hover { background: #1e293b; }
  footer { text-align: center; color: #94a3b8; font-size: 0.78rem; padding: 24px; margin-top: 8px; }
</style>
</head>
STYLES
}

# ─── Nav Bar ──────────────────────────────────────────────────────────────────
print_nav() {
    local curpage="$1"
    local hostname
    hostname=$(uci_get "system.@system[0].hostname")
    [ -z "$hostname" ] && hostname=$(cat /proc/sys/kernel/hostname 2>/dev/null || echo "Router")

    echo "<body>"
    echo "<div class=\"topbar\">"
    echo "  <div class=\"brand\"><span>&#9632;</span> Router<span style='color:#4fc3f7'>Admin</span></div>"
    echo "  <div class=\"device-info\">Motorola Q11 &bull; OpenWrt &bull; $(html_escape "$hostname")</div>"
    echo "</div>"
    echo "<nav>"

    for item in "dashboard:&#9741; Dashboard" "wifi:&#9474; WiFi" "network:&#9742; Network" "dhcp:&#9632; DHCP" "system:&#9881; System"; do
        local pg="${item%%:*}"
        local label="${item#*:}"
        local cls=""
        [ "$pg" = "$curpage" ] && cls=" class=\"active\""
        echo "  <a href=\"?page=$pg\"$cls>$label</a>"
    done

    echo "</nav>"
    echo "<div class=\"container\">"
}

print_footer() {
    echo "</div>"
    echo "<footer>Router Admin Panel &bull; OpenWrt &bull; Motorola Q11</footer>"
    echo "</body></html>"
}

# ═══════════════════════════════════════════════════════════════════════════════
# PAGE: DASHBOARD
# ═══════════════════════════════════════════════════════════════════════════════
page_dashboard() {
    print_head "Dashboard"
    print_nav "dashboard"

    echo "<div class=\"section-header\">System Overview</div>"
    echo "<div class=\"card\">"
    echo "  <div class=\"card-title\"><span class=\"icon\">&#9741;</span> System Stats</div>"

    local uptime_raw mem_total mem_free mem_used loadavg fw_ver
    uptime_raw=$(cat /proc/uptime 2>/dev/null | awk '{print $1}' | awk -F. '{print $1}')
    local days hours mins
    days=$(( uptime_raw / 86400 ))
    hours=$(( (uptime_raw % 86400) / 3600 ))
    mins=$(( (uptime_raw % 3600) / 60 ))
    local uptime_str="${days}d ${hours}h ${mins}m"

    mem_total=$(awk '/MemTotal/ {print $2}' /proc/meminfo 2>/dev/null)
    mem_free=$(awk '/MemAvailable/ {print $2}' /proc/meminfo 2>/dev/null)
    [ -z "$mem_free" ] && mem_free=$(awk '/MemFree/ {print $2}' /proc/meminfo 2>/dev/null)
    mem_used=$(( (mem_total - mem_free) / 1024 ))
    mem_total_mb=$(( mem_total / 1024 ))

    loadavg=$(cat /proc/loadavg 2>/dev/null | awk '{print $1", "$2", "$3}')
    fw_ver=$(cat /etc/openwrt_release 2>/dev/null | grep DISTRIB_DESCRIPTION | cut -d= -f2 | tr -d "'" )
    [ -z "$fw_ver" ] && fw_ver="OpenWrt"
    local kernel
    kernel=$(uname -r 2>/dev/null)

    echo "  <div class=\"stat-grid\">"
    echo "    <div class=\"stat-box\"><div class=\"label\">Uptime</div><div class=\"value\">$uptime_str</div></div>"
    echo "    <div class=\"stat-box green\"><div class=\"label\">Memory Used</div><div class=\"value\">${mem_used} MB / ${mem_total_mb} MB</div></div>"
    echo "    <div class=\"stat-box orange\"><div class=\"label\">Load Average</div><div class=\"value\">$loadavg</div></div>"
    echo "    <div class=\"stat-box\"><div class=\"label\">Firmware</div><div class=\"value\" style=\"font-size:0.85rem\">$(html_escape "$fw_ver")</div></div>"
    echo "    <div class=\"stat-box\"><div class=\"label\">Kernel</div><div class=\"value\" style=\"font-size:0.9rem\">$kernel</div></div>"
    echo "  </div>"
    echo "</div>"

    # WiFi status
    echo "<div class=\"card\">"
    echo "  <div class=\"card-title\"><span class=\"icon\">&#9474;</span> WiFi Interfaces</div>"
    echo "  <div class=\"table-wrap\">"
    echo "  <table>"
    echo "    <tr><th>Interface</th><th>SSID</th><th>Band</th><th>Channel</th><th>Encryption</th><th>Status</th></tr>"

    for iface in default_wl0 default_wl1 guest5 guest2; do
        local ssid enc ch disabled band
        ssid=$(uci_get "wireless.${iface}.ssid")
        enc=$(uci_get "wireless.${iface}.encryption")
        ch=$(uci_get "wireless.${iface}.channel")
        disabled=$(uci_get "wireless.${iface}.disabled")
        [ -z "$ssid" ] && ssid="(not set)"
        [ -z "$enc"  ] && enc="none"
        [ -z "$ch"   ] && ch="auto"
        case "$iface" in
            default_wl0|guest5) band="2.4 GHz" ;;
            default_wl1|guest2) band="5 GHz" ;;
        esac
        local badge
        if [ "$disabled" = "1" ]; then
            badge="<span class=\"badge badge-red\">Disabled</span>"
        else
            badge="<span class=\"badge badge-green\">Active</span>"
        fi
        echo "    <tr><td><code>$iface</code></td><td>$(html_escape "$ssid")</td><td>$band</td><td>$ch</td><td>$(html_escape "$enc")</td><td>$badge</td></tr>"
    done

    echo "  </table>"
    echo "  </div>"
    echo "</div>"

    # DHCP Leases
    echo "<div class=\"card\">"
    echo "  <div class=\"card-title\"><span class=\"icon\">&#9632;</span> Current DHCP Leases</div>"
    echo "  <div class=\"table-wrap\">"
    echo "  <table>"
    echo "    <tr><th>Expires</th><th>MAC Address</th><th>IP Address</th><th>Hostname</th></tr>"

    if [ -f /tmp/dhcp.leases ]; then
        while read -r exp mac ip host rest; do
            local exp_str
            if [ "$exp" = "0" ]; then
                exp_str="Static"
            else
                local now
                now=$(date +%s 2>/dev/null || echo 0)
                local diff
                diff=$(( exp - now ))
                if [ "$diff" -le 0 ]; then
                    exp_str="Expired"
                else
                    exp_str="${diff}s"
                fi
            fi
            [ "$host" = "*" ] && host="(unknown)"
            echo "    <tr><td>$exp_str</td><td><code>$mac</code></td><td>$ip</td><td>$(html_escape "$host")</td></tr>"
        done < /tmp/dhcp.leases
    else
        echo "    <tr><td colspan=\"4\" style=\"text-align:center;color:#94a3b8\">No leases file found</td></tr>"
    fi

    echo "  </table>"
    echo "  </div>"
    echo "</div>"

    print_footer
}

# ═══════════════════════════════════════════════════════════════════════════════
# PAGE: WIFI
# ═══════════════════════════════════════════════════════════════════════════════

handle_wifi_save() {
    local net="$1"
    local ssid enc pass disabled ch

    ssid=$(post_param "${net}_ssid")
    enc=$(post_param "${net}_enc")
    pass=$(post_param "${net}_pass")
    disabled=$(post_param "${net}_disabled")
    ch=$(post_param "${net}_channel")

    if [ -z "$ssid" ]; then
        echo "SKIP"
        return
    fi

    uci set "wireless.${net}.ssid=$ssid"
    uci set "wireless.${net}.encryption=$enc"

    if [ -n "$pass" ]; then
        uci set "wireless.${net}.key=$pass"
    fi

    if [ -n "$ch" ]; then
        if [ "$ch" = "auto" ]; then
            uci set "wireless.${net}.channel=auto"
        else
            uci set "wireless.${net}.channel=$ch"
        fi
    fi

    if [ "$disabled" = "1" ]; then
        uci set "wireless.${net}.disabled=1"
    else
        uci set "wireless.${net}.disabled=0"
    fi
}

wifi_enc_select() {
    local name="$1"
    local current="$2"
    echo "<select name=\"$name\">"
    for opt in "none:No Encryption (Open)" "psk2+aes:WPA2-AES (Recommended)" "psk2:WPA2-TKIP" "psk-mixed:WPA/WPA2 Mixed"; do
        local val="${opt%%:*}"
        local lbl="${opt#*:}"
        local sel=""
        [ "$val" = "$current" ] && sel=" selected"
        echo "<option value=\"$val\"$sel>$lbl</option>"
    done
    echo "</select>"
}

wifi_24_channel_select() {
    local name="$1"
    local current="$2"
    echo "<select name=\"$name\">"
    local sel=""
    [ "$current" = "auto" ] || [ -z "$current" ] && sel=" selected"
    echo "<option value=\"auto\"$sel>Auto</option>"
    local i=1
    while [ "$i" -le 11 ]; do
        sel=""
        [ "$current" = "$i" ] && sel=" selected"
        echo "<option value=\"$i\"$sel>Channel $i</option>"
        i=$(( i + 1 ))
    done
    echo "</select>"
}

wifi_5_channel_select() {
    local name="$1"
    local current="$2"
    echo "<select name=\"$name\">"
    local sel=""
    [ "$current" = "auto" ] || [ -z "$current" ] && sel=" selected"
    echo "<option value=\"auto\"$sel>Auto</option>"
    for ch in 36 40 44 48 52 56 60 64 100 104 108 112 116 120 124 128 132 136 140 149 153 157 161 165; do
        sel=""
        [ "$current" = "$ch" ] && sel=" selected"
        echo "<option value=\"$ch\"$sel>Channel $ch</option>"
    done
    echo "</select>"
}

print_wifi_card() {
    local iface="$1"
    local title="$2"
    local band="$3"   # 24 or 5

    local ssid enc ch disabled
    ssid=$(uci_get "wireless.${iface}.ssid")
    enc=$(uci_get "wireless.${iface}.encryption")
    ch=$(uci_get "wireless.${iface}.channel")
    disabled=$(uci_get "wireless.${iface}.disabled")
    [ -z "$enc" ] && enc="psk2+aes"
    [ -z "$ch" ] && ch="auto"

    echo "<div class=\"card\">"
    echo "  <div class=\"card-title\"><span class=\"icon\">&#9474;</span> $title</div>"
    echo "  <div class=\"form-group\">"
    echo "    <label>SSID</label>"
    echo "    <input type=\"text\" name=\"${iface}_ssid\" value=\"$(html_escape "$ssid")\" placeholder=\"Network Name\">"
    echo "  </div>"
    echo "  <div class=\"form-group\">"
    echo "    <label>Password (leave blank to keep current)</label>"
    echo "    <input type=\"password\" name=\"${iface}_pass\" placeholder=\"Enter new password\">"
    echo "  </div>"
    echo "  <div class=\"form-row\">"
    echo "    <div class=\"form-group\">"
    echo "      <label>Encryption</label>"
    wifi_enc_select "${iface}_enc" "$enc"
    echo "    </div>"
    echo "    <div class=\"form-group\">"
    echo "      <label>Channel</label>"
    if [ "$band" = "5" ]; then
        wifi_5_channel_select "${iface}_channel" "$ch"
    else
        wifi_24_channel_select "${iface}_channel" "$ch"
    fi
    echo "    </div>"
    echo "  </div>"
    echo "  <div class=\"toggle-row\">"
    local chk=""
    [ "$disabled" = "1" ] && chk=" checked"
    echo "    <input type=\"checkbox\" name=\"${iface}_disabled\" value=\"1\" id=\"dis_${iface}\"$chk>"
    echo "    <label for=\"dis_${iface}\">Disable this radio</label>"
    echo "  </div>"
    echo "</div>"
}

page_wifi() {
    local msg=""
    local msgtype=""

    if [ "$REQUEST_METHOD" = "POST" ]; then
        local action
        action=$(post_param "action")

        if [ "$action" = "save_wifi" ]; then
            handle_wifi_save "default_wl0"
            handle_wifi_save "default_wl1"
            handle_wifi_save "guest5"
            handle_wifi_save "guest2"
            uci commit wireless 2>/dev/null
            wifi reload >/dev/null 2>&1 &
            msg="WiFi settings saved and reload initiated."
            msgtype="success"

        elif [ "$action" = "set_repeater" ]; then
            local up_ssid up_pass up_enc eth0_bridge
            up_ssid=$(post_param "repeater_ssid")
            up_pass=$(post_param "repeater_pass")
            up_enc=$(post_param "repeater_enc")
            eth0_bridge=$(post_param "eth0_bridge")
            [ -z "$up_enc" ] && up_enc="psk2+aes"

            if [ -z "$up_ssid" ]; then
                msg="Upstream SSID cannot be empty."
                msgtype="error"
            else
                # --- Wireless: create dedicated STA iface on wl1, disable wl1 AP ---
                uci set "wireless.wl1_uplink=wifi-iface"
                uci set "wireless.wl1_uplink.device=wl1"
                uci set "wireless.wl1_uplink.mode=sta"
                uci set "wireless.wl1_uplink.ssid=$up_ssid"
                uci set "wireless.wl1_uplink.encryption=$up_enc"
                [ -n "$up_pass" ] && uci set "wireless.wl1_uplink.key=$up_pass"
                uci set "wireless.wl1_uplink.network=wwan"
                # Disable the wl1 AP to free the radio for STA use
                uci set "wireless.default_wl1.disabled=1"

                # --- Network: wwan DHCP interface on wl1 ---
                uci set "network.wwan=interface"
                uci set "network.wwan.proto=dhcp"
                uci set "network.wwan.ifname=wl1"

                # --- eth0 bridge: add WAN port to br-lan so wired clients work ---
                if [ "$eth0_bridge" = "1" ]; then
                    uci set "network.lan.ifname=eth0 eth1 eth2 eth3 eth4"
                    uci set "network.wan.proto=none"
                    uci set "network.wan.ifname="
                fi

                # --- Firewall: add wwan zone with masquerade ---
                # Remove existing wwan zone if present
                local i=0
                while uci get "firewall.@zone[$i]" >/dev/null 2>&1; do
                    local zname
                    zname=$(uci get "firewall.@zone[$i].name" 2>/dev/null)
                    if [ "$zname" = "wwan" ]; then
                        uci delete "firewall.@zone[$i]" 2>/dev/null
                        break
                    fi
                    i=$((i+1))
                done
                local wwan_zone
                wwan_zone=$(uci add firewall zone)
                uci set "firewall.${wwan_zone}.name=wwan"
                uci set "firewall.${wwan_zone}.network=wwan"
                uci set "firewall.${wwan_zone}.input=REJECT"
                uci set "firewall.${wwan_zone}.output=ACCEPT"
                uci set "firewall.${wwan_zone}.forward=REJECT"
                uci set "firewall.${wwan_zone}.masq=1"
                uci set "firewall.${wwan_zone}.mtu_fix=1"

                # Add lan->wwan forwarding if not already present
                local fwd_exists=0
                local j=0
                while uci get "firewall.@forwarding[$j]" >/dev/null 2>&1; do
                    local fsrc fdst
                    fsrc=$(uci get "firewall.@forwarding[$j].src" 2>/dev/null)
                    fdst=$(uci get "firewall.@forwarding[$j].dest" 2>/dev/null)
                    [ "$fsrc" = "lan" ] && [ "$fdst" = "wwan" ] && fwd_exists=1
                    j=$((j+1))
                done
                if [ "$fwd_exists" = "0" ]; then
                    local fwd
                    fwd=$(uci add firewall forwarding)
                    uci set "firewall.${fwd}.src=lan"
                    uci set "firewall.${fwd}.dest=wwan"
                fi

                uci commit wireless 2>/dev/null
                uci commit network 2>/dev/null
                uci commit firewall 2>/dev/null
                wifi reload >/dev/null 2>&1 &
                /etc/init.d/network restart >/dev/null 2>&1 &
                /etc/init.d/firewall restart >/dev/null 2>&1 &
                local eth0_note=""
                [ "$eth0_bridge" = "1" ] && eth0_note=" WAN port (eth0) added to LAN bridge."
                msg="Repeater mode enabled. Connecting to: <strong>$(html_escape "$up_ssid")</strong>.$eth0_note Allow 15-20s for WiFi association and DHCP."
                msgtype="success"
            fi

        elif [ "$action" = "disable_repeater" ]; then
            # Remove uplink iface, restore wl1 AP
            uci delete "wireless.wl1_uplink" 2>/dev/null
            uci delete "wireless.default_wl1.disabled" 2>/dev/null
            # Restore wwan network
            uci delete "network.wwan" 2>/dev/null
            # Restore eth0 as WAN
            uci set "network.lan.ifname=eth1 eth2 eth3 eth4"
            uci set "network.wan.proto=dhcp"
            uci set "network.wan.ifname=eth0"
            # Remove wwan firewall zone and forwarding
            local i=0
            while uci get "firewall.@zone[$i]" >/dev/null 2>&1; do
                local zname
                zname=$(uci get "firewall.@zone[$i].name" 2>/dev/null)
                if [ "$zname" = "wwan" ]; then
                    uci delete "firewall.@zone[$i]" 2>/dev/null
                    break
                fi
                i=$((i+1))
            done
            local j=0
            while uci get "firewall.@forwarding[$j]" >/dev/null 2>&1; do
                local fsrc fdst
                fsrc=$(uci get "firewall.@forwarding[$j].src" 2>/dev/null)
                fdst=$(uci get "firewall.@forwarding[$j].dest" 2>/dev/null)
                if [ "$fsrc" = "lan" ] && [ "$fdst" = "wwan" ]; then
                    uci delete "firewall.@forwarding[$j]" 2>/dev/null
                    break
                fi
                j=$((j+1))
            done
            uci commit wireless 2>/dev/null
            uci commit network 2>/dev/null
            uci commit firewall 2>/dev/null
            wifi reload >/dev/null 2>&1 &
            /etc/init.d/network restart >/dev/null 2>&1 &
            /etc/init.d/firewall restart >/dev/null 2>&1 &
            msg="Repeater mode disabled. 5GHz AP and WAN port restored. Allow 10s."
            msgtype="success"
        fi
    fi

    print_head "WiFi Settings"
    print_nav "wifi"

    [ "$msgtype" = "success" ] && alert_success "$msg"
    [ "$msgtype" = "error"   ] && alert_error "$msg"
    [ "$msgtype" = "warning" ] && alert_warning "$msg"

    echo "<form method=\"POST\" action=\"?page=wifi\">"
    echo "<input type=\"hidden\" name=\"action\" value=\"save_wifi\">"
    echo "<div class=\"section-header\">Main Radios</div>"
    echo "<div class=\"grid-2\">"
    print_wifi_card "default_wl0" "2.4 GHz Main (wl0)" "24"
    print_wifi_card "default_wl1" "5 GHz Main (wl1)" "5"
    echo "</div>"
    echo "<div class=\"section-header\">Guest Networks</div>"
    echo "<div class=\"grid-2\">"
    print_wifi_card "guest5" "Guest 2.4 GHz" "24"
    print_wifi_card "guest2" "Guest 5 GHz" "5"
    echo "</div>"
    echo "<div style=\"margin-bottom:20px\">"
    echo "  <button type=\"submit\" class=\"btn btn-primary\">&#10003; Save WiFi Settings</button>"
    echo "</div>"
    echo "</form>"

    # Repeater card
    local repeater_active=0
    uci get "wireless.wl1_uplink" >/dev/null 2>&1 && repeater_active=1
    local eth0_in_lan
    eth0_in_lan=$(uci_get "network.lan.ifname")
    local eth0_bridged=0
    echo "$eth0_in_lan" | grep -q "eth0" && eth0_bridged=1

    echo "<div class=\"section-header\">Repeater / Uplink Mode</div>"
    echo "<div class=\"card\">"
    echo "  <div class=\"card-title\"><span class=\"icon\">&#8635;</span> WiFi Uplink (5GHz STA + NAT)</div>"
    echo "  <p style=\"font-size:0.88rem;color:#64748b;margin-bottom:14px\">"
    echo "    Connects 5GHz radio (wl1) to an upstream router as a WiFi client. Your devices"
    echo "    (on 2.4GHz + WAN port if bridged) get internet via NAT. 2.4GHz AP stays active."
    echo "  </p>"

    if [ "$repeater_active" = "1" ]; then
        local up_ssid up_ip
        up_ssid=$(uci_get "wireless.wl1_uplink.ssid")
        up_ip=$(ip addr show wl1 2>/dev/null | grep 'inet ' | awk '{print $2}')
        alert_warning "Repeater ACTIVE — upstream: <strong>$(html_escape "$up_ssid")</strong> | WAN IP: <strong>${up_ip:-waiting for DHCP...}</strong>"
        [ "$eth0_bridged" = "1" ] && echo "  <p style=\"font-size:0.82rem;color:#2563eb;margin-bottom:12px\">&#10003; WAN port (eth0) is bridged to LAN — wired devices on WAN port get internet.</p>"
        echo "  <form method=\"POST\" action=\"?page=wifi\">"
        echo "  <input type=\"hidden\" name=\"action\" value=\"disable_repeater\">"
        echo "  <button type=\"submit\" class=\"btn btn-danger\" onclick=\"return confirm('Disable repeater and restore 5GHz AP + WAN port?')\">&#10005; Disable Repeater &amp; Restore</button>"
        echo "  </form>"
    else
        echo "  <form method=\"POST\" action=\"?page=wifi\">"
        echo "  <input type=\"hidden\" name=\"action\" value=\"set_repeater\">"
        echo "  <div class=\"form-row\">"
        echo "    <div class=\"form-group\">"
        echo "      <label>Upstream SSID (exact, case-sensitive)</label>"
        echo "      <input type=\"text\" name=\"repeater_ssid\" placeholder=\"MyUpstreamRouter\" required>"
        echo "    </div>"
        echo "    <div class=\"form-group\">"
        echo "      <label>Upstream WiFi Password</label>"
        echo "      <input type=\"password\" name=\"repeater_pass\" placeholder=\"upstream password\">"
        echo "    </div>"
        echo "  </div>"
        echo "  <div class=\"form-row\">"
        echo "    <div class=\"form-group\">"
        echo "      <label>Upstream Encryption</label>"
        echo "      <select name=\"repeater_enc\">"
        echo "        <option value=\"psk2+aes\">WPA2 AES (recommended)</option>"
        echo "        <option value=\"psk2\">WPA2</option>"
        echo "        <option value=\"psk-mixed\">WPA/WPA2 Mixed</option>"
        echo "        <option value=\"none\">None (open)</option>"
        echo "      </select>"
        echo "    </div>"
        echo "    <div class=\"form-group\">"
        echo "      <label style=\"display:flex;align-items:center;gap:8px;margin-top:24px\">"
        echo "        <input type=\"checkbox\" name=\"eth0_bridge\" value=\"1\" checked>"
        echo "        Bridge WAN port (eth0) to LAN — plug wired device into WAN port for internet"
        echo "      </label>"
        echo "    </div>"
        echo "  </div>"
        echo "  <p style=\"font-size:0.82rem;color:#9ca3af;margin-bottom:12px\">"
        echo "    Note: 5GHz AP will be disabled while repeater is active. 2.4GHz AP stays on."
        echo "    After saving, wait 15-20s for WiFi association."
        echo "  </p>"
        echo "  <button type=\"submit\" class=\"btn btn-warning\">&#8635; Enable Repeater + Bridge</button>"
        echo "  </form>"
    fi

    echo "</div>"

    # --- WET Bridge card ---
    local wet_status
    wet_status=$(/usr/sbin/wet_bridge.sh status 2>/dev/null)
    local wet_active
    wet_active=$(echo "$wet_status" | grep "^ACTIVE=" | cut -d= -f2)

    if [ "$REQUEST_METHOD" = "POST" ]; then
        local wact
        wact=$(post_param "action")
        if [ "$wact" = "set_wetbridge" ]; then
            local wb_ssid wb_pass wb_enc
            wb_ssid=$(post_param "wb_ssid")
            wb_pass=$(post_param "wb_pass")
            wb_enc=$(post_param "wb_enc")
            [ -z "$wb_enc" ] && wb_enc="psk2+aes"
            if [ -z "$wb_ssid" ]; then
                alert_error "SSID is required."
            else
                /usr/sbin/wet_bridge.sh start "$wb_ssid" "$wb_pass" "$wb_enc" >/dev/null 2>&1 &
                alert_success "WET bridge starting — connecting to <strong>$(html_escape "$wb_ssid")</strong>. Wait 15-20s then check status."
                wet_active=1
            fi
        elif [ "$wact" = "disable_wetbridge" ]; then
            /usr/sbin/wet_bridge.sh stop >/dev/null 2>&1
            alert_success "WET bridge stopped. 5GHz AP restored."
            wet_active=0
        fi
    fi

    echo "<div class=\"section-header\">Transparent L2 Bridge (No NAT)</div>"
    echo "<div class=\"card\">"
    echo "  <div class=\"card-title\"><span class=\"icon\">&#9135;</span> WET Bridge — 5GHz WiFi → WAN Port (same subnet, no NAT)</div>"
    echo "  <p style=\"font-size:0.88rem;color:#64748b;margin-bottom:14px\">"
    echo "    Connects wl1 (5GHz) to upstream in <strong>WET mode</strong> (Broadcom transparent bridge)."
    echo "    eth0 (WAN port) is bridged with wl1 at Layer 2. Devices on the WAN port get IPs"
    echo "    <strong>directly from the upstream router</strong> — same VLAN, no NAT, fully transparent."
    echo "    Q11 management stays at 10.10.60.210 via 2.4GHz + LAN ports."
    echo "  </p>"

    if [ "$wet_active" = "1" ]; then
        local wb_ssid wb_state
        wb_ssid=$(echo "$wet_status" | grep "^SSID=" | cut -d= -f2)
        wb_state=$(echo "$wet_status" | grep "^WPA_STATE=" | cut -d= -f2)
        local state_color="#f57c00"
        [ "$wb_state" = "COMPLETED" ] && state_color="#16a34a"
        echo "  <p style=\"margin-bottom:10px\">"
        echo "    <span style=\"background:#ecfdf5;color:#16a34a;padding:3px 10px;border-radius:10px;font-size:13px;font-weight:600\">&#9679; ACTIVE</span>"
        echo "    &nbsp; Upstream: <strong>$(html_escape "$wb_ssid")</strong>"
        echo "    &nbsp; WiFi: <span style=\"color:$state_color;font-weight:600\">${wb_state:-checking...}</span>"
        echo "  </p>"
        echo "  <form method=\"POST\" action=\"?page=wifi\">"
        echo "    <input type=\"hidden\" name=\"action\" value=\"disable_wetbridge\">"
        echo "    <button type=\"submit\" class=\"btn btn-danger\" onclick=\"return confirm('Stop WET bridge and restore 5GHz AP?')\">&#9632; Stop WET Bridge</button>"
        echo "  </form>"
    else
        echo "  <form method=\"POST\" action=\"?page=wifi\">"
        echo "  <input type=\"hidden\" name=\"action\" value=\"set_wetbridge\">"
        echo "  <div class=\"form-row\">"
        echo "    <div class=\"form-group\">"
        echo "      <label>Upstream SSID (exact, case-sensitive)</label>"
        echo "      <input type=\"text\" name=\"wb_ssid\" placeholder=\"MyRouter_5G\" required>"
        echo "    </div>"
        echo "    <div class=\"form-group\">"
        echo "      <label>Upstream Password</label>"
        echo "      <input type=\"password\" name=\"wb_pass\" placeholder=\"upstream wifi password\">"
        echo "    </div>"
        echo "  </div>"
        echo "  <div class=\"form-group\" style=\"max-width:280px\">"
        echo "    <label>Upstream Encryption</label>"
        echo "    <select name=\"wb_enc\">"
        echo "      <option value=\"psk2+aes\">WPA2 AES (recommended)</option>"
        echo "      <option value=\"psk2\">WPA2</option>"
        echo "      <option value=\"psk-mixed\">WPA/WPA2 Mixed</option>"
        echo "      <option value=\"none\">None (open)</option>"
        echo "    </select>"
        echo "  </div>"
        echo "  <p style=\"font-size:0.82rem;color:#9ca3af;margin-bottom:12px\">"
        echo "    5GHz AP (wl1) will be disabled. 2.4GHz AP (wl0) and LAN ports 1-4 remain for Q11 management."
        echo "  </p>"
        echo "  <button type=\"submit\" class=\"btn btn-primary\">&#9135; Start WET Bridge</button>"
        echo "  </form>"
    fi
    echo "</div>"

    print_footer
}

# ═══════════════════════════════════════════════════════════════════════════════
# PAGE: NETWORK
# ═══════════════════════════════════════════════════════════════════════════════
page_network() {
    local msg=""
    local msgtype=""

    if [ "$REQUEST_METHOD" = "POST" ]; then
        local action
        action=$(post_param "action")

        if [ "$action" = "save_lan" ]; then
            local ip mask
            ip=$(post_param "lan_ip")
            mask=$(post_param "lan_mask")
            if [ -z "$ip" ] || [ -z "$mask" ]; then
                msg="IP and netmask are required."
                msgtype="error"
            else
                uci set "network.lan.ipaddr=$ip"
                uci set "network.lan.netmask=$mask"
                uci commit network 2>/dev/null
                /etc/init.d/network restart >/dev/null 2>&1 &
                msg="LAN settings saved. Network restarting &ndash; you may need to reconnect."
                msgtype="success"
            fi

        elif [ "$action" = "save_wan" ]; then
            local proto
            proto=$(post_param "wan_proto")
            uci set "network.wan.proto=$proto"

            if [ "$proto" = "static" ]; then
                local wan_ip wan_mask wan_gw
                wan_ip=$(post_param "wan_ip")
                wan_mask=$(post_param "wan_mask")
                wan_gw=$(post_param "wan_gw")
                [ -n "$wan_ip"   ] && uci set "network.wan.ipaddr=$wan_ip"
                [ -n "$wan_mask" ] && uci set "network.wan.netmask=$wan_mask"
                [ -n "$wan_gw"   ] && uci set "network.wan.gateway=$wan_gw"
            elif [ "$proto" = "pppoe" ]; then
                local ppp_user ppp_pass
                ppp_user=$(post_param "wan_pppoe_user")
                ppp_pass=$(post_param "wan_pppoe_pass")
                [ -n "$ppp_user" ] && uci set "network.wan.username=$ppp_user"
                [ -n "$ppp_pass" ] && uci set "network.wan.password=$ppp_pass"
            fi

            uci commit network 2>/dev/null
            /etc/init.d/network restart >/dev/null 2>&1 &
            msg="WAN settings saved. Network restarting."
            msgtype="success"
        fi
    fi

    print_head "Network Settings"
    print_nav "network"

    [ "$msgtype" = "success" ] && alert_success "$msg"
    [ "$msgtype" = "error"   ] && alert_error "$msg"

    local lan_ip lan_mask wan_proto
    lan_ip=$(uci_get "network.lan.ipaddr")
    lan_mask=$(uci_get "network.lan.netmask")
    wan_proto=$(uci_get "network.wan.proto")
    [ -z "$lan_ip"   ] && lan_ip="192.168.1.1"
    [ -z "$lan_mask" ] && lan_mask="255.255.255.0"
    [ -z "$wan_proto" ] && wan_proto="dhcp"

    echo "<div class=\"grid-2\">"

    # LAN Card
    echo "<div class=\"card\">"
    echo "  <div class=\"card-title\"><span class=\"icon\">&#9632;</span> LAN Settings</div>"
    alert_warning "Changing the LAN IP will disconnect you. Reconnect at the new address."
    echo "  <form method=\"POST\" action=\"?page=network\">"
    echo "  <input type=\"hidden\" name=\"action\" value=\"save_lan\">"
    echo "  <div class=\"form-group\">"
    echo "    <label>LAN IP Address</label>"
    echo "    <input type=\"text\" name=\"lan_ip\" value=\"$(html_escape "$lan_ip")\" placeholder=\"192.168.1.1\">"
    echo "  </div>"
    echo "  <div class=\"form-group\">"
    echo "    <label>Subnet Mask</label>"
    echo "    <select name=\"lan_mask\">"
    for nm in "255.255.255.0:/24 (default)" "255.255.0.0:/16" "255.0.0.0:/8"; do
        local val="${nm%%:*}"
        local lbl="${nm#*:}"
        local sel=""
        [ "$val" = "$lan_mask" ] && sel=" selected"
        echo "      <option value=\"$val\"$sel>$lbl</option>"
    done
    echo "    </select>"
    echo "  </div>"
    echo "  <button type=\"submit\" class=\"btn btn-primary\">Save LAN</button>"
    echo "  </form>"
    echo "</div>"

    # WAN Card
    local wan_ip wan_mask wan_gw wan_pppoe_user
    wan_ip=$(uci_get "network.wan.ipaddr")
    wan_mask=$(uci_get "network.wan.netmask")
    wan_gw=$(uci_get "network.wan.gateway")
    wan_pppoe_user=$(uci_get "network.wan.username")

    echo "<div class=\"card\">"
    echo "  <div class=\"card-title\"><span class=\"icon\">&#9742;</span> WAN Settings</div>"
    echo "  <form method=\"POST\" action=\"?page=network\">"
    echo "  <input type=\"hidden\" name=\"action\" value=\"save_wan\">"
    echo "  <div class=\"form-group\">"
    echo "    <label>WAN Protocol</label>"
    echo "    <select name=\"wan_proto\" id=\"wan_proto\" onchange=\"showWanFields()\">"
    for opt in "dhcp:DHCP (auto)" "static:Static IP" "pppoe:PPPoE (DSL)"; do
        local val="${opt%%:*}"
        local lbl="${opt#*:}"
        local sel=""
        [ "$val" = "$wan_proto" ] && sel=" selected"
        echo "      <option value=\"$val\"$sel>$lbl</option>"
    done
    echo "    </select>"
    echo "  </div>"

    echo "  <div id=\"wan_static_fields\">"
    echo "    <div class=\"form-group\"><label>IP Address</label><input type=\"text\" name=\"wan_ip\" value=\"$(html_escape "$wan_ip")\" placeholder=\"x.x.x.x\"></div>"
    echo "    <div class=\"form-group\"><label>Netmask</label><input type=\"text\" name=\"wan_mask\" value=\"$(html_escape "$wan_mask")\" placeholder=\"255.255.255.0\"></div>"
    echo "    <div class=\"form-group\"><label>Gateway</label><input type=\"text\" name=\"wan_gw\" value=\"$(html_escape "$wan_gw")\" placeholder=\"x.x.x.x\"></div>"
    echo "  </div>"

    echo "  <div id=\"wan_pppoe_fields\">"
    echo "    <div class=\"form-group\"><label>PPPoE Username</label><input type=\"text\" name=\"wan_pppoe_user\" value=\"$(html_escape "$wan_pppoe_user")\"></div>"
    echo "    <div class=\"form-group\"><label>PPPoE Password</label><input type=\"password\" name=\"wan_pppoe_pass\" placeholder=\"PPPoE password\"></div>"
    echo "  </div>"

    echo "  <button type=\"submit\" class=\"btn btn-primary\">Save WAN</button>"
    echo "  </form>"
    echo "  <script>"
    echo "  function showWanFields() {"
    echo "    var p = document.getElementById('wan_proto').value;"
    echo "    document.getElementById('wan_static_fields').style.display = (p==='static') ? '' : 'none';"
    echo "    document.getElementById('wan_pppoe_fields').style.display  = (p==='pppoe')  ? '' : 'none';"
    echo "  }"
    echo "  showWanFields();"
    echo "  </script>"
    echo "</div>"

    echo "</div>"
    print_footer
}

# ═══════════════════════════════════════════════════════════════════════════════
# PAGE: DHCP
# ═══════════════════════════════════════════════════════════════════════════════
page_dhcp() {
    local msg=""
    local msgtype=""

    if [ "$REQUEST_METHOD" = "POST" ]; then
        local action
        action=$(post_param "action")

        if [ "$action" = "save_pool" ]; then
            local start limit ltime
            start=$(post_param "dhcp_start")
            limit=$(post_param "dhcp_limit")
            ltime=$(post_param "dhcp_ltime")
            [ -n "$start" ] && uci set "dhcp.lan.start=$start"
            [ -n "$limit" ] && uci set "dhcp.lan.limit=$limit"
            if [ -n "$ltime" ]; then
                uci set "dhcp.lan.leasetime=${ltime}h"
            fi
            uci commit dhcp 2>/dev/null
            /etc/init.d/dnsmasq restart >/dev/null 2>&1 &
            msg="DHCP pool settings saved."
            msgtype="success"

        elif [ "$action" = "add_static" ]; then
            local smac sip shost
            smac=$(post_param "static_mac")
            sip=$(post_param "static_ip")
            shost=$(post_param "static_host")
            if [ -z "$smac" ] || [ -z "$sip" ]; then
                msg="MAC and IP are required for static reservation."
                msgtype="error"
            else
                uci add dhcp host >/dev/null 2>&1
                local idx
                idx=$(uci show dhcp | grep "=host" | wc -l)
                idx=$(( idx - 1 ))
                uci set "dhcp.@host[$idx].mac=$smac"
                uci set "dhcp.@host[$idx].ip=$sip"
                [ -n "$shost" ] && uci set "dhcp.@host[$idx].name=$shost"
                uci commit dhcp 2>/dev/null
                /etc/init.d/dnsmasq restart >/dev/null 2>&1 &
                msg="Static reservation added for $smac &rarr; $sip"
                msgtype="success"
            fi

        elif [ "$action" = "del_static" ]; then
            local didx
            didx=$(post_param "del_idx")
            if [ -n "$didx" ]; then
                uci delete "dhcp.@host[$didx]" 2>/dev/null
                uci commit dhcp 2>/dev/null
                /etc/init.d/dnsmasq restart >/dev/null 2>&1 &
                msg="Static reservation deleted."
                msgtype="success"
            fi
        fi
    fi

    print_head "DHCP Settings"
    print_nav "dhcp"

    [ "$msgtype" = "success" ] && alert_success "$msg"
    [ "$msgtype" = "error"   ] && alert_error "$msg"

    local dstart dlimit dltime
    dstart=$(uci_get "dhcp.lan.start")
    dlimit=$(uci_get "dhcp.lan.limit")
    dltime=$(uci_get "dhcp.lan.leasetime")
    [ -z "$dstart" ] && dstart="100"
    [ -z "$dlimit" ] && dlimit="150"
    dltime="${dltime%h}"
    [ -z "$dltime" ] && dltime="12"

    echo "<div class=\"grid-2\">"

    # Pool Settings
    echo "<div class=\"card\">"
    echo "  <div class=\"card-title\"><span class=\"icon\">&#9632;</span> DHCP Pool Settings</div>"
    echo "  <form method=\"POST\" action=\"?page=dhcp\">"
    echo "  <input type=\"hidden\" name=\"action\" value=\"save_pool\">"
    echo "  <div class=\"form-group\">"
    echo "    <label>Start Offset (first address = LAN IP + offset)</label>"
    echo "    <input type=\"number\" name=\"dhcp_start\" value=\"$(html_escape "$dstart")\" min=\"1\" max=\"254\">"
    echo "  </div>"
    echo "  <div class=\"form-group\">"
    echo "    <label>Pool Limit (max leases)</label>"
    echo "    <input type=\"number\" name=\"dhcp_limit\" value=\"$(html_escape "$dlimit")\" min=\"1\" max=\"253\">"
    echo "  </div>"
    echo "  <div class=\"form-group\">"
    echo "    <label>Lease Time (hours)</label>"
    echo "    <input type=\"number\" name=\"dhcp_ltime\" value=\"$(html_escape "$dltime")\" min=\"1\" max=\"720\">"
    echo "  </div>"
    echo "  <button type=\"submit\" class=\"btn btn-primary\">Save Pool Settings</button>"
    echo "  </form>"
    echo "</div>"

    # Add Static Reservation
    echo "<div class=\"card\">"
    echo "  <div class=\"card-title\"><span class=\"icon\">&#9632;</span> Add Static Reservation</div>"
    echo "  <form method=\"POST\" action=\"?page=dhcp\">"
    echo "  <input type=\"hidden\" name=\"action\" value=\"add_static\">"
    echo "  <div class=\"form-group\">"
    echo "    <label>MAC Address</label>"
    echo "    <input type=\"text\" name=\"static_mac\" placeholder=\"aa:bb:cc:dd:ee:ff\">"
    echo "  </div>"
    echo "  <div class=\"form-group\">"
    echo "    <label>IP Address</label>"
    echo "    <input type=\"text\" name=\"static_ip\" placeholder=\"192.168.1.x\">"
    echo "  </div>"
    echo "  <div class=\"form-group\">"
    echo "    <label>Hostname (optional)</label>"
    echo "    <input type=\"text\" name=\"static_host\" placeholder=\"my-device\">"
    echo "  </div>"
    echo "  <button type=\"submit\" class=\"btn btn-primary\">Add Reservation</button>"
    echo "  </form>"
    echo "</div>"

    echo "</div>"

    # Static reservations list
    echo "<div class=\"card\">"
    echo "  <div class=\"card-title\"><span class=\"icon\">&#9632;</span> Static Reservations</div>"
    echo "  <div class=\"table-wrap\">"
    echo "  <table>"
    echo "    <tr><th>#</th><th>MAC Address</th><th>IP Address</th><th>Hostname</th><th>Action</th></tr>"

    local idx=0
    local found=0
    while true; do
        local hmac hip hname
        hmac=$(uci_get "dhcp.@host[$idx].mac")
        [ -z "$hmac" ] && break
        found=1
        hip=$(uci_get "dhcp.@host[$idx].ip")
        hname=$(uci_get "dhcp.@host[$idx].name")
        [ -z "$hname" ] && hname="(none)"
        echo "    <tr>"
        echo "      <td>$idx</td>"
        echo "      <td><code>$(html_escape "$hmac")</code></td>"
        echo "      <td>$(html_escape "$hip")</td>"
        echo "      <td>$(html_escape "$hname")</td>"
        echo "      <td>"
        echo "        <form method=\"POST\" action=\"?page=dhcp\" style=\"display:inline\">"
        echo "          <input type=\"hidden\" name=\"action\" value=\"del_static\">"
        echo "          <input type=\"hidden\" name=\"del_idx\" value=\"$idx\">"
        echo "          <button type=\"submit\" class=\"btn btn-danger btn-sm\" onclick=\"return confirm('Delete?')\">Delete</button>"
        echo "        </form>"
        echo "      </td>"
        echo "    </tr>"
        idx=$(( idx + 1 ))
    done

    [ "$found" = "0" ] && echo "    <tr><td colspan=\"5\" style=\"text-align:center;color:#94a3b8\">No static reservations configured</td></tr>"

    echo "  </table>"
    echo "  </div>"
    echo "</div>"

    # Current Leases
    echo "<div class=\"card\">"
    echo "  <div class=\"card-title\"><span class=\"icon\">&#9632;</span> Active DHCP Leases</div>"
    echo "  <div class=\"table-wrap\">"
    echo "  <table>"
    echo "    <tr><th>Expiry (epoch)</th><th>MAC</th><th>IP</th><th>Hostname</th><th>Client ID</th></tr>"

    if [ -f /tmp/dhcp.leases ]; then
        while read -r exp mac ip host cid; do
            [ "$host" = "*" ] && host="(unknown)"
            [ "$cid"  = "*" ] && cid="(none)"
            echo "    <tr><td>$exp</td><td><code>$mac</code></td><td>$ip</td><td>$(html_escape "$host")</td><td>$(html_escape "$cid")</td></tr>"
        done < /tmp/dhcp.leases
    else
        echo "    <tr><td colspan=\"5\" style=\"text-align:center;color:#94a3b8\">/tmp/dhcp.leases not found</td></tr>"
    fi

    echo "  </table>"
    echo "  </div>"
    echo "</div>"

    print_footer
}

# ═══════════════════════════════════════════════════════════════════════════════
# PAGE: SYSTEM
# ═══════════════════════════════════════════════════════════════════════════════
page_system() {
    local msg=""
    local msgtype=""

    if [ "$REQUEST_METHOD" = "POST" ]; then
        local action
        action=$(post_param "action")

        if [ "$action" = "reboot" ]; then
            reboot >/dev/null 2>&1 &
            msg="Reboot initiated. The router will restart in a few seconds."
            msgtype="warning"

        elif [ "$action" = "shutdown" ]; then
            poweroff >/dev/null 2>&1 &
            msg="Shutdown initiated. The router is powering off."
            msgtype="warning"

        elif [ "$action" = "save_hostname" ]; then
            local hn
            hn=$(post_param "hostname")
            if [ -z "$hn" ]; then
                msg="Hostname cannot be empty."
                msgtype="error"
            else
                uci set "system.@system[0].hostname=$hn"
                uci commit system 2>/dev/null
                /etc/init.d/system reload >/dev/null 2>&1
                msg="Hostname updated to: $(html_escape "$hn")"
                msgtype="success"
            fi

        elif [ "$action" = "save_dns" ]; then
            local dns1 dns2
            dns1=$(post_param "dns1")
            dns2=$(post_param "dns2")
            uci delete "dhcp.@dnsmasq[0].server" 2>/dev/null
            if [ -n "$dns1" ]; then
                uci add_list "dhcp.@dnsmasq[0].server=$dns1" 2>/dev/null
            fi
            if [ -n "$dns2" ]; then
                uci add_list "dhcp.@dnsmasq[0].server=$dns2" 2>/dev/null
            fi
            uci commit dhcp 2>/dev/null
            /etc/init.d/dnsmasq restart >/dev/null 2>&1 &
            msg="DNS servers updated."
            msgtype="success"

        elif [ "$action" = "change_pass" ]; then
            local p1 p2
            p1=$(post_param "newpass1")
            p2=$(post_param "newpass2")
            if [ -z "$p1" ]; then
                msg="Password cannot be empty."
                msgtype="error"
            elif [ "$p1" != "$p2" ]; then
                msg="Passwords do not match."
                msgtype="error"
            else
                printf '%s\n' "root:$p1" | chpasswd 2>/dev/null
                if [ $? -eq 0 ]; then
                    msg="Root password changed successfully."
                    msgtype="success"
                else
                    msg="Failed to change password. Check system logs."
                    msgtype="error"
                fi
            fi
        fi
    fi

    print_head "System"
    print_nav "system"

    [ "$msgtype" = "success" ] && alert_success "$msg"
    [ "$msgtype" = "error"   ] && alert_error "$msg"
    [ "$msgtype" = "warning" ] && alert_warning "$msg"

    # Device info
    local fw_ver kernel mac uptime_str df_info
    fw_ver=$(cat /etc/openwrt_release 2>/dev/null | grep DISTRIB_DESCRIPTION | cut -d'"' -f2)
    [ -z "$fw_ver" ] && fw_ver="OpenWrt (unknown version)"
    kernel=$(uname -r 2>/dev/null)
    mac=$(cat /sys/class/net/br-lan/address 2>/dev/null || cat /sys/class/net/eth0/address 2>/dev/null || echo "N/A")

    local uptime_raw days hours mins
    uptime_raw=$(awk '{print $1}' /proc/uptime 2>/dev/null | awk -F. '{print $1}')
    days=$(( uptime_raw / 86400 ))
    hours=$(( (uptime_raw % 86400) / 3600 ))
    mins=$(( (uptime_raw % 3600) / 60 ))
    uptime_str="${days}d ${hours}h ${mins}m"

    df_info=$(df -h /overlay 2>/dev/null | awk 'NR==2 {print $2" total, "$3" used, "$4" free ("$5" used)"}')
    [ -z "$df_info" ] && df_info="N/A"

    echo "<div class=\"grid-2\">"

    echo "<div class=\"card\">"
    echo "  <div class=\"card-title\"><span class=\"icon\">&#9741;</span> Device Information</div>"
    echo "  <ul class=\"info-list\">"
    echo "    <li><span class=\"key\">Model</span><span class=\"val\">Motorola Q11</span></li>"
    echo "    <li><span class=\"key\">Firmware</span><span class=\"val\">$(html_escape "$fw_ver")</span></li>"
    echo "    <li><span class=\"key\">Kernel</span><span class=\"val\">$kernel</span></li>"
    echo "    <li><span class=\"key\">LAN MAC</span><span class=\"val\"><code>$mac</code></span></li>"
    echo "    <li><span class=\"key\">Uptime</span><span class=\"val\">$uptime_str</span></li>"
    echo "    <li><span class=\"key\">Overlay Storage</span><span class=\"val\">$df_info</span></li>"
    echo "  </ul>"
    echo "</div>"

    # Hostname
    local cur_hostname
    cur_hostname=$(uci_get "system.@system[0].hostname")
    [ -z "$cur_hostname" ] && cur_hostname=$(cat /proc/sys/kernel/hostname 2>/dev/null || echo "OpenWrt")

    echo "<div class=\"card\">"
    echo "  <div class=\"card-title\"><span class=\"icon\">&#9632;</span> Hostname</div>"
    echo "  <form method=\"POST\" action=\"?page=system\">"
    echo "  <input type=\"hidden\" name=\"action\" value=\"save_hostname\">"
    echo "  <div class=\"form-group\">"
    echo "    <label>Router Hostname</label>"
    echo "    <input type=\"text\" name=\"hostname\" value=\"$(html_escape "$cur_hostname")\">"
    echo "  </div>"
    echo "  <button type=\"submit\" class=\"btn btn-primary\">Save Hostname</button>"
    echo "  </form>"
    echo "</div>"

    echo "</div>"
    echo "<div class=\"grid-2\">"

    # DNS Servers
    local dns_list
    dns_list=$(uci_get "dhcp.@dnsmasq[0].server")
    local dns1 dns2
    dns1=$(echo "$dns_list" | awk 'NR==1')
    dns2=$(echo "$dns_list" | awk 'NR==2')

    echo "<div class=\"card\">"
    echo "  <div class=\"card-title\"><span class=\"icon\">&#9632;</span> DNS Servers</div>"
    echo "  <form method=\"POST\" action=\"?page=system\">"
    echo "  <input type=\"hidden\" name=\"action\" value=\"save_dns\">"
    echo "  <div class=\"form-group\">"
    echo "    <label>Primary DNS</label>"
    echo "    <input type=\"text\" name=\"dns1\" value=\"$(html_escape "$dns1")\" placeholder=\"8.8.8.8\">"
    echo "  </div>"
    echo "  <div class=\"form-group\">"
    echo "    <label>Secondary DNS</label>"
    echo "    <input type=\"text\" name=\"dns2\" value=\"$(html_escape "$dns2")\" placeholder=\"8.8.4.4\">"
    echo "  </div>"
    echo "  <button type=\"submit\" class=\"btn btn-primary\">Save DNS</button>"
    echo "  </form>"
    echo "</div>"

    # Change Password
    echo "<div class=\"card\">"
    echo "  <div class=\"card-title\"><span class=\"icon\">&#9632;</span> Change Root Password</div>"
    echo "  <form method=\"POST\" action=\"?page=system\">"
    echo "  <input type=\"hidden\" name=\"action\" value=\"change_pass\">"
    echo "  <div class=\"form-group\">"
    echo "    <label>New Password</label>"
    echo "    <input type=\"password\" name=\"newpass1\" placeholder=\"New password\">"
    echo "  </div>"
    echo "  <div class=\"form-group\">"
    echo "    <label>Confirm Password</label>"
    echo "    <input type=\"password\" name=\"newpass2\" placeholder=\"Confirm new password\">"
    echo "  </div>"
    echo "  <button type=\"submit\" class=\"btn btn-warning\">Change Password</button>"
    echo "  </form>"
    echo "</div>"

    echo "</div>"

    # Power controls
    echo "<div class=\"card\">"
    echo "  <div class=\"card-title\"><span class=\"icon\">&#9881;</span> Power Controls</div>"
    echo "  <div style=\"display:flex;gap:12px;flex-wrap:wrap;align-items:center\">"

    echo "  <form method=\"POST\" action=\"?page=system\" style=\"display:inline\">"
    echo "    <input type=\"hidden\" name=\"action\" value=\"reboot\">"
    echo "    <button type=\"submit\" class=\"btn btn-warning\" onclick=\"return confirm('Reboot the router now?')\">&#8635; Reboot</button>"
    echo "  </form>"

    echo "  <form method=\"POST\" action=\"?page=system\" style=\"display:inline\">"
    echo "    <input type=\"hidden\" name=\"action\" value=\"shutdown\">"
    echo "    <button type=\"submit\" class=\"btn btn-danger\" onclick=\"return confirm('Shutdown the router? It will stop working until powered back on.')\">&#9209; Shutdown</button>"
    echo "  </form>"

    echo "  <a href=\"http://10.10.60.210:7681\" target=\"_blank\" class=\"terminal-link\">&#9654; Web Terminal</a>"

    echo "  </div>"
    echo "</div>"

    print_footer
}

# ═══════════════════════════════════════════════════════════════════════════════
# ROUTER
# ═══════════════════════════════════════════════════════════════════════════════
case "$PAGE" in
    dashboard) page_dashboard ;;
    wifi)      page_wifi      ;;
    network)   page_network   ;;
    dhcp)      page_dhcp      ;;
    system)    page_system    ;;
    *)         page_dashboard ;;
esac

