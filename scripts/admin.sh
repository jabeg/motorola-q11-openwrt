#!/bin/sh
echo "Content-type: text/html"
echo ""
echo "<!DOCTYPE html><html><head><title>Router Admin</title>"
echo "<style>body{font-family:sans-serif;max-width:900px;margin:40px auto;padding:0 20px}"
echo "h2{color:#333;border-bottom:1px solid #ccc}"
echo "pre{background:#f4f4f4;padding:12px;border-radius:4px;overflow:auto;font-size:13px}"
echo ".btn{display:inline-block;margin:4px;padding:8px 16px;background:#0066cc;color:white;text-decoration:none;border-radius:4px}"
echo "</style></head><body><h1>Router Admin</h1>"
FWVER=$(cat /etc/openwrt_release | grep DESCRIPTION | cut -d= -f2 | tr -d "'")
echo "<p><b>Firmware:</b> $FWVER</p>"
echo "<a class=btn href='/cgi-bin/admin.sh'>Refresh</a>"
echo "<a class=btn href='http://10.10.60.210:7681' target=_blank>Web Terminal (root shell)</a>"
echo "<h2>Network Interfaces</h2><pre>"
ip addr show br-lan 2>/dev/null
echo "</pre>"
echo "<h2>Default Route</h2><pre>"
ip route
echo "</pre>"
echo "<h2>DHCP Leases</h2><pre>"
cat /tmp/dhcp.leases 2>/dev/null || echo "none"
echo "</pre>"
echo "<h2>System</h2><pre>"
uptime
free
echo "</pre>"
echo "<h2>WiFi Status</h2><pre>"
wl status 2>/dev/null | head -10 || echo "not available"
echo "</pre>"
echo "</body></html>"

