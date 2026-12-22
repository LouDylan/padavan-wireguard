#!/usr/bin/env python3
"""Stage pinned MIPSLE tools locally. Transfer only through the user's SSH client."""
import argparse
import hashlib
import io
import os
from pathlib import Path
import platform
import re
import subprocess
import sys
import tarfile
import urllib.request

ROOT = Path(__file__).resolve().parents[1]
FILES = ("install.sh", "uninstall.sh", "Sh99_wireguard.sh", "panel.asp")
BASE = "https://opt.cn2qq.com/opt-file/"
SHA256 = {
    "wg": "dc53af1abd1648aa99f9436dcc85c077bf25a5ffbe86e8a1522caa280d4acf54",
    "wireguard-go": "4fdac856015d58d87f412e16b4d0900ccc123f88e7c6a17493abaac5eb93d1eb",
}
CHECK = """export PATH=/sbin:/bin:/usr/sbin:/usr/bin
uname -smr
head -1 /proc/cpuinfo
nvram get productid
nvram get firmver_sub
df -k /etc /tmp
grep Storage /proc/mtd
ls -l /dev/net/tun /www/console_response.asp
for p in /www/Advanced_Extensions_app*.asp; do
    [ -f "$p" ] && [ "$(wc -c < "$p")" -le 16 ] && echo "Empty slot: $p"
done
if [ -d /etc/storage/wireguard ]; then echo 'Existing installation'; fi
"""


def checked(name, data):
    if hashlib.sha256(data).hexdigest() != SHA256[name]:
        raise ValueError("Unexpected SHA-256 for " + name + ". Installation cancelled.")
    return data


def runtime(directory, fetch=False):
    result = {}
    for name in SHA256:
        target = directory / name
        if fetch and not target.exists():
            print("Downloading", name)
            with urllib.request.urlopen(BASE + name, timeout=45) as response:
                data = checked(name, response.read(4 * 1024 * 1024))
            directory.mkdir(parents=True, exist_ok=True)
            with target.open("xb") as out:
                out.write(data)
        result["bin/" + name] = checked(name, target.read_bytes())
    return result


def payload(directory, config):
    data = config.read_bytes()
    if not 0 < len(data) <= 8192 or b"\x00" in data or b"__KEEP__" in data:
        raise ValueError("Provide an original wg0.conf, 1–8192 bytes, with actual keys.")
    files = {name: (ROOT / "src" / name).read_bytes() for name in FILES}
    files.update(runtime(directory))
    files["wg0.conf"] = data
    buffer = io.BytesIO()
    with tarfile.open(fileobj=buffer, mode="w", format=tarfile.USTAR_FORMAT) as bundle:
        for name, content in files.items():
            info = tarfile.TarInfo(name)
            info.mode = 0o700 if name.endswith(".sh") or name.startswith("bin/") else 0o600
            info.size = len(content)
            bundle.addfile(info, io.BytesIO(content))
    return buffer.getvalue()


def target_args(host, port, interface):
    if not re.fullmatch(r"[a-zA-Z0-9_][a-zA-Z0-9_.-]*@[a-zA-Z0-9][a-zA-Z0-9.-]*", host):
        raise ValueError("Use user@host, with an IPv4 address or DNS name.")
    if not 1 <= port <= 65535:
        raise ValueError("invalid port")
    cmd = ["ssh", "-T", "-o", "ConnectTimeout=8", "-o", "ServerAliveInterval=10",
           "-o", "ForwardAgent=no", "-o", "ClearAllForwardings=yes", "-p", str(port)]
    if interface:
        if platform.system() != "Darwin" or not re.fullmatch(r"en[0-9]+", interface):
            raise ValueError("--interface is for macOS, e.g. en5")
        cmd += ["-o", f"ProxyCommand=/usr/bin/nc -G 8 -b {interface} %h %p",
                "-o", f"HostKeyAlias=padavan-{interface}-{host.split('@')[1]}"]
    return cmd + [host]


def main():
    os.umask(0o077)
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument("action", choices=("fetch", "check", "install", "status", "uninstall"))
    p.add_argument("host", nargs="?", help="SSH login, e.g. admin@router.lan")
    p.add_argument("--port", default=22, type=int)
    p.add_argument("--interface", help="Bind the SSH connection to a macOS interface")
    p.add_argument("--config", type=Path, help="Local wg0.conf, outside this repository")
    p.add_argument("--bin-dir", type=Path, default=ROOT / ".runtime")
    p.add_argument("--slot", default="app01", help="Empty appNN slot, or explicitly adbyby")
    p.add_argument("--runtime", default="auto", choices=("auto", "flash", "ram"))
    args = p.parse_args()
    if args.action == "fetch":
        runtime(args.bin_dir, fetch=True)
        print("Both runtime files verified.")
        return
    if not args.host:
        p.error("specify user@host")
    cmd = target_args(args.host, args.port, args.interface)
    if args.action == "install":
        if not args.config or not re.fullmatch(r"app[0-9]{2}|adbyby", args.slot):
            p.error("expected --config FILE and a valid --slot")
        body = payload(args.bin_dir, args.config)
        remote = """set -eu
umask 077
dir=/tmp/pwg-upload.$$
mkdir "$dir"
cd "$dir"
cleanup() {
    for f in bin/wg bin/wireguard-go wg0.conf install.sh uninstall.sh Sh99_wireguard.sh panel.asp; do
        if [ -f "$f" ]; then rm "$f"; fi
    done
    cd /tmp
    rmdir "$dir/bin" "$dir" 2>/dev/null || :
}
trap cleanup EXIT
tar xf -
sh install.sh """ + args.slot + ' "$dir/wg0.conf" ' + args.runtime
    else:
        body = b""
        remote = {"check": CHECK, "status": "/etc/storage/wireguard/Sh99_wireguard.sh status",
                  "uninstall": "/etc/storage/wireguard/uninstall.sh"}[args.action]
    sys.exit(subprocess.run(cmd + [remote], input=body).returncode)


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError) as error:
        sys.exit(str(error))
