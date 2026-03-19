# Motorola Q11 AX1800 WiFi 6 — Full Local Control

> **Motorola MH7601 / MH7603** (sold as "Q11") — Available in 1-pack (MH7601), 2-pack (MH7602), and 3-pack (MH7603). The 3-pack regularly sells for **~$30** on Amazon/eBay, making it exceptional value for the hardware inside.
>
> Out of the box it runs Motorola's cloud-managed **MotoSync** platform (built on Minim + OpenWrt). The cloud dependency and app requirement make it frustrating to manage. This project **disables all Minim cloud services** and replaces the non-functional web UI with a full local admin panel — no app, no cloud, no NAT lock-in.

---

## Hardware Specs

| | |
|---|---|
| **Models** | MH7601 (1-pack, ~2,000 sqft) · MH7602 (2-pack, ~3,500 sqft) · MH7603 (3-pack, ~5,000 sqft) |
| **SoC** | Broadcom BCM6756 — Quad-core ARM Cortex-A7 @ 1.5 GHz |
| **RAM** | 256 MB DDR |
| **Flash** | 128 MB NAND |
| **Firmware** | OpenWrt 2.0.1.x (Minim OEM build, glibc, kernel 4.19) |
| **WiFi Standard** | AX1800 — WiFi 6 (802.11 a/b/g/n/ac/ax) |
| **2.4 GHz** | 574 Mbps · 2×2 MU-MIMO · 802.11ax · 20/40 MHz |
| **5 GHz** | 1,201 Mbps · 2×2 MU-MIMO · 802.11ax · 80/160 MHz |
| **Antennas** | 2× internal dual-band |
| **WAN port** | 1× Gigabit Ethernet (router mode) |
| **LAN ports** | 4× Gigabit Ethernet (router mode) · 2× Gigabit Ethernet (extender mode) |
| **Power** | USB-C |
| **Max clients** | 245 |

### Broadcom BCM6756 WiFi Features
- **MU-MIMO** (Multi-User, Multiple Input Multiple Output) — 2×2 on both bands
- **Beamforming** — implicit and explicit (single-user + multi-user)
- **OFDMA** — orthogonal frequency-division multiple access (WiFi 6 key feature)
- **1024-QAM** modulation
- **TWT** — Target Wake Time (WiFi 6 power saving)
- **BSS Coloring** — reduced interference in dense environments
- **WDS** — Wireless Distribution System (4-address frames, hardware bridging)
- **WET mode** — Wireless ETH bridge (transparent L2 MAC translation in driver)
- **160 MHz** channel width support on 5 GHz
- **Smart Mesh 2.0** — multi-node mesh support

---

## Step 1 — Enable SSH Access

SSH is disabled by default. Enable it via the built-in CGI endpoints **without any app or account**.

### Method 1 — Web browser (easiest)

The router's default IP depends on how it's connected:

- **WAN port plugged into your network:** device gets a DHCP address — check your router's DHCP leases
- **Connected directly to WAN port with no upstream:** default is `192.168.1.1`

> **Tip:** The second unit in a mesh pair typically bridges off the first. To access it directly, connect a laptop to one of its **LAN ports** and use `192.168.1.1`, or find its IP via DHCP on your main router.

**1. Open the web admin** (accept the self-signed certificate warning):
```
https://[device-ip]/cgi-bin/luci/admin/minim/web_admin
```
Log in with:
- **Username:** `root`
- **Password:** the WiFi password printed on the bottom label of the device

**2. Enable SSH:**
```
https://[device-ip]/cgi-bin/luci/admin/minim/start_sshd
```
You will see an error page — that's normal. SSH is now enabled.

**3. Connect via SSH:**
```bash
ssh root@[device-ip]
# Password: WiFi password from bottom label
```

### Method 2 — Second unit via WAN port bridge

If you have a second Q11 that's already been set up as a mesh extender attached to a first unit, access it by connecting your laptop to **one of its LAN ports** and navigating to `https://192.168.1.1/...` as above.

---

## Step 2 — Deploy This Solution

Once you have SSH access, run the deploy script from your Mac/Linux machine:

```bash
git clone https://github.com/YOUR_USERNAME/motorola-q11-openwrt
cd motorola-q11-openwrt
bash deploy.sh [device-ip] [root-password]
```

Example:
```bash
bash deploy.sh 10.10.60.210 MyWifiPassword123
```

The script automatically:
- ✅ Disables all Minim/MotoSync cloud services
- ✅ Adds internet access route + DNS (needed for potential future opkg use)
- ✅ Enables HTTP on ports 80 and 8080 (bypasses the broken HTTPS-only default)
- ✅ Enables `ttyd` web terminal on port 7681
- ✅ Uploads and installs the full admin panel
- ✅ Installs and enables the WET bridge boot service

---

## What You Get

After deploy, access everything at:

| URL | Description |
|-----|-------------|
| `http://[device-ip]:8080/cgi-bin/router.sh` | **Full admin panel** |
| `http://[device-ip]:8080/cgi-bin/admin.sh` | Simple dashboard |
| `http://[device-ip]:7681` | Web terminal (root shell in browser) |
| `ssh root@[device-ip]` | SSH access |

### Admin Panel Features

| Page | Features |
|------|----------|
| **Dashboard** | Uptime, memory, CPU load, firmware info, WiFi status, live DHCP client table |
| **WiFi** | 2.4 GHz & 5 GHz SSID/password/encryption/channel, guest networks, repeater mode, WET bridge |
| **Network** | LAN IP/mask, WAN (DHCP / Static / PPPoE) |
| **DHCP** | Pool range, lease time, static IP reservations, live lease table |
| **System** | Hostname, DNS servers, root password change, reboot, shutdown |

---

## WET Bridge — Transparent L2 Passthrough (No NAT)

This is the most unique feature. Using Broadcom's **WET mode** (a hardware-level MAC translation feature in the BCM6756 driver), the Q11 can act as a **completely transparent WiFi-to-Ethernet bridge** — no NAT, no routing, no subnet boundary.

```
Upstream Router (10.10.0.1)
        │
   [5 GHz WiFi — STA + WET mode]
        │
   [br-pass — L2 bridge, no IP routing]
        │
   [WAN port (eth0)]
        │
   End Device ← gets IP directly from upstream router
                 same VLAN, same subnet, no NAT
```

**How it works:**
- wl1 (5 GHz radio) connects to your upstream router as a WiFi client
- WET mode: the Broadcom driver intercepts Ethernet frames from eth0 and rewrites their source MAC to wl1's MAC before transmitting over WiFi — the upstream AP sees only one registered client
- Reply frames come back to wl1's MAC; the driver reverse-maps them to the original device on eth0
- DHCP works fully: the end device gets an IP from the upstream router's DHCP server directly

**The Q11's own management IP** (e.g. `10.10.60.210`) is assigned to **both** `br-lan` and `br-pass`, so the admin panel and SSH are reachable from the upstream network via wl1 **and** from local devices via 2.4 GHz / LAN ports — simultaneously.

**Configure via** Admin Panel → WiFi → "Transparent L2 Bridge" card, or via CLI:

```bash
/usr/sbin/wet_bridge.sh start "UpstreamSSID" "password" "psk2+aes"
/usr/sbin/wet_bridge.sh stop
/usr/sbin/wet_bridge.sh status
```

**Persists across reboots** — config saved to `/etc/wetbridge.conf`.

---

## Known Limitations

| Issue | Detail |
|-------|--------|
| **opkg broken** | Minim's custom feed URLs return 404. Standard OpenWrt packages are also incompatible — this firmware uses **glibc** instead of musl. Do not attempt `opkg install`. |
| **No LuCI** | LuCI is not installed and cannot be installed (glibc/musl incompatibility). The admin panel in this repo is the replacement. |
| **Minim web_admin** | The built-in CGI only renders a login page — the post-login admin UI is non-functional on unprovisioned devices. |
| **5 GHz AP** | Disabled while WET bridge is active (radio used for STA uplink). 2.4 GHz AP and all LAN ports remain active. |
| **No USB** | This device has no USB port. |

---

## Repository Structure

```
├── README.md               This file
├── deploy.sh               One-command deploy script
└── scripts/
    ├── router.sh           Full admin panel (single-file CGI, ~1200 lines)
    ├── admin.sh            Simple dashboard CGI
    ├── wet_bridge.sh       WET bridge manager (start/stop/status)
    └── wetbridge_init.sh   OpenWrt init script for boot persistence
```

---

## Credits & References

- SSH enable method: [energy-x/Motorola-MH7601](https://github.com/energy-x/Motorola-MH7601)
- Broadcom BCM6756 datasheet: [broadcom.com](https://www.broadcom.com/products/wireless/wireless-lan-infrastructure/bcm6756)
- OpenWrt wiki: [openwrt.org](https://openwrt.org)

---

## License

MIT — do whatever you want with it.
