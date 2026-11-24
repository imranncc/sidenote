import sys
from pathlib import Path
from pypdf import PdfReader

reader = PdfReader(Path(sys.argv[1]) / "share.pdf")
assert len(reader.pages) == 1
assert not reader.attachments
assert "/Annots" not in reader.pages[0]
print("PASS independent PDF inspection")
