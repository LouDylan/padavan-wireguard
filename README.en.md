[简体中文](README.md) · [Releases](https://github.com/LouDylan/padavan-wireguard/releases/latest) · [Report an issue](https://github.com/LouDylan/padavan-wireguard/issues/new/choose)

# Padavan WireGuard

A single-peer IPv4 WireGuard client for Padavan routers. Manage the tunnel from the router dashboard, monitor traffic and route one or more remote subnets through the peer. No firmware rebuild is required.

![Plugin dashboard using simulated data](docs/images/connected.png)

*Illustrative data rendered in the actual panel. The panel is in Chinese.*

## Compatibility

Tested on a NEWIFI3 D2 (MT7621, 512 MiB), hiboy Padavan 3.4.3.9-099_26-03-1, Linux 3.4.113. The installer checks the SoC, available space, console API, extension slot and runtime digests. It requires LAN SSH access, a free wg0, a usable TUN device, and a WAN default gateway. Other MT7621 models are unverified.

## Install

Download the [source ZIP](https://github.com/LouDylan/padavan-wireguard/releases/latest) and extract it. Back up your router settings and storage. From that directory on a Mac or Linux computer with Python 3.9+ and OpenSSH, run the following with your router's LAN address.

```sh
ROUTER=admin@router.lan
python3 tools/padavan.py check "$ROUTER"
python3 tools/padavan.py fetch
```

Check that `Advanced_Extensions_app01.asp` is empty. The [sample profile](examples/wg0.conf.example) uses placeholders. Supply your own valid profile outside the repository. Use one IPv4 address with a /32 prefix. Choose a remote subnet that does not overlap your LAN.

```sh
python3 tools/padavan.py install "$ROUTER" --config "$HOME/wg0.conf"
python3 tools/padavan.py status "$ROUTER"
```

Open `/Advanced_Extensions_app01.asp` under the LAN management URL. Wait for **已握手 · 路由生效**, then test a service on the routed subnet. **等待握手** means a handshake is still pending. The Ping button targets a public IPv4 address and may fail by design on a split tunnel.

- `--runtime auto` prefers flash when space allows. Use `--runtime flash` to require offline startup. RAM mode needs a fresh download after reboot.
- `AllowedIPs = 0.0.0.0/0` takes over IPv4 Internet routing after the first handshake. Until then traffic uses the ordinary connection. IPv6 is outside the tunnel. Stale handshakes retain installed rules, so connectivity can stop until the peer returns.
- Keep `__KEEP__` unchanged to preserve a stored key. Avoid entering secrets over plain HTTP. Use a trusted LAN and SSH.
- To stop routing immediately, use **停止**. To remove the plugin, keep a private copy of your original configuration, then run `python3 tools/padavan.py uninstall "$ROUTER"`. The uninstaller deletes the stored profile.

See [install options](docs/INSTALL.md), [troubleshooting](docs/TROUBLESHOOTING.md), [dependencies](NOTICE.md) and [license](LICENSE).
