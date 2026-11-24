import sys, subprocess, tempfile, pathlib, os
from pathlib import Path as P
def run(args):
    subprocess.run(args, check=True)
with tempfile.TemporaryDirectory() as work:
    scratch = P(work)
    data = scratch/"lesson"
    run([sys.executable,"-B","Tools/example.py",str(data)])
    if P("Tools/negative.py").exists():
        run([sys.executable,"-B","Tools/negative.py"])
    if P("Core").exists():
        main = scratch/"main.swift"
        checks = [P("Checks/main.swift"), *sorted(P("Checks").glob("*.inc"))]
        main.write_text("\n".join(p.read_text() for p in checks))
        run(["xcrun","swiftc","-j","4",*map(str,sorted(P("Core").glob("*.swift"))),str(main),"-o",str(scratch/"verify")])
        run([str(scratch/"verify"),str(data)])
    for extra in sorted(P("Checks").glob("*.py")):
        run([sys.executable,"-B",str(extra),str(data)])
    if "ipad" in sys.argv:
        import shutil
        for name in ["App","Core"]:
            shutil.copytree(name,scratch/name)
        shutil.copy("project.yml",scratch)
        os.chdir(scratch)
        run(["xcodegen","generate"])
        run(["xcodebuild","-quiet","-project","Tide.xcodeproj","-scheme","Tide","-destination","generic/platform=iOS","-configuration","Debug","-derivedDataPath",str(scratch/"Derived"),"-jobs","4","-parallel-testing-enabled","NO","CODE_SIGNING_ALLOWED=NO","build"])
        built = scratch/"Derived/Build/Products/Debug-iphoneos/Tide.app/tide.sidenote"
        assert built.read_bytes() == (data/"tide.sidenote").read_bytes()
        import plistlib
        info = plistlib.loads((built.parent/"Info.plist").read_bytes())
        orientations = info.get("UISupportedInterfaceOrientations~ipad", info.get("UISupportedInterfaceOrientations", []))
        assert set(orientations) == {"UIInterfaceOrientation" + axis for axis in
                                     ["Portrait", "PortraitUpsideDown", "LandscapeLeft", "LandscapeRight"]}
        print("PASS unsigned iPad build")

