from pathlib import Path

job = Path(".github/workflows/workbook.yml").read_text()
assert "contents: read" in job and ": write" not in job
assert "python3 -B verify.py ipad" in job and "persist-credentials: false" in job
print("PASS workflow guardrails")
