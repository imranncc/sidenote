from pathlib import Path
import re

for link in re.findall(r"\]\(([^)]+)\)", Path("README.md").read_text()):
    assert Path(link).is_file(), link
for item in ["Checks/Walk.inc", "Tools/example.py", "verify.py", "examples/tide.json"]:
    assert Path(item).is_file(), item
print("PASS review entry points")
