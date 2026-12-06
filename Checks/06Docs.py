from pathlib import Path
import re

for link in re.findall(r"\]\(([^)]+)\)", Path("README.md").read_text()):
    assert Path(link).is_file(), link
for entry in ["verify.py", "Build.py", "Checks/70Archive.inc", "Harness/Folder.swift"]:
    assert Path(entry).is_file()
print("PASS review navigation")

for path in re.findall(r"(?:Harness|Checks)/[A-Za-z0-9]+[.](?:swift|py|inc)",Path("docs/Checks.md").read_text()):
    assert Path(path).is_file(),path
