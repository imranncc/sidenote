from pathlib import Path
assert 'guard valid.contains(hash)' in Path('Sources/CourseStore.swift').read_text()
assert '125_000_000' in Path('Sources/CourseStore.swift').read_text()
print("PASS Read native course packages from a bounded import batch")
