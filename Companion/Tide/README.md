# Sidenote · Tide windows

A student draws a tide chart on page two. A revised handout lands while a hint is pending. Which copy gets the ink, where does the hint go, and what can a classmate see?

Sidenote began as an iPad workspace for writing directly on course PDFs and asking for help without losing the page. This offline edition uses a fictional dock, two printings and a second attempt. The iPad canvas displays the first printing, saves strokes and scratch sheets, and previews a text-only local exercise. A Mac command-line check runs the multi-book, search, tutor and export cases.

## Try it

Use a Mac with full Xcode selected and Python 3.11 or newer. The unsigned build also needs XcodeGen. Install the two Python dependencies from an approved local wheel directory or use a provisioned environment. Run from this folder with assertions enabled.

    python3 -m pip install --no-index --find-links "$WHEELS" -r requirements.txt
    python3 -B Tools/example.py tide-sample
    python3 -B Tools/workbook.py check tide-sample/guide.json --pdf tide-sample/tide.pdf

Use a new output directory. Try the last command with second.pdf instead. Expect a mismatch. Leave both files alone and repeat with tide.pdf.

    python3 -B verify.py
    python3 -B verify.py ipad

The first command creates temporary lessons, compiles the Swift checks and inspects the resulting one-page PDF. Look for “PASS tide walk” and “PASS independent PDF inspection”. The second also builds an unsigned generic iPad app in temporary storage and checks its packaged lesson and orientation declarations. Both commands clean up their scratch directories.

## Follow the work

[The walkthrough](examples/Walk.md) follows the sheet through a delayed reply. [Architecture](docs/Architecture.md) maps the Python authoring tools, native Swift decoder, SQLite index and PDF renderer. See [contracts](docs/Contracts.md), [decisions](docs/Decisions.md) and [recovery](runbooks/Recovery.md) for failure behavior.

Only use synthetic data. The exercise runs without a model, network, signing, account, Files permission or pairing. It uses simple drag paths and a synthetic tutor mark. It cannot demonstrate Pencil pressure, live folder access, physical rotation, provider reliability or distribution. The built-in question always returns a fixed exercise. The target is intentionally unsigned.
