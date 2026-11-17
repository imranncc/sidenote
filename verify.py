"""Build synthetic inputs and replay the checks in a temporary workspace."""
import hashlib
import json
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile


def run(args, **kwargs):
    subprocess.run(args, check=True, **kwargs)


def verify(tmp):
    tools = tmp / "Workbooks"
    shutil.copytree("Tools/Workbooks", tools)
    sys.path.insert(0, str(tools))
    import paper
    import workbook
    lesson = json.loads(Path("examples/harbor.json").read_text())
    pdf = paper.render(lesson)
    pack = workbook.pack(lesson, pdf)
    side = workbook.pack(lesson, pdf, sidecar=True)
    for name, data in {"pdf": pdf, "sidenote": pack, "brief.json": workbook.compact(lesson),
                       "layout.json": b"[{}, {}, {}, {}]"}.items():
        (tools / ("Scheduling." + name)).write_bytes(data)
    run([sys.executable, "-B", "test_workbook.py", "-v"], cwd=tools)
    print("PASS ten original workbook tests", flush=True)
    core = tmp / "Core"
    core.mkdir()
    (core / "Workbook.sidenote").write_bytes(pack)
    (core / "Workbook.pdf").write_bytes(pdf)
    (core / "guide.json").write_bytes(side)
    if Path("Checks").exists():
        for script in sorted(Path("Checks").glob("*.py")):
            run([sys.executable, "-B", str(script), str(tmp)])
    if Path("Shared").exists():
        scripts = sorted(Path("Checks").glob("*.inc"))
        main = tmp / "main.swift"
        main.write_text("\n".join(p.read_text() for p in scripts))
        run(["xcrun", "swiftc", "-j", "4", "-swift-version", "5",
             *map(str, sorted(Path("Shared").glob("*.swift"))), str(main), "-o", str(tmp/"checks")])
        run([str(tmp/"checks"), str(tmp)])
    if "ipad" in sys.argv:
        run([sys.executable, "-B", "Build.py", str(tmp)])


if __name__ == "__main__":
    if not __debug__:
        raise SystemExit("Run with assertions enabled.")
    with tempfile.TemporaryDirectory() as work:
        verify(Path(work))

