"""A local, printable write-on layout. Tutor answers never reach these pages."""
from io import BytesIO
from pathlib import Path


def render(brief, layout=None):
    import reportlab
    from reportlab.lib.colors import HexColor
    from reportlab.pdfbase import pdfmetrics
    from reportlab.pdfbase.ttfonts import TTFont
    from reportlab.pdfgen import canvas

    pages = brief["pages"]
    if layout is None:
        layout = [{} for _ in pages]
    if not isinstance(layout, list) or len(layout) != len(pages):
        raise ValueError("Provide one layout object per page.")
    # Prefer a matched local serif and sans pair. Validate glyph coverage so
    # the stock renderer never silently substitutes boxes in a formula.
    choices = [
        (Path("/System/Library/Fonts/Supplemental"), ["Georgia", "Georgia Bold", "Arial", "Arial Bold"]),
        (Path("/usr/share/fonts/truetype/dejavu"), ["DejaVuSerif", "DejaVuSerif-Bold", "DejaVuSans", "DejaVuSans-Bold"]),
        (Path(reportlab.__file__).parent / "fonts", ["Vera", "VeraBd", "Vera", "VeraBd"]),
    ]
    folder, names = next((p, names) for p, names in choices if all((p / (s + ".ttf")).exists() for s in names))
    for family, name in zip(("Book", "BookBold", "Label", "LabelBold"), names):
        pdfmetrics.registerFont(TTFont(family, str(folder / (name + ".ttf"))))

    navy, accent, ink = "#1B324B", "#A3462A", "#1C3047"
    quiet, light, grid, dot = "#465F70", "#F2F6F6", "#B5C9CC", "#B9CDD1"
    white = "#FFFDF8"
    buffer = BytesIO()
    c = canvas.Canvas(buffer, pagesize=(612, 792), invariant=1, pageCompression=1)
    c.setTitle(brief["title"])
    c.setAuthor("Sidenote")

    def line(x, y, x2, y2, color=grid, weight=.6):
        c.setStrokeColor(HexColor(color))
        c.setLineWidth(weight)
        c.line(x, 792 - y, x2, 792 - y2)

    def rect(x, y, w, h, color, radius=0):
        c.setFillColor(HexColor(color))
        c.roundRect(x, 792 - y - h, w, h, radius, fill=1, stroke=0)

    def text(x, y, string, size=11, font="Label", color=navy, align="left", width=528):
        if not isinstance(string, str) or not string.strip():
            raise ValueError("Use nonempty plain text for each layout label.")
        missing = {s for s in string if ord(s) not in pdfmetrics.getFont(font).face.charWidths}
        if missing:
            raise ValueError(f"Unavailable glyphs {sorted(missing)} in {font}. Supply a typeset PDF with --pdf.")
        if pdfmetrics.stringWidth(string, font, size) > width + .2:
            raise ValueError(f'Label “{string[:40]}” is too wide. Shorten it or supply a custom PDF.')
        c.setFillColor(HexColor(color))
        c.setFont(font, size)
        {"center": c.drawCentredString, "right": c.drawRightString, "left": c.drawString}[align](x, 792 - y, string)

    def wrap(string, size, font, width):
        lines = []
        for paragraph in string.splitlines():
            current = ""
            for word in paragraph.split():
                candidate = (current + " " + word).strip()
                if current and pdfmetrics.stringWidth(candidate, font, size) > width:
                    lines.append(current)
                    current = word
                else:
                    current = candidate
            if current:
                lines.append(current)
        return lines

    for page, decoration in zip(pages, layout):
        n = page["number"]
        if not isinstance(decoration, dict) or set(decoration) - {"heading", "context", "columns", "timeline", "work"}:
            raise ValueError(f"Unexpected layout data on page {n}.")
        rect(0, 0, 612, 792, white)
        text(42, 45, "Side", 17, "BookBold")
        text(42 + pdfmetrics.stringWidth("Side", "BookBold", 17), 45, "note", 17, "BookBold", accent)
        text(570, 44, f'{brief["course"]}    /    {brief["title"]}', 11.5, "LabelBold", quiet, "right", 398)
        line(42, 62, 570, 62)
        rect(42, 84, 37, 27, navy, 6)
        text(60.5, 103, f"{n:02d}", 13, "LabelBold", white, "center", 31)
        text(92, 105, decoration.get("heading", "Practice"), 22, "BookBold", width=478)
        y = 146
        for row in wrap(page["problem"], 16.4, "Book", 528):
            text(42, y, row, 16.4, "Book", ink)
            y += 24
        context = decoration.get("context")
        if context:
            y += 3
            for row in wrap(context, 11.8, "Label", 520):
                text(42, y, row, 11.8, "Label", quiet)
                y += 17
        y += 13
        columns, end = decoration.get("columns"), decoration.get("timeline")
        if columns is not None and end is not None:
            raise ValueError("Choose a comparison table or a timeline on each page.")
        if columns is not None:
            if not isinstance(columns, list) or not 2 <= len(columns) <= 4:
                raise ValueError("A table uses 2–4 labels.")
            w = 528 / len(columns)
            rect(42, y, 528, 29, light, 5)
            for i, value in enumerate(columns):
                text(54 + i * w, y + 19.5, value, 11.5, "BookBold", navy, width=w-23)
                if i:
                    line(42 + i * w, y, 42 + i * w, y+106)
            line(42, y+29, 570, y+29)
            line(42, y+106, 570, y+106)
            y += 134
        if end is not None:
            if type(end) is not int or not 2 <= end <= 24:
                raise ValueError("A timeline needs between 2 and 24 intervals.")
            text(42, y+6, "PROCESSOR TIMELINE", 10, "LabelBold", accent)
            y += 62
            rect(46, y, 520, 64, light)
            for tick in range(end+1):
                x = 46 + tick * 520/end
                line(x, y-5, x, y+70, grid if 0 < tick < end else quiet)
                text(x, y+85, str(tick), 10, "Label", quiet, "center", 20)
            line(46, y, 566, y, quiet)
            line(46, y+64, 566, y+64, quiet)
            y += 117
        work = decoration.get("work", "Show your reasoning.")
        text(42, y+6, work, 12, "LabelBold", accent)
        if y > 510:
            raise ValueError(f"Page {n} needs more writing space. Shorten the prompt or supply a custom PDF.")
        c.setFillColor(HexColor(dot))
        for yy in range(y+32, 722, 16):
            for x in range(44, 571, 16):
                c.circle(x, 792-yy, .72, fill=1, stroke=0)
        line(42, 739, 570, 739)
        sources = page["sources"]
        label = sources[0]["title"] + "   /   " + ", ".join(r["section"] for r in sources if r["title"] == sources[0]["title"])
        if len({r["title"] for r in sources}) > 1 or pdfmetrics.stringWidth(label, "Label", 10) > 422:
            label = f'{len(sources)} course references in the workbook guide'
        text(42, 761, label, 10, "Label", quiet, width=422)
        text(570, 761, f"{n:02d}   /   {len(pages):02d}", 10, "LabelBold", quiet, "right", 87)
        c.showPage()
    c.save()
    return buffer.getvalue()
