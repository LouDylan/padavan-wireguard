import hashlib
from pathlib import Path
import re
import sys
from tempfile import TemporaryDirectory
import unittest
from xml.etree import ElementTree
from zipfile import ZipFile

ROOT = Path(__file__).resolve().parents[1]
sys.path.insert(0, str(ROOT / "tools"))
import package


class ReleaseTests(unittest.TestCase):
    def test_package_is_reproducible(self):
        with TemporaryDirectory() as folder:
            first = package.build(Path(folder) / "one")
            second = package.build(Path(folder) / "two")
            self.assertEqual(first.read_bytes(), second.read_bytes())
            digest = hashlib.sha256(first.read_bytes()).hexdigest()
            self.assertEqual((first.parent/"SHA256SUMS").read_text(),
                             f"{digest}  {first.name}\n")
            with ZipFile(first) as z:
                names = [f"{first.stem}/{member}" for member in package.manifest()]
                self.assertEqual(names, z.namelist())
                self.assertEqual(len(names), len(set(names)))
                self.assertFalse(any(n.endswith((".conf", ".key", ".pem", ".log"))
                                     or "/.runtime/" in n for n in names))
                self.assertTrue(z.getinfo(first.stem+"/src/install.sh").external_attr >> 16 & 0o100)

    def test_sensitive_material_rejected(self):
        with TemporaryDirectory() as folder:
            temp = Path(folder)
            (temp / "test.md").write_text("PrivateKey = " + "X"*43 + "=\n")
            with self.assertRaises(ValueError):
                package.read_member(temp, "test.md")

    def test_documentation_targets(self):
        allowed = {ROOT / name for name in package.manifest()}
        for doc in allowed:
            if doc.suffix != ".md":
                continue
            for target in re.findall(r'(?:\]\(|(?:src|href)=")([^")]+)', doc.read_text()):
                if target.startswith(("https://", "http://", "#")):
                    continue
                self.assertIn((doc.parent / target.split("#")[0]).resolve(), allowed)

    def test_artwork_and_runtime_pins(self):
        ElementTree.parse(ROOT/"docs/images/cover.svg")
        import padavan
        for digest in padavan.SHA256.values():
            for name in ("NOTICE.md", "tools/integrate.sh", "src/install.sh"):
                self.assertIn(digest, (ROOT/name).read_text())


if __name__ == "__main__":
    unittest.main()
