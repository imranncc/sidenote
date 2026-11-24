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
