"""Run offline. No router, flash or system routing changes."""
import base64
import io
import os
from pathlib import Path
import secrets
import subprocess
import sys
import tarfile
import tempfile
import unittest
from unittest.mock import patch

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))
import padavan

SCRIPT = (ROOT / "src" / "Sh99_wireguard.sh").read_text()


def key():
    return base64.b64encode(secrets.token_bytes(32)).decode("ascii")


class RouterTests(unittest.TestCase):
    def setUp(self):
        tmp = tempfile.TemporaryDirectory()
        self.addCleanup(tmp.cleanup)
        self.dir = Path(tmp.name)
        self.cfg = ("[Interface]\nPrivateKey = " + key() +
                    "\nAddress = 10.8.0.2/32\nMTU = 1380\nDNS = 1.1.1.1, 9.9.9.9\n"
                    "[Peer]\nPublicKey = " + key() + "\nPresharedKey = " + key() +
                    "\nEndpoint = 192.0.2.1:51820\nAllowedIPs = 0.0.0.0/0\n")
        (self.dir / "known").write_text(self.cfg)

    def parse(self, value):
        body = SCRIPT[SCRIPT.index("parse() {"):SCRIPT.index("live() {")]
        (self.dir / "input").write_text(value)
        return subprocess.run(["sh", "-c", 'CONF=known; fail() { return 1; }\n' +
                               body + '\nparse input'], cwd=self.dir).returncode

    def test_valid_ipv4(self):
        self.assertEqual(self.parse(self.cfg.replace("\n", "\r\n")), 0)
        stripped = (self.dir / "stripped").read_text()
        self.assertNotIn("DNS =", stripped)
        self.assertNotIn("MTU =", stripped)
        self.assertIn("Endpoint = 192.0.2.1:51820", stripped)

    def test_masked_keys(self):
        import re
        masked = re.sub(r"(PrivateKey|PresharedKey) = .*", r"\1 = __KEEP__", self.cfg)
        self.assertEqual(self.parse(masked), 0)
        self.assertTrue((self.dir / "candidate").read_text() == self.cfg)

    def test_fail_closed(self):
        for value in (self.cfg + "[Peer]\n", self.cfg + "PostUp = touch marker\n",
                      self.cfg.replace("1380", "1600"), self.cfg.replace("51820", "0"),
                      self.cfg.replace("192.0.2.1", "$(touch marker)"),
                      self.cfg.replace("10.8.0.2", "10.256.0.2"),
                      self.cfg.replace("0.0.0.0/0", "::/0"),
                      self.cfg.replace("0.0.0.0/0", "0.0.0.0/0,10.0.0.0/8")):
            self.assertNotEqual(self.parse(value), 0)
            self.assertFalse((self.dir / "marker").exists())

    def test_split(self):
        self.assertEqual(self.parse(self.cfg.replace("0.0.0.0/0","10.0.0.0/8, 172.16.0.0/12")), 0)
        self.assertIn("10.0.0.0/8,172.16.0.0/12",(self.dir / "cfg.fields").read_text())

    def test_transfer_allowlist(self):
        fake = {"bin/wg": b"tool", "bin/wireguard-go": b"runtime"}
        with patch.object(padavan, "runtime", return_value=fake):
            body = padavan.payload(self.dir, self.dir/"known")
        with tarfile.open(fileobj=io.BytesIO(body)) as f:
            self.assertEqual(set(f.getnames()), set(padavan.FILES) | set(fake) | {"wg0.conf"})
            self.assertEqual(f.getmember("wg0.conf").mode, 0o600)
            self.assertTrue(all(m.uid == 0 for m in f))

    def test_unsafe_inputs(self):
        with self.assertRaises(ValueError):
            padavan.checked("wg", b"not a program")
        with self.assertRaises(ValueError):
            padavan.target_args("admin@router;id", 22, None)
        with self.assertRaises(ValueError):
            padavan.target_args("admin@router", 22, "en5;id")

    def test_shell(self):
        for src in list((ROOT/"src").glob("*.sh")) + list((ROOT/"tools").glob("*.sh")):
            subprocess.run(["sh", "-n", str(src)], check=True)

    def test_firmware_overlay_guard(self):
        r = subprocess.run(["sh", str(ROOT/"tools"/"integrate.sh"), str(self.dir),
                            str(self.dir)], capture_output=True)
        self.assertNotEqual(r.returncode, 0)
        self.assertFalse((self.dir/"usr").exists())


if __name__ == "__main__":
    unittest.main()
