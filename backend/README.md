# RD Collection — Backend (FastAPI + PostgreSQL)

Ye server hai jise mobile app use karega. Sab commands **Mac Terminal** ki hain
(VS Code me: Terminal → New Terminal).

## 1. Ek baar setup

Zaroori: Python 3.10 ya usse naya (server 3.10 par chalta hai) aur PostgreSQL 16 (Homebrew se).

```bash
# Check
python3 --version             # 3.10 ya usse upar aana chahiye
psql --version                # psql (PostgreSQL) 16.x
pg_isready                    # "accepting connections" aana chahiye

# Agar nahi hain:
brew install python@3.12 postgresql@16
brew services start postgresql@16
```

Phir backend folder me:

```bash
cd backend
createdb rd_collection                     # database banao (ek hi baar)
python3 -m venv .venv                      # virtual environment (packages ka alag dabba)
source .venv/bin/activate                  # isse chalu karo — line ke aage (.venv) dikhega
pip install -r requirements.txt            # packages install
cp .env.example .env                       # settings file banao, phir .env kholke values bharo
alembic upgrade head                       # database me saari tables banao
python -m app.create_admin                 # pehla admin (owner) banao — naam, mobile, password poochega
```

`.env` me kya bharna hai:
- `DATABASE_URL` — Mac par Homebrew PostgreSQL me password nahi hota, to:
  `postgresql+psycopg://<mac_username>@localhost:5432/rd_collection`
  (`<mac_username>` = Terminal me `whoami` ka jawab)
- `JWT_SECRET`, `FERNET_KEY` — `.env.example` me likhi command chala ke bano.
- `.env` kabhi kisi ko mat bhejo, git me mat daalo.

## 2. Roz chalana

```bash
cd backend
source .venv/bin/activate
uvicorn app.main:app --reload --host 0.0.0.0 --port 8000
```

Browser me:
- http://localhost:8000/docs — saari API (yahin se test kar sakte ho)
- http://localhost:8000/api/health — `{"status":"ok","db":"ok",...}` aana chahiye

Band karna: Terminal me `Ctrl + C`.

### /docs me login karke API chalana
Har request me 2 cheezein jaati hain: **token** (login se milta hai) aur **X-Device-Id** (phone ki pehchaan).
1. `POST /api/auth/login` → Try it out → `X-Device-Id` me kuch bhi likho (jaise `laptop-1`), body me mobile + password → Execute.
2. Response se `access_token` copy karo.
3. Upar **Authorize** button → token paste → Authorize.
4. Ab baaki API chalao — har baar `X-Device-Id` me wahi `laptop-1` likhna.

Login ke niyam:
- Admin / vasuli wala: mobile + password. Customer: mobile + 4 digit PIN.
- 5 baar galat → 15 minute lock.
- Vasuli wala banate hi login kar sakta hai (phone approval nahi). `GET /api/users?role=collector` me har vasuli wale ka aakhri sync + phone me baaki entry.
- Admin user ko block kare → turant login + har request reject ("Account active nahi hai. Admin se contact karein.").
- Admin password reset kare → us user ke purane login band; agli login par `POST /api/auth/change-password` zaroori.

## 3. Tests

```bash
cd backend
source .venv/bin/activate
pytest -q
```

Tests database me koi data nahi chhodte (har test ke baad sab undo).

### End-to-end test (asli server, alag database)
```bash
python -m tests.e2e_full_day
```
Ye `rd_collection_e2e` naam ka **alag** database banata hai (har baar naya), server chala ke poora din chalata hai
(entry, sync, ek saath 5 phone, band account, naya phone, password reset, alerts, HDFC statement milan, message, handover, customer app + shikayat, Post Office, reports, khata link, 250 khate par speed).
Aapka asli database nahi chhuta. Aakhir me `SAB THEEK: end-to-end test pass ✅` aana chahiye.

### Asli HDFC statement check karna (kuch save nahi hota)
```bash
python -m app.logic.statement_reader ~/Downloads/statement.pdf PASSWORD
```
Sirf ginti dikhti hai (kitne transaction, kitne credit, kul jama, period). Credit total bank ke
"Statement Summary" se milna chahiye. Na mile to `WARNING` dikhega — wo file (naam/number chhupa ke) developer ko bhejein.

## 4. Table badalni ho (developer ke liye)

1. `app/models.py` me badlav karo.
2. `alembic revision --autogenerate -m "kya badla"` → `migrations/versions/` me nayi file banegi, ek baar padh lo.
3. `alembic upgrade head`

## 5. Files kya karti hain

| File | Kaam |
| --- | --- |
| `app/main.py` | Server shuru, CORS, GZip, error handling, health check |
| `app/config.py` | `.env` se settings padhna |
| `app/db.py` | Database connection |
| `app/models.py` | Saari tables (ek hi file) |
| `app/schemas.py` | API ke request/response ka shape |
| `app/crud.py` | Common DB functions: get, list (pagination ke saath), count, sum, create, update, soft delete, upsert_by_client_id, add_audit |
| `app/auth.py` | Password/PIN hash, token, 5-galat-lock, phone check, `get_current_user`, `require_role` |
| `app/create_admin.py` | Pehla admin banane ki command |
| `app/routers/auth.py` | Login, refresh, me, set-pin, verify-pin |
| `app/routers/users.py` | Admin: vasuli wale banana, block/unblock, password reset |
| `app/routers/customers.py` | Customer: list/search, banana, badalna, hatana, ghar ki GPS, customer ka PIN |
| `app/routers/accounts.py` | RD account: list, banana (QR code apne aap), badalna, QR regenerate, QR ka UPI link |
| `app/logic/qr_code.py` | QR code ka niyam (641193R1, takrav par S/T...) aur UPI link |
| `app/logic/dates.py` | Mahine jodna, maturity (opening + 5 saal), India ka "aaj" |
| `app/logic/allocation.py` | Paisa bharne ka niyam: roz ka due, mahine ka shesh, aaj → pichhla → aage, defaulted |
| `app/routers/visits.py` | Visit: "Online (QR) diya" (dava) / "Nahi diya" (₹0) |
| `app/routers/sync.py` | Phone sync: push (entries bhejo) aur pull (badla hua data lo) |
| `app/routers/reports.py` | Admin Alerts (flag wali entries); baaki reports B8 me |
| `app/routers/payments.py` | Entry: nayi (dobara aaye to ek hi), preview, list, admin edit/delete (wajah ke saath) |
| `app/logic/statement_reader.py` | Statement file kholna: PDF / XLS / XLSX / CSV, password wali bhi |
| `app/logic/hdfc_parser.py` | HDFC statement se transaction nikalna (header text se dhoondta hai), UPI narration se naam/bank/UTR/note |
| `app/logic/matching.py` | Online milan: UTR pehle se → chhodo; QR code → account; pehchana bhejne wala → customer; vasuli wale ka "Online diya" → account; baaki "Pehchaan baaki" + naam se sujhav |
| `app/logic/messages.py` | Message templates (default text), {naam} jaise khane bharna, kab kaunsa message banta hai, WhatsApp/SMS link |
| `app/routers/messages.py` | Admin: Message baaki list + tabs ki ginti, bheja / chhodo, "Reminder banao" |
| `app/routers/handovers.py` | Vasuli wala: haath me cash, handover maango. Admin: confirm (asal me kitna mila) / reject |
| `app/routers/me.py` | Customer app: mere account, calendar, entries, QR, shikayat. Admin: shikayat list + jawab |
| `app/routers/settings.py` | Admin Settings: UPI ID, payee naam, statement password, Sunday chhodo, alerts, templates |
| `app/logic/post_office.py` | Post Office: ready/kam aaya, default fee (₹100 par ₹1 har late mahina), lagatar 3 mahine late |
| `app/routers/post_office.py` | Admin: Ready list (Agent Portal, CSV), kam aaya, warning, 3 saal poore, jama form, jama hatao |
| `app/logic/reports.py` + `app/routers/reports.py` | Alerts, dashboard, roz/mahine vasooli, har vasuli wala (+ din ka map), baaki wale, growth, audit log |
| `app/routers/share.py` | Bina login "khata dekho" link `/s/...` (sada phone wale ko SMS me) |
| `deploy/` | VPS: systemd service, Nginx config, roz backup script |
| `app/routers/statements.py` | Admin: statement upload, tabs (Pehchaan baaki / Jude hue / RD nahi), jodo, RD nahi, wapas lo, din band ✓, pehchane bhejne wale |
| `migrations/` | Alembic — database tables ka version |
| `tests/` | pytest tests |

## 6. Server (VPS) par deploy

Ubuntu 22.04 ya 24.04 VPS (Python 3.10 ya upar pehle se aata hai), ek domain (jaise `rd.example.in`) jiska A record VPS ke IP par ho. Har command VPS par
(`ssh root@<VPS-IP>`). Files: `deploy/` folder.

### 6.1 Ek baar setup
```bash
# 1. Software
sudo apt update && sudo apt install -y python3-venv postgresql nginx certbot python3-certbot-nginx git

# 2. Alag user (root se app nahi chalate)
sudo adduser --disabled-password --gecos "" rdapp

# 3. Database (password apna lamba random rakhein; kahin likh ke na chhodein)
sudo -u postgres psql -c "CREATE USER rdapp WITH PASSWORD 'YAHAN_LAMBA_PASSWORD';"
sudo -u postgres psql -c "CREATE DATABASE rd_collection OWNER rdapp;"

# 4. Code + venv
sudo -u rdapp -i
git clone <aapka-repo-url> RD_Collection_App      # ya laptop se scp/rsync
cd RD_Collection_App/backend
python3 -m venv .venv && .venv/bin/pip install -r requirements.txt

# 5. .env (laptop wali copy NAHI — naye secret banayein)
cp .env.example .env && nano .env
#   DATABASE_URL=postgresql+psycopg://rdapp:YAHAN_LAMBA_PASSWORD@localhost:5432/rd_collection
#   JWT_SECRET=...   FERNET_KEY=...   (commands .env.example me likhi hain)
#   CORS_ORIGINS=https://rd.example.in      PUBLIC_URL=https://rd.example.in
chmod 600 .env

# 6. Tables + pehla admin
.venv/bin/alembic upgrade head
.venv/bin/python -m app.create_admin
exit
```
⚠️ `FERNET_KEY` kho gaya to saved statement password dobara daalna padega. `.env` ki ek copy surakshit jagah rakhein.

### 6.2 Hamesha chalu rakhna (systemd) + HTTPS (Nginx)
```bash
cd /home/rdapp/RD_Collection_App/backend
sudo cp deploy/rd-api.service /etc/systemd/system/
sudo systemctl daemon-reload && sudo systemctl enable --now rd-api
sudo systemctl status rd-api            # "active (running)" dikhna chahiye

sudo cp deploy/nginx-rd.conf /etc/nginx/sites-available/rd   # andar domain badlein
sudo ln -s /etc/nginx/sites-available/rd /etc/nginx/sites-enabled/rd
sudo nginx -t && sudo systemctl reload nginx
sudo certbot --nginx -d rd.example.in   # HTTPS (free, apne aap renew)
sudo ufw allow OpenSSH && sudo ufw allow 'Nginx Full' && sudo ufw enable
```
Check: browser me `https://rd.example.in/api/health` → `"status":"ok"`.

### 6.3 Roz backup
```bash
sudo -u rdapp crontab -e
# ye line jodein (roz raat 2:30):
30 2 * * * /home/rdapp/RD_Collection_App/backend/deploy/backup.sh
```
Backup wapas lagana (sirf zaroorat par): `pg_restore --clean -d rd_collection /home/rdapp/backups/rd_YYYY-MM-DD.dump`
Hafte me ek baar ek backup VPS se bahar copy karein: `scp root@<VPS-IP>:/home/rdapp/backups/rd_*.dump .`

### 6.4 Naya code lagana (update)
```bash
sudo -u rdapp -i
cd RD_Collection_App && git pull && cd backend
.venv/bin/pip install -r requirements.txt
.venv/bin/alembic upgrade head
exit
sudo systemctl restart rd-api
```
Logs dekhna: `sudo journalctl -u rd-api -n 100 --no-pager`

### 6.5 Production me dhyan
- `/docs` page production me bhi khulta hai par login ke bina kuch nahi hota. Band karna ho to bataiye.
- `CORS_ORIGINS` me `*` nahi, apna domain. `PUBLIC_URL` sahi ho, warna SMS ka "khata" link galat banega.
- Roz ka koi job/cron (backup ke alawa) nahi chahiye: status, baaki, defaulted sab padhte waqt hisaab se nikalta hai.
