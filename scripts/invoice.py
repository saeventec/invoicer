"""Invoice helper. Run it through mise:

  mise run new            Create next month's invoice in private/invoices
  mise run build [file]   Build a PDF (default: latest invoice in private)
"""

import json
import subprocess
import sys
from datetime import date
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
PRIVATE = ROOT / "private"


def read_json(path):
    return json.loads(Path(path).read_text(encoding="utf-8"))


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

    files = list((PRIVATE / "invoices").glob("*.json"))
    if not files:
        sys.exit("No invoices in private/invoices. Copy example/ to private/ first (see README).")
    return max(files, key=order)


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

    path = PRIVATE / "invoices" / f"{invoice['period']}.json"
    if path.exists():
        sys.exit(f"{path.relative_to(ROOT)} already exists")
    path.write_text(json.dumps(invoice, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
    print(f"Created {path.relative_to(ROOT)}: fill in the hours and check the payment details")


def build(file):
    data_dir = file.parent.parent
    name = file_name(read_json(file), read_json(data_dir / "profile.json"))
    out = data_dir / "output" / f"{name}.pdf"
    out.parent.mkdir(exist_ok=True)

    result = subprocess.run([
        "typst", "compile",
        "--root", ROOT,
        "--font-path", ROOT / "fonts",
        "--input", f"dir={data_dir.relative_to(ROOT).as_posix()}",
        "--input", f"invoice={file.stem}",
        "--input", f"title={name}",
        ROOT / "template" / "invoice.typ", out,
    ])
    if result.returncode:
        sys.exit(1)
    print(f"Built {out.relative_to(ROOT)}")


if __name__ == "__main__":
    command, *args = sys.argv[1:] or [""]
    if command == "new":
        new()
    elif command == "build":
        build(Path(args[0]).resolve() if args else latest_invoice())
    else:
        sys.exit(__doc__)
