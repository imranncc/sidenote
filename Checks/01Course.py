import base64
import hashlib
import io
import json
from pathlib import Path
import sys
from pypdf import PdfReader

core = Path(sys.argv[1]) / "Core"
paper = (core / "Workbook.pdf").read_bytes()
key = hashlib.sha256(paper).hexdigest()
parts = [dict(number=i, location=f"Page {i}", body=p.extract_text())
         for i, p in enumerate(PdfReader(io.BytesIO(paper)).pages, 1)]
assert len(parts) == 4 and "dawn" in parts[0]["body"]
entry = dict(key=key, title="Dock readings", kind="Workbook", segments=parts,
             original=base64.b64encode(paper).decode())
pack = json.dumps(dict(course="Harbor", version=1, entries=[entry])).encode()
(core/"Harbor.sidenotecourse").write_bytes(pack)
(core/"Harbor.sha256").write_text(hashlib.sha256(pack).hexdigest())
(core/"Harbor.fingerprints").write_text(json.dumps({key: "Workbook.pdf"}))
assert hashlib.sha256(base64.b64decode(entry["original"])).hexdigest() == entry["key"]
assert hashlib.sha256(pack+b" ").hexdigest() != (core/"Harbor.sha256").read_text()
print("PASS course binding")
sys.path.insert(0, str(core.parent/"Workbooks"))
import paper as renderer
lesson = json.loads(Path("examples/harbor.json").read_text())
lesson["title"] = "Tide windows revised"
revision = renderer.render(lesson)
assert revision != paper and len(PdfReader(io.BytesIO(revision)).pages) == 4
(core/"Revision.pdf").write_bytes(revision)
readings = core/"Readings"
readings.mkdir()
(readings/"Pier.md").write_text("The dock rises from two to five metres. Observe the tidal window.")
print("PASS two printings and one sample folder")
