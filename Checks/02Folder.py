"""Compile the original folder checks for a temporary, synthetic library."""
from pathlib import Path
import shutil
import subprocess
import sys

out = Path(sys.argv[1])
shutil.copy("Resources/Core/search.js", out/"Core/search.js")
helpers = Path("Library/Models.swift").read_text()
helpers += Path("Library/Unlink.swift").read_text().replace("extension Notebook", "extension FixtureNotebook")
(out / "Support.swift").write_text(helpers)
scanner = Path("Library/FolderScanner.swift").read_text()
if scanner:
    scanner = scanner.replace(
        "page.thumbnail(of:CGSize(width:1100,height:1450),for:.cropBox).cgImage",
        "page.thumbnail(of:CGSize(width:1100,height:1450),for:.cropBox).cgImage(forProposedRect:nil,context:nil,hints:nil)")
    scanner = scanner.replace(
        "let pdf=UIGraphicsPDFRenderer(bounds:box).pdfData { ctx in ctx.beginPage();UIImage(cgImage:cg).draw(in:box) }",
        "let d=PDFDocument();d.insert(PDFPage(image:NSImage(cgImage:cg,size:box.size))!,at:0);let pdf=d.dataRepresentation()!")
    (out / "Scanner.swift").write_text(scanner)
    binary = out / "Check"
    subprocess.run(["xcrun", "swiftc", "-j", "4", "-swift-version", "5", str(out / "Support.swift"),
                    str(out / "Scanner.swift"), "Library/FolderDatabase.swift", "Library/CourseIndex.swift", "Library/Catalog.swift",
                    "Harness/Folder.swift", "-o", str(binary)], check=True)
    subprocess.run([str(binary), str(out)], check=True)
    print("PASS original folder checks")
