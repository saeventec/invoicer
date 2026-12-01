"""Invoice helper. Run it through mise:

  mise run new            Create next month's invoice in the data folder
  mise run build [name]   Build a PDF, e.g. "2026-06" (default: latest invoice)

The data folder is INVOICER_DATA (set it in .env), or private/ by default.
"""

import json
import os
import subprocess
import sys
from datetime import date
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
DATA = ROOT / os.environ.get("INVOICER_DATA", "private")


def read_json(path):
    return json.loads(Path(path).read_text(encoding="utf-8"))


def show(path):
    """Path for messages: relative to the project when inside it."""
    return path.relative_to(ROOT) if path.is_relative_to(ROOT) else path


def first_day(period):
    """'2026-06' -> date(2026, 6, 1)"""
    year, month = map(int, period.split("-"))
    return date(year, month, 1)


def next_month(day):
    return date(day.year + day.month // 12, day.month % 12 + 1, 1)


def latest_invoice():
    def order(file):
        invoice = read_json(file)
        return invoice["period"], invoice["number"], invoice.get("revision", 1)

    files = list((DATA / "invoices").glob("*.json"))
    if not files:
        sys.exit(f"No invoices in {show(DATA / 'invoices')}. Copy example/ there first (see README).")
    return max(files, key=order)


def find_invoice(name):
    """A file path, or an invoice name in the data folder: '2026-06' -> invoices/2026-06.json"""
    path = Path(name)
    if not path.is_file():
        path = DATA / "invoices" / f"{path.stem}.json"
    if not path.is_file():
        sys.exit(f"Invoice not found: {name}")
    return path.resolve()


def file_name(invoice, profile):
    """e.g. Invoice-Jane-2026-Jun-000006-V2"""
    month = first_day(invoice["period"]).strftime("%Y-%b")
    name = f"Invoice-{profile['fileLabel']}-{month}-{invoice['number']:06d}"
    revision = invoice.get("revision", 1)
    return f"{name}-V{revision}" if revision > 1 else name


def new():
    last = read_json(latest_invoice())
    period = next_month(first_day(last["period"]))
    invoice = {
        "number": last["number"] + 1,
        "period": period.strftime("%Y-%m"),
        "issueDate": next_month(period).isoformat(),
        "client": last["client"],
        "payment": last["payment"],
        "items": [{**item, "hours": 0} if "hours" in item else item for item in last["items"]],
    }

    path = DATA / "invoices" / f"{invoice['period']}.json"
    if path.exists():
        sys.exit(f"{show(path)} already exists")
    path.write_text(json.dumps(invoice, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    print(f"Created {show(path)}: fill in the hours and check the payment details")


def build(file):
    data_dir = file.parent.parent
    name = file_name(read_json(file), read_json(data_dir / "profile.json"))
    out = data_dir / "output" / f"{name}.pdf"
    out.parent.mkdir(exist_ok=True)

    # The template is passed on stdin ("-") so the data folder can be Typst's root,
    # wherever it is. Typst can then read only files inside the data folder.
    result = subprocess.run([
        "typst", "compile",
        "--root", data_dir,
        "--font-path", ROOT / "fonts",
        "--input", f"invoice={file.stem}",
        "--input", f"title={name}",
        "-", out,
    ], input=(ROOT / "template" / "invoice.typ").read_bytes())
    if result.returncode:
        sys.exit(1)
    print(f"Built {show(out)}")


if __name__ == "__main__":
    command, *args = sys.argv[1:] or [""]
    if command == "new":
        new()
    elif command == "build":
        build(find_invoice(args[0]) if args else latest_invoice())
    else:
        sys.exit(__doc__)
