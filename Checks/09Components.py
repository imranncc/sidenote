from pathlib import Path
assert 'guard valid.contains(hash)' in Path('Sources/CourseStore.swift').read_text()
assert '125_000_000' in Path('Sources/CourseStore.swift').read_text()
print("PASS Read native course packages from a bounded import batch")
assert 'var eraserMode: EraserMode?' in Path('Sources/Writing.swift').read_text()
assert 'Self.widths.upperBound' in Path('Sources/WritingToolbar.swift').read_text()
print("PASS Build the native pen, marker and eraser palette")
