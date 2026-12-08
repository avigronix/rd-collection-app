# RD Collection App — Project Pack (v2, Mobile App)

Avigronix Technologies · 6 Dec 2026

Is zip me **koi code nahi** hai. Isme woh sab hai jisse VS Code me Claude Code poora project (Flutter app + FastAPI backend) bana sake, aur aap bina Flutter jaane use run kar sako.

## Folder

| Path | Kya hai |
| --- | --- |
| `CLAUDE.md` | Poore project ki guide (dono folder ke common rules, API ka contract). Claude Code isse apne aap padhta hai. |
| `START_PROMPT.md` | Claude Code me paste karne wale prompts, step by step (pehle backend, phir app). |
| `backend/CLAUDE.md` | Backend (FastAPI + PostgreSQL) ki poori guide. Code yahin banega. |
| `app/CLAUDE.md` | Flutter app ki poori guide. Code yahin banega. |
| `docs/SRS.md` | Final requirement (Hinglish). |
| `docs/BANK_FORMATS.md` | HDFC statement (PDF/Excel) ka format, password, milan ke niyam. |
| `docs/UI_NOTES.md` | Rang, font, components, har screen. |
| `docs/ui_design/` | Screens ki images (reference). |

---

## Part A — Ek baar setup (laptop par)

Windows laptop maan ke likha hai. Har step ke baad batayi gayi command chala ke check karo.

### 1. VS Code + Claude Code
1. VS Code install karo (code.visualstudio.com).
2. Extensions (left side, Extensions icon) me install karo: **Claude Code**, **Flutter** (Dart apne aap aa jayega), **Python**.

### 2. Git
- git-scm.com se Git install karo. Check: terminal me `git --version`.

### 3. Python (backend ke liye)
- python.org se Python 3.10 ya usse naya (3.12 bhi chalega) install karo. Install karte waqt **"Add Python to PATH"** tick karo.
- Check: `python --version`

### 4. PostgreSQL (database)
- postgresql.org se PostgreSQL 16 install karo. Install me jo password doge (user `postgres`) use yaad rakho.
- pgAdmin saath me aata hai. Usme ek database banao: naam `rd_collection`.

### 5. Flutter (app ke liye)
1. docs.flutter.dev → Get started → Windows → **Android** chuno. Wahan ke steps follow karo (Flutter SDK download karke `C:\src\flutter` me rakho, aur `C:\src\flutter\bin` ko PATH me jodo).
2. **Android Studio** install karo (Android SDK ke liye). Pehli baar kholke setup complete hone do. Settings → Android SDK → "SDK Tools" me **Android SDK Command-line Tools** tick karo.
3. Terminal me: `flutter doctor --android-licenses` (sab par `y`).
4. Check: `flutter doctor` — Flutter, Android toolchain, VS Code ke aage ✓ aana chahiye. Koi ✗ aaye to uska message Claude Code ko dikha do.

### 6. Phone (app chalane ke liye)
Asli Android phone sabse achha (emulator laptop ko slow kar sakta hai):
1. Phone → Settings → About phone → **Build number** par 7 baar tap → Developer options on.
2. Developer options → **USB debugging** on.
3. USB cable se laptop se jodo, phone par "Allow" dabao.
4. Check: `flutter devices` — aapka phone list me dikhna chahiye.

---

## Part B — Claude Code se banwana

1. Zip unzip karo. Folder `RD_Collection_App` ko VS Code me kholo (File → Open Folder).
2. Left side Claude Code icon kholo.
3. `START_PROMPT.md` khol ke **Prompt 1** copy karke Claude Code me paste karo.
4. Claude har milestone ke baad rukega aur batayega kaise test karna hai. Test karo, sab theek ho to "OK, aage badho" likho. Error aaye to error ka poora text paste kar do.
5. Backend ke saare milestone ke baad **Prompt 2** (app) chalao.

Tip: Claude koi command chalane ki permission maange to padh ke Allow karo.

---

## Part C — Roz chalana (jab code ban jaye)

### Backend chalana
1. VS Code me Terminal → New Terminal.
2. `cd backend`
3. Pehli baar: virtual environment banao aur packages install karo — Claude ne `backend/README.md` me exact commands likhi hongi, wahi follow karo.
4. `.env` file banao (`.env.example` copy karke) aur usme database password bharo.
5. Database tables: `alembic upgrade head`
6. Server chalao: `uvicorn app.main:app --reload --host 0.0.0.0 --port 8000`
7. Browser me `http://localhost:8000/docs` — saari API dikhengi.

### App chalana (phone par)
1. Phone aur laptop **ek hi WiFi** par hon.
2. Laptop ka IP nikalo: terminal me `ipconfig` → "IPv4 Address" (jaise 192.168.1.5).
3. App ki settings file me server address `http://192.168.1.5:8000` daalo (Claude batayega kahan — `app/lib/core/config.dart` jaisi file).
4. Naya terminal: `cd app` → `flutter pub get` → `flutter run`
5. App phone par khulegi. Code badla to terminal me `r` dabao (hot reload).

### APK banana (dost ke phone ke liye)
1. Server asli VPS par ho aur app me uska address ho.
2. `cd app` → `flutter build apk --release`
3. File: `app/build/app/outputs/flutter-apk/app-release.apk` — WhatsApp/USB se phone par bhejo, install karo ("Unknown apps" allow karna padega).

---

## Flutter ki 5 baatein (bas itna samajh lo)

1. **Dart** = Flutter ki language. **Widget** = screen ka har hissa (button, text, list). Ek screen = widgets ka ped.
2. `lib/` folder me saara app code. `main.dart` se app shuru hota hai.
3. `pubspec.yaml` = packages ki list (jaise Python me requirements.txt). Badlo to `flutter pub get`.
4. `flutter run` = phone par chalao. `r` = hot reload, `R` = poora restart.
5. Error aaye to terminal ka laal text Claude ko de do — wahi theek karega.
