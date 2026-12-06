# Sidenote · Harbor field school

Write on a PDF, keep a rough calculation beside the problem, and ask a question without leaving the page. Sidenote started as a way to study a course on an iPad with a Pencil and consult a tutor using selected material. This edition keeps the native notebook and uses a fictional dock to demonstrate its boundaries.

The target uses SwiftUI, PencilKit, PDFKit, JavaScriptCore and SQLite. It bundles a four-page exercise, a different printing and a tiny reading folder. The tutor choices produce fixed local responses. No model, server, account or device pairing is involved.

## Reproduce the exercise

Use a Mac with full Xcode, an iOS 26 or later SDK, XcodeGen and Python 3.11 or newer. Run from the project root with assertions enabled. A provisioned environment can skip dependency installation.

Fill the wheel directory on a connected machine that runs the same Python version as the target:

    python3 -m pip download -r requirements.txt -d "$WHEELS"

    python3 -m pip install --no-index --find-links "$WHEELS" -r requirements.txt
    python3 -B verify.py
    python3 -B verify.py ipad

The first check runs the author tests, native model checks, folder harness and companion. It also compiles a UI-test module against the iPhoneOS SDK. The second adds an unsigned generic iPad build. Both use temporary storage. The generated Core directory exists only inside that workspace, so generate the project through the verification command. The UI tests require a separate installation to run.

For the smallest example, build one workbook in a new directory using the author CLI.

    mkdir harbor-sample
    python3 -B Tools/Workbooks/workbook.py build examples/harbor.json -o harbor-sample/lesson.sidenote
    python3 -B Tools/Workbooks/workbook.py check harbor-sample/lesson.sidenote

## Review the important paths

- [Walk through both printings](examples/Walk.md) and compare the original with an altered PDF.
- [Follow the architecture](docs/Architecture.md) from the continuous viewport to a per-course archive.
- [Inspect the data contracts](docs/Contracts.md) and [design decisions](docs/Decisions.md).
- [Recover a failed check](runbooks/Recovery.md) or [review the evidence boundaries](docs/Checks.md).
- [Run Tide separately](Companion/Tide/README.md) for pixel comparisons and explicit attempt names.

Only use fictional material. Real course packages, Files browsing, external model access, pairing, dictation, specialized fonts and signed distribution are excluded. A build cannot demonstrate Apple Pencil pressure, scrolling performance or a successful device upgrade.
