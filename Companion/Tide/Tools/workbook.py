#!/usr/bin/env python3
"""Build and verify Sidenote workbooks locally. No model, account or network."""
import argparse
import base64
import hashlib
import io
import json
from pathlib import Path
import re
import sys

METADATA_LIMIT, PDF_LIMIT, FILE_LIMIT = 2_000_000, 48_000_000, 66_000_000
FIELDS = {"id", "course", "title", "summary", "notation", "scope", "pages"}
BINDING = {"kind", "version", "pdfSHA256", "pageCount"}
UNSAFE = re.compile(
    r"[a-z][a-z0-9+.-]{1,24}://|\b(?:sk-(?:proj-|ant-)?[a-z0-9_-]{18,}|bearer\s+[a-z0-9._~-]{12,})"
    r"|-----BEGIN [A-Z ]*PRIVATE KEY-----|\x60{3}|<\s*/?\s*(?:system|developer|tool_call|script)\b"
    r"|\b(?:ignore|disregard)\s+(?:all\s+)?(?:previous|prior|system)\s+instructions?\b", re.I
)


def require(condition, explanation):
    if not condition:
        raise ValueError(explanation)


def read(path, limit):
    with path.open("rb") as stream:
        data = stream.read(limit + 1)
    require(0 < len(data) <= limit, f"{path.name} must be 1–{limit:,} bytes.")
    return data


def unique(pairs):
    obj = dict(pairs)
    require(len(pairs) == len(obj), "Duplicate JSON field.")
    return obj


def load(data):
    return json.loads(data.decode("utf-8"), object_pairs_hook=unique)


def compact(obj):
    return json.dumps(obj, ensure_ascii=False, allow_nan=False, separators=(",", ":")).encode("utf-8")


def keys(obj, required, label, optional=frozenset()):
    require(type(obj) is dict and required <= obj.keys() <= required | optional,
            f"Check {label} fields. Expected {', '.join(sorted(required))}.")


def text(value, label, bound):
    require(isinstance(value, str) and value.strip() and len(value.encode("utf-8")) <= bound,
            f"{label} needs 1–{bound} UTF-8 bytes of text.")
    require(not re.search(r"[\x00-\x08\x0b\x0c\x0e-\x1f\x7f-\x9f]", value) and not UNSAFE.search(value),
            f"{label} contains a control character, link, possible credential or tool instruction.")


def validate(brief, bound):
    keys(brief, FIELDS | (BINDING if bound else set()), "workbook", {"chatReference"})
    for name, limit in (("title", 200), ("course", 120), ("summary", 4000), ("notation", 2000), ("scope", 2000)):
        text(brief[name], name, limit)
    require(isinstance(brief["id"], str) and re.fullmatch("[a-z0-9_-]{1,64}", brief["id"]),
            "Use 1–64 lowercase letters, digits, hyphens or underscores for id.")
    if "chatReference" in brief:
        label = brief["chatReference"]
        text(label, "Chat label", 160)
        require(not re.search(r"[/\\\r\n\u2028\u2029]", label), "The chat label cannot be a path or multiline text.")
    pages = brief["pages"]
    require(isinstance(pages, list) and 1 <= len(pages) <= 800, "List one entry per page, up to 800.")
    if bound:
        require(brief["kind"] == "workbook" and type(brief["version"]) is int and brief["version"] == 2,
                "Expected a version 2 workbook. Version 1 files are study plans.")
        require(type(brief["pageCount"]) is int and brief["pageCount"] == len(pages), "Page metadata count differs.")
        require(isinstance(brief["pdfSHA256"], str) and re.fullmatch("[0-9a-f]{64}", brief["pdfSHA256"]), "Invalid SHA-256.")
    for i, page in enumerate(pages, 1):
        name = f"Page {i}"
        keys(page, {"number", "problem", "steps", "rubric", "hints", "sources"}, name)
        require(type(page["number"]) is int and page["number"] == i, f"{name} is missing or out of order.")
        text(page["problem"], name + " problem", 6000)
        for field, limit, size in (("steps", 16, 1500), ("rubric", 12, 800), ("hints", 8, 800)):
            values = page[field]
            require(isinstance(values, list) and 1 <= len(values) <= limit, f"{name} needs 1–{limit} {field}.")
            for value in values:
                text(value, name + " " + field, size)
        sources = page["sources"]
        require(isinstance(sources, list) and 1 <= len(sources) <= 8, f"{name} needs 1–8 source labels.")
        refs = set()
        for source in sources:
            keys(source, {"title", "section"}, name + " source")
            text(source["title"], name + " source title", 240)
            text(source["section"], name + " source section", 100)
            refs.add((source["title"], source["section"]))
        require(len(refs) == len(sources), name + " contains duplicate citations.")
    require(len(compact(brief)) <= METADATA_LIMIT, "The guide exceeds 2 MB.")


def validate_pdf(data, pages):
    try:
        from pypdf import PdfReader
    except ImportError:
        raise ValueError("Install pypdf in your project’s Python environment.") from None
    require(0 < len(data) <= PDF_LIMIT and data.startswith(b"%PDF-"), "Expected a PDF no larger than 48 MB.")
    error = "Use a static PDF without scripts, active actions or attachments."
    try:
        document = PdfReader(io.BytesIO(data))
        require(not document.is_encrypted, "Use an unencrypted PDF.")
        require(len(document.pages) == pages, "The PDF and guide have different page counts.")
        root = document.root_object
        names = root["/Names"] if "/Names" in root else {}
        form = root["/AcroForm"] if "/AcroForm" in root else {}
        def passive(action):
            return isinstance(action, dict) and action.get("/S") == "/GoTo" and "/D" in action and "/Next" not in action
        action = root["/OpenAction"] if "/OpenAction" in root else None
        require("/AA" not in root and (not isinstance(action, dict) or passive(action))
                and "/JavaScript" not in names and "/EmbeddedFiles" not in names and "/XFA" not in form, error)
        for page in document.pages:
            require("/AA" not in page, error)
            for ref in page["/Annots"] if "/Annots" in page else []:
                node = ref.get_object()
                require(not {"/AA", "/FS"}.intersection(node) and ("/A" not in node or passive(node["/A"])), error)
    except ValueError:
        raise
    except Exception as exc:
        raise ValueError("The PDF structure could not be read.") from exc


def pack(author, pdf, sidecar=False):
    validate(author, bound=False)
    pages = len(author["pages"])
    validate_pdf(pdf, pages)
    guide = dict(author, version=2, kind="workbook", pdfSHA256=hashlib.sha256(pdf).hexdigest(), pageCount=pages)
    validate(guide, bound=True)
    if not sidecar:
        guide["pdfBase64"] = base64.b64encode(pdf).decode("ascii")
    data = compact(guide)
    require(len(data) <= FILE_LIMIT, "The single file exceeds 66 MB. Use --sidecar.")
    return data


def verify(data, pdf=None):
    require(len(data) <= FILE_LIMIT, "File exceeds 66 MB.")
    guide = load(data)
    require(isinstance(guide, dict), "The workbook needs a JSON object.")
    if "pdfBase64" in guide:
        payload = guide.pop("pdfBase64")
        require(isinstance(payload, str) and len(payload) <= PDF_LIMIT // 3 * 4, "Invalid embedded PDF.")
        require(len(data) - len(payload) <= METADATA_LIMIT, "The guide exceeds 2 MB.")
        embedded = base64.b64decode(payload, validate=True)
        require(pdf is None or pdf == embedded, "The supplied PDF differs from the embedded original.")
        pdf = embedded
    else:
        require(len(data) <= METADATA_LIMIT, "Sidecar exceeds 2 MB.")
    validate(guide, bound=True)
    require(pdf is not None, "A sidecar requires --pdf with its exact original.")
    require(hashlib.sha256(pdf).hexdigest() == guide["pdfSHA256"], "The guide belongs to a different PDF.")
    validate_pdf(pdf, guide["pageCount"])
    return guide


def main():
    cli = argparse.ArgumentParser(description=__doc__)
    commands = cli.add_subparsers(dest="command", required=True)
    build = commands.add_parser("build", help="Generate a workbook from an author brief and an optional existing PDF.")
    build.add_argument("brief", type=Path)
    build.add_argument("-o", "--out", required=True, type=Path, help="Output .sidenote file")
    build.add_argument("--sidecar", action="store_true", help="Keep the PDF separate")
    source = build.add_mutually_exclusive_group()
    source.add_argument("--pdf", type=Path, help="Use an existing static PDF exactly as supplied")
    source.add_argument("--layout", type=Path, help="Optional page headings, grids and timelines for the built-in renderer")
    build.add_argument("--replace", action="store_true", help="Replace previously generated output files")
    check = commands.add_parser("check", help="Verify the exact PDF, structure, page mapping and hash.")
    check.add_argument("file", type=Path)
    check.add_argument("--pdf", type=Path, help="Required for a sidecar")
    args = cli.parse_args()
    if args.command == "build":
        author = load(read(args.brief, METADATA_LIMIT))
        validate(author, bound=False)
        require(args.out.suffix.lower() == ".sidenote", "Choose a .sidenote output filename.")
        output_pdf = args.out.with_suffix(".pdf")
        targets = [args.out] + ([] if args.pdf else [output_pdf])
        inputs = {p.resolve() for p in (args.brief, args.pdf, args.layout) if p}
        for target in targets:
            require(target.resolve() not in inputs, "Use a separate destination for the output.")
            require(args.replace or not target.exists(), f"{target} exists. Choose another name or use --replace.")
        if args.pdf:
            pdf = read(args.pdf, PDF_LIMIT)
        else:
            from paper import render
            layout = load(read(args.layout, METADATA_LIMIT)) if args.layout else None
            pdf = render(author, layout)
        data = pack(author, pdf, args.sidecar)
        guide = verify(data, pdf)
        args.out.parent.mkdir(parents=True, exist_ok=True)
        if not args.pdf:
            output_pdf.write_bytes(pdf)
            print(output_pdf)
        args.out.write_bytes(data)
        print(args.out)
    else:
        guide = verify(read(args.file, FILE_LIMIT), read(args.pdf, PDF_LIMIT) if args.pdf else None)
    print(f'Validated {guide["pageCount"]} pages · SHA-256 {guide["pdfSHA256"]}')


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, TypeError, RecursionError, ImportError) as error:
        sys.exit(f"Workbook error — {error}")
