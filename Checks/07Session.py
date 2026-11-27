from pathlib import Path
import subprocess
import sys

units = ["Support","Provider","TutorQuery","ContextPolicy","OfflineWire","TutorStream","MacSession"]
output = Path(sys.argv[1])/"session"
subprocess.run(["xcrun","swiftc","-j","4","-swift-version","5","-parse-as-library",
                *["Shared/"+n+".swift" for n in units],"Harness/Session.swift","-o",str(output)],check=True)
subprocess.run([str(output)],check=True)
