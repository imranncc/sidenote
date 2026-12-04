from pathlib import Path
import re
import subprocess
import sys

def path(option):
    return subprocess.check_output(["xcrun", "--sdk", "iphoneos", option], text=True).strip()

out = Path(sys.argv[1])/"HarborChecks.swiftmodule"
platform = Path(path("--show-sdk-platform-path"))/"Developer"
files = sorted(Path("UITests").glob("*.swift"))
subprocess.run(["xcrun", "swiftc", "-j", "4", "-swift-version", "5", "-target", "arm64-apple-ios26.0",
                "-sdk", path("--show-sdk-path"), "-F", str(platform/"Library/Frameworks"),
                "-I", str(platform/"usr/lib"), "-parse-as-library", "-emit-module", "-module-name",
                "HarborChecks", "-emit-module-path", str(out), *map(str, files)], check=True)
methods = [m for f in files for m in re.findall(r"func (test\w+)\(", f.read_text())]
assert out.stat().st_size > 0 and "testSearchOnPaper" in methods
print("PASS compiled", len(methods), "UI methods, no runtime")
