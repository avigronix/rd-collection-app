"""Open a bank statement file: PDF / XLS / XLSX / CSV, with or without password.
Returns either PDF pages (words with x positions) or table rows. Bank-specific reading is in hdfc_parser.py.
Passwords are NEVER printed or logged.

Check a real file on your own laptop (nothing is saved or sent):
    python -m app.logic.statement_reader <file> [password]
"""
import csv
import io
from dataclasses import dataclass, field

MAX_BYTES = 10 * 1024 * 1024
PASSWORD_REQUIRED = "password_required"


class StatementError(ValueError):
    """code: password_required | unknown_format | too_big. message: shown to admin."""

    def __init__(self, code: str, message: str):
        self.code = code
        super().__init__(message)


@dataclass
class Opened:
    kind: str  # "pdf" | "table"
    pages: list = field(default_factory=list)  # pdf: [[{text, x0, x1, top}, ...], ...]
    rows: list = field(default_factory=list)  # table: [[cell, ...], ...]
    password_used: bool = False


def first_lines(opened: Opened, n: int = 6) -> list[str]:
    """For the 'format samajh nahi aaya' message."""
    if opened.kind == "table":
        return [" | ".join(str(c) for c in row if c not in (None, ""))[:150] for row in opened.rows[:n]]
    lines = []
    for words in opened.pages[:1]:
        for line in group_lines(words)[:n]:
            lines.append(" ".join(w["text"] for w in line)[:150])
    return lines


def group_lines(words: list[dict], tolerance: float = 3) -> list[list[dict]]:
    """PDF words -> lines (same height on page), each line left to right."""
    lines: list[list[dict]] = []
    for w in sorted(words, key=lambda w: (w["top"], w["x0"])):
        if lines and abs(lines[-1][0]["top"] - w["top"]) <= tolerance:
            lines[-1].append(w)
        else:
            lines.append([w])
    return [sorted(line, key=lambda w: w["x0"]) for line in lines]


# ---------------------------------------------------------------- open by type


def _open_pdf(data: bytes, passwords: list[str]) -> Opened:
    import pdfplumber
    from pypdf import PdfReader

    reader = PdfReader(io.BytesIO(data))
    password = ""
    if reader.is_encrypted:
        for pw in passwords:
            if pw and reader.decrypt(pw):
                password = pw
                break
        else:
            raise StatementError(PASSWORD_REQUIRED, "Statement par password hai. Sahi password daalein.")
    pages = []
    with pdfplumber.open(io.BytesIO(data), password=password) as pdf:
        for page in pdf.pages:
            pages.append([{"text": w["text"], "x0": w["x0"], "x1": w["x1"], "top": w["top"]}
                          for w in page.extract_words(keep_blank_chars=False)])
    return Opened(kind="pdf", pages=pages, password_used=bool(password))


def _xlsx_rows(data: bytes) -> list[list]:
    import openpyxl

    wb = openpyxl.load_workbook(io.BytesIO(data), read_only=True, data_only=True)
    return [list(row) for row in wb.worksheets[0].iter_rows(values_only=True)]


def _xls_rows(data: bytes) -> list[list]:
    import xlrd

    book = xlrd.open_workbook(file_contents=data)
    sheet = book.sheet_by_index(0)
    rows = []
    for r in range(sheet.nrows):
        row = []
        for c in range(sheet.ncols):
            cell = sheet.cell(r, c)
            if cell.ctype == xlrd.XL_CELL_DATE:
                row.append(xlrd.xldate.xldate_as_datetime(cell.value, book.datemode))
            else:
                row.append(cell.value)
        rows.append(row)
    return rows


def _open_ole(data: bytes, passwords: list[str]) -> Opened:
    """Old .xls, or any password-protected Excel (both are 'OLE' files)."""
    import msoffcrypto

    office = msoffcrypto.OfficeFile(io.BytesIO(data))
    used = False
    if office.is_encrypted():
        for pw in passwords:
            if not pw:
                continue
            try:
                office = msoffcrypto.OfficeFile(io.BytesIO(data))
                office.load_key(password=pw)
                out = io.BytesIO()
                office.decrypt(out)
                data, used = out.getvalue(), True
                break
            except Exception:  # wrong password
                continue
        else:
            raise StatementError(PASSWORD_REQUIRED, "Excel par password hai. Sahi password daalein.")
    rows = _xlsx_rows(data) if data[:2] == b"PK" else _xls_rows(data)
    return Opened(kind="table", rows=rows, password_used=used)


def _csv_rows(data: bytes) -> list[list]:
    for encoding in ("utf-8-sig", "latin-1"):
        try:
            text = data.decode(encoding)
            break
        except UnicodeDecodeError:
            continue
    return [row for row in csv.reader(io.StringIO(text))]


def open_statement(data: bytes, passwords: list[str | None]) -> Opened:
    """Detect the file type from its first bytes (not the name) and open it.
    passwords: tried in order (typed now, then saved in settings)."""
    if len(data) > MAX_BYTES:
        raise StatementError("too_big", "File 10 MB se badi hai")
    pws = [p for p in passwords if p]
    if data[:5] == b"%PDF-":
        return _open_pdf(data, pws)
    if data[:8] == bytes.fromhex("D0CF11E0A1B11AE1"):
        return _open_ole(data, pws)
    if data[:2] == b"PK":
        return Opened(kind="table", rows=_xlsx_rows(data))
    if b"\x00" in data[:1000]:
        raise StatementError("unknown_format", "Ye file PDF / Excel / CSV nahi lagti")
    return Opened(kind="table", rows=_csv_rows(data))


if __name__ == "__main__":  # quick local check of a real statement (prints only a summary)
    import sys

    from app.logic.hdfc_parser import parse

    path, pw = sys.argv[1], (sys.argv[2] if len(sys.argv) > 2 else None)
    opened = open_statement(open(path, "rb").read(), [pw])
    parsed = parse(opened)
    credits = [t for t in parsed.txns if t.credit]
    print(f"Type: {opened.kind} | transactions: {len(parsed.txns)} | credits: {len(credits)} "
          f"= {sum(t.amount for t in credits)} | period: {parsed.period_from} - {parsed.period_to}")
    for w in parsed.warnings:
        print("WARNING:", w)
