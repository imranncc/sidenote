from pathlib import Path
import subprocess
import sys

# Compile only the native layer before the executable target is introduced.
if not Path("project.yml").exists():
    out = Path(sys.argv[1])/"HarborParts.swiftmodule"
    sdk = subprocess.check_output(["xcrun","--sdk","iphoneos","--show-sdk-path"],text=True).strip()
    sources = sorted(path for d in ["Sources","Library","Shared"] for path in Path(d).glob("*.swift")
                     if path.name not in {"Support.swift","Unlink.swift","TutorChats.swift"})
    subprocess.run(["xcrun","swiftc","-j","4","-swift-version","5","-sdk",sdk,
                    "-target","arm64-apple-ios26.0","-parse-as-library","-emit-module",
                    "-module-name","HarborParts","-emit-module-path",str(out),*map(str,sources)],check=True)
    assert out.stat().st_size > 0
    print("PASS compiled iPad components",len(sources))

