#!/usr/bin/env python3
"""Build a deterministic source ZIP from an explicit list. No git or network required."""
import argparse
import hashlib
from pathlib import Path
import re
import zipfile

ROOT = Path(__file__).resolve().parents[1]
INCLUDE = """
.github/ISSUE_TEMPLATE/bug.yml
.github/ISSUE_TEMPLATE/hardware.yml
.github/PULL_REQUEST_TEMPLATE.md
.github/workflows/checks.yml
.github/workflows/release.yml
.gitignore
CHANGELOG.md
CONTRIBUTING.md
LICENSE
NOTICE.md
README.en.md
README.md
SECURITY.md
VERSION
docs/FIRMWARE.md
docs/INSTALL.md
docs/MAINTENANCE.md
docs/TROUBLESHOOTING.md
docs/images/connected.png
docs/images/cover.svg
docs/images/settings.png
docs/images/waiting.png
examples/wg0.conf.example
src/Sh99_wireguard.sh
src/install.sh
src/panel.asp
src/uninstall.sh
tests/test_plugin.py
tests/test_release.py
tools/integrate.sh
tools/package.py
tools/padavan.py
""".split()


def version(root=ROOT):
    number = (root / "VERSION").read_text(encoding="utf-8").strip()
    if not re.fullmatch(r"[0-9]+\.[0-9]+\.[0-9]+", number):
        raise ValueError("Expected a numeric major.minor.patch version")
    installer = (root / "src/install.sh").read_text(encoding="utf-8")
    if 'echo ' + number + ' > "$D/version"' not in installer:
        raise ValueError("Check version in src/install.sh")
    return number


def manifest(root=ROOT):
    return sorted(INCLUDE + [f"changes/v{version(root)}.md"])


def read_member(root, name):
    file = root / name
    if file.is_symlink() or not file.is_file() or root.resolve() not in file.resolve().parents:
        raise ValueError(f"Unsafe or missing member: {name}")
    data = file.read_bytes()
    if name.endswith(".png"):
        if not data.startswith(b"\x89PNG\r\n\x1a\n"):
            raise ValueError("Invalid screenshot " + name)
    else:
        text = data.decode("utf-8")
        if re.search(r"(?im)^\s*(?:privatekey|presharedkey|publickey)\s*=\s*[a-z0-9+/]{43}=|-----BEGIN (?:OPENSSH |RSA |EC )?PRIVATE KEY-----", text):
            raise ValueError("Possible credential in " + name)
    return data


def build(output, root=ROOT):
    name = "padavan-wireguard-" + version(root)
    output.mkdir(parents=True, exist_ok=True)
    dest = output / (name + ".zip")
    temp = output / (name + ".tmp")
    try:
        # Fixed times, permissions and ZIP_STORED avoid time zone and zlib differences.
        with zipfile.ZipFile(temp, "w", compression=zipfile.ZIP_STORED) as archive:
            for filename in manifest(root):
                info = zipfile.ZipInfo(f"{name}/{filename}", (2026, 1, 1, 0, 0, 0))
                info.create_system = 3
                executable = filename.endswith(".sh") or filename.startswith("tools/")
                info.external_attr = (0o100755 if executable else 0o100644) << 16
                archive.writestr(info, read_member(root, filename))
        with zipfile.ZipFile(temp) as archive:
            if archive.testzip() is not None:
                raise ValueError("ZIP integrity check failed")
        temp.replace(dest)
    finally:
        if temp.exists():
            temp.unlink()
    sha = hashlib.sha256(dest.read_bytes()).hexdigest()
    (output / "SHA256SUMS").write_bytes(f"{sha}  {dest.name}\n".encode("ascii"))
    return dest


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--out", type=Path, default=ROOT / "dist")
    args = parser.parse_args()
    print(build(args.out))
    print((args.out / "SHA256SUMS").read_text(), end="")
