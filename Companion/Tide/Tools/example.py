"""Create two synthetic editions and verify their guide bindings."""
from pathlib import Path
import json
import sys
import paper
import workbook as wb


def rejects(operation):
    try:
        operation()
    except ValueError:
        return
    raise AssertionError("invalid input passed")


def build(folder):
    lesson = json.loads(Path("examples/tide.json").read_text())
    original = paper.render(lesson)
    revised = paper.render(dict(lesson, title="Tide windows revised"))
    package = wb.pack(lesson, original)
    side = wb.pack(lesson, original, sidecar=True)
    assert wb.verify(package) == wb.verify(side, original)
    rejects(lambda: wb.verify(side, revised))
    rejects(lambda: wb.pack(dict(lesson, pages=lesson["pages"][::-1]), original))
    folder.mkdir(parents=True, exist_ok=False)
    for name, data in {"tide.pdf": original, "second.pdf": revised,
                       "tide.sidenote": package, "guide.json": side}.items():
        (folder / name).write_bytes(data)
    print("PASS tide editions")


if __name__ == "__main__":
    build(Path(sys.argv[1]))
