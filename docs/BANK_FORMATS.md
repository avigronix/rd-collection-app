# Bank statement formats (for the parser)

All examples below are **fake** (made-up names and numbers) but follow the exact structure seen in the owner's real HDFC statements (Dec 2026). Do not put real customer data in code or tests.

## 1. HDFC — main bank (current account)

The admin downloads the statement from HDFC net banking as **PDF** (most common), **XLS** or **CSV**. The file may be **password-protected**: the backend first tries the password typed during upload, then the statement password saved in admin settings. If both fail, the app asks the admin for the password. (For HDFC the password is usually the Customer ID — the owner enters it in settings; never hardcode it.)

### Columns (same in PDF and XLS)
Date | Narration | Chq./Ref.No. | Value Dt | Withdrawal Amt. | Deposit Amt. | Closing Balance

- Date format `dd/mm/yy`.
- In XLS the data rows end at a row of asterisks; find the header row by its text.
- In PDF a narration often wraps onto 2–3 lines, and each page repeats the account header block (name, address, branch, "Page No"). The parser must join wrapped lines into one transaction: a new transaction starts with a line that begins with a date `dd/mm/yy`.
- In PDF text, Withdrawal and Deposit columns are not labelled per row. Decide credit vs debit by **closing balance change** (balance went up = credit) or by column x-position (pdfplumber words). Use the balance method as the primary check.
- PDF has today's transactions too (sample generated 06-Dec 16:12 included 06-Dec rows). Older XLS samples ended at the previous day — handle both.
- The last page has a summary line: Opening Balance, Dr Count, Cr Count, Debits, Credits, Closing Bal — use it to verify the parse (credits total must match).

### Narration patterns (credits we care about)

UPI credit:
`UPI-<PAYER NAME>-<masked payer UPI ID>-<payer IFSC>-<UTR 12 digits>-<note>`

Fake examples:
- `UPI-RAMESH KUMAR-******1234@YBL-PUNB0123400-612345678901-PAYMENT FROM PHONE` (no QR code; default note)
- `UPI-SITA DEVI-********56-2@AXL-SBIN0001234-698765432109-641193R1` (paid with our QR → note = code)
- `UPI-MOHD IMRAN-*************0402@OKAXIS-BARB0KASHYA-633700000020-UPI` (note is just "UPI")

Rules:
- The **note is the last part** after the UTR. It is cut at about 20 characters (e.g. `PAYMENT FROM PH` + `ONE` on the next line). Our codes are ≤ 8 characters, so they come complete. A 10-digit mobile number also came complete in HDFC.
- The UTR also appears in the Ref.No. column with leading zeros (`0000612345678901`) — strip zeros and compare.
- The payer name can contain spaces and may wrap; the masked UPI ID always contains `@`.

Debits / other rows to ignore: `ACH D- …` (EMI/auto debit), `UPI-AUTOPAY-…MANDATEEXECUTE`, UPI payments made by the owner (balance goes down), shop/personal transfers (they are credits but not RD → admin marks "RD nahi").

## 2. Axis (owner's other account — optional, phase 2)

XLS columns: SRL NO | Tran Date | CHQNO | PARTICULARS | DR | CR | BAL | SOL. Date `dd-mm-yyyy`.
Particulars: `UPI/P2A/<UTR>/<payer name first ~9 chars>/<payer bank 4 letters>/<note ~6–7 chars>/`.
Fake example: `UPI/P2A/612345678901/RAMESH KU/PUNB/641193R/` → note may be cut to 7 characters; match a code by prefix only if exactly one account matches.

## 3. Jio Payments Bank (seen in tests only)

`UPI/CR/<UTR>/<payer name>/<bank code>/<payer UPI start>/<note first 8 chars>` — not used for collection (payments-bank balance limit), listed for reference.

## 4. Matching order (repeat of root CLAUDE.md 4.4)
1. credits only → 2. UTR exists? skip → 3. note contains a QR code → that account → 4. payer key known → that customer → 5. else "Pehchaan baaki" with suggestion → admin links (saved for next time) or "RD nahi" → 6. same payer + same amount within 2 min → "check karein".
