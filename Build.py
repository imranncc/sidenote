import os
from pathlib import Path
import shutil
import subprocess
import sys

out = Path(sys.argv[1])
for folder in ("Sources", "Library", "Shared"):
    shutil.copytree(folder, out/folder)
shutil.copy("project.yml", out)
shutil.copy("Resources/Core/search.js", out/"Core/search.js")
os.chdir(out)
subprocess.run(["xcodegen", "generate"], check=True)
subprocess.run(["xcodebuild", "-quiet", "-scheme", "Harbor", "-project", "Harbor.xcodeproj",
                "-destination", "generic/platform=iOS", "-configuration", "Debug",
                "-derivedDataPath", str(out/"Derived"), "-jobs", "4", "-parallel-testing-enabled",
                "NO", "CODE_SIGNING_ALLOWED=NO", "build"], check=True)
app = out/"Derived/Build/Products/Debug-iphoneos/Harbor.app"
for path in Path("Core").rglob("*"):
    if path.is_dir():
        continue
    assert (app/path).read_bytes() == path.read_bytes()
assert (app/"Harbor").is_file() and not (app/"_CodeSignature").exists()
print("PASS unsigned native iPad application and bundled synthetic resources")

