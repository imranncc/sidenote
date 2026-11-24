from pathlib import Path
import subprocess
import sys

folder = Path("Companion/Tide")
subprocess.run([sys.executable,"-B","verify.py"], cwd=folder, check=True)
print("PASS companion recovered sheet and raster checks")
