"""Tripwire for accidental integrations. Review the allowlist separately."""
from pathlib import Path
import re

forbidden = re.compile(r"URLSession|NWConnection|import (Network|requests|socket)|https?://|"
                       r"DEVELOPMENT_TEAM|/Users/|"
                       r"(?i:api[_-]?key|authorization)\s*[:=]")
assert forbidden.search("URLSession.shared")
for folder in ["App", "Core", "Tools", "examples"]:
    for path in Path(folder).rglob("*"):
        if path.is_symlink():
            raise ValueError(path)
        if path.is_file() and forbidden.search(path.read_text()):
            raise ValueError(path)
assert "CODE_SIGNING_ALLOWED: NO" in Path("project.yml").read_text()
print("PASS integration tripwire")
