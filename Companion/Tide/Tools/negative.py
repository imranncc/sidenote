import io
import json
from pathlib import Path
from pypdf import PdfWriter
from example import rejects
import workbook as wb

lesson = json.loads(Path("examples/tide.json").read_text())
rejects(lambda: wb.load(b'{"id":"one","id":"two"}'))
writer = PdfWriter()
for _ in range(2):
    writer.add_blank_page(612, 792)
writer.add_attachment("extra.txt", b"synthetic")
data = io.BytesIO()
writer.write(data)
rejects(lambda: wb.pack(lesson, data.getvalue()))
lesson["pages"][0]["network"] = True
rejects(lambda: wb.validate(lesson, False))
print("PASS closed schema and attachments")
