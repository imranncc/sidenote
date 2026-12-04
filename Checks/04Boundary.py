from pathlib import Path

sources = "\n".join(f.read_text() for d in ["Sources", "Library", "Shared"] for f in Path(d).glob("*.swift"))
for term in [".fileImporter(", ".onOpenURL", "URLSession", "startDownloadingUbiquitousItem",
             "SFSpeechRecognizer", "import FoundationModels", "SecItemCopyMatching", "NWConnection"]:
    assert term not in sources, term
assert "func permitsFixture" in sources and "resolvingSymlinksInPath" in sources
assert "shareCurrentPage ?? false" in sources and "sharePreviousPage ?? false" in sources
print("PASS native offline entry points")
assert "project.chat=nil" in sources and "course:book.tutorScope" in sources
assert "try Archive.read(catalog)" in sources and "Resume.index(pages,key" in sources
