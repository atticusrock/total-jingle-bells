"""Check the built app's resources against every localized Swift string."""
from pathlib import Path
import plistlib
import re
import subprocess

root = Path(__file__).resolve().parents[1]
resources = root / "Total Jingle Bells.app/Contents/Resources"
keys = set()
for file in (root / "Sources").glob("*.swift"):
    keys.update(re.findall(r'NSLocalizedString\("([^"]+)"', file.read_text()))

assert keys
for lang in ("ru", "en"):
    path = resources / (lang + ".lproj") / "Localizable.strings"
    table = plistlib.loads(subprocess.check_output(["plutil", "-convert", "xml1", "-o", "-", str(path)]))
    assert keys == table.keys(), (lang, keys ^ table.keys())
    for key, value in table.items():
        assert value and re.findall("%[@d]", key) == re.findall("%[@d]", value), key
    print(lang, len(keys), "strings OK")
