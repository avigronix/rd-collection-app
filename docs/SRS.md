# RD Collection App — SRS v2 (Mobile App)

Avigronix Technologies · Final · 6 Dec 2026

## 1. Overview

Post Office RD agent ke liye Android mobile app (Flutter) + server (FastAPI + PostgreSQL). Vasuli wala gaon me **bina net** entry karega, aur net/WiFi milte hi sab server pe sync ho jayega. Admin ko har rupaye ka hisaab, har vasuli wale ki tracking aur analytics milega. Customer apna khata khud dekh sakega.

| Vishay | Decision |
| --- | --- |
| App | Flutter Android app, ek hi app me 3 role (Admin, Vasuli wala, Customer) |
| Backend | FastAPI + PostgreSQL, Avigronix server par |
| Offline | Vasuli wala aur Admin bina net entry kar sakte hain; net aate hi auto sync |
| Online payment | Gateway nahi. Har RD account ka alag UPI QR (unique code note me); HDFC current account ka statement upload karke milan |
| QR code | Mobile ke aakhri 6 digit + R1/R2/R3, max 8 akshar, poore system me unique |
| Zyada/kam paisa | Aaj ka pehle; zyada ho to pichhla baaki, phir agle din; kam ho to aaj ka baaki dikhe |
| Message | Customer ko WhatsApp/SMS phone se, bina paid API; raseed + message kaafi (sign nahi) |
| Customer login | Mobile number + 4 digit PIN, sirf dekh sakta hai |
| Post office | Koi bhi post office ho sakta hai |
| Cash limit / sync alert | Nahi (net milte hi sync) |
| Nikasi/loan record, commission | Nahi / abhi nahi |

Scale: ~160 customer, ~200+ RD account, 2+ vasuli wale, roz ~150 entry.

## 2. Roles aur login

| Role | Login | Kya kar sakta hai | Kya nahi |
| --- | --- | --- | --- |
| Admin (owner) | Mobile + password, phir app me 4 digit PIN | Sab: customer, RD account, vasuli wale, entry, edit, milan, statement upload, message, report, Post Office, settings | — |
| Vasuli wala | Mobile + password (admin banayega), phir PIN; ek registered phone | Apne assigned customer dekhna, cash entry, apna cash-in-hand, handover maangna | Entry delete/edit, doosre customer, report, export |
| Customer | Mobile + 4 digit PIN (admin pehli baar deta hai, customer badal sakta hai) | Apne RD account, har entry (kisne li, kab, cash/online), baaki, QR dekhna; "Shikayat" | Kuch badalna |

- Aadhaar ke aakhri 4 digit login ke liye nahi (bahut log jaante hain); sirf pehchaan ke liye optional save.
- Sada phone wale customer ko message me read-only statement link.
- 5 galat PIN → 15 minute lock. Admin kisi bhi user/phone ko turant block kar sakta hai.
- Phone approval nahi (owner ka faisla, 08-12-2026): admin vasuli wala banaye, wo turant kisi bhi phone se login kar le. Rokna ho to admin **Block** kare — turant login/har request band ("Account active nahi hai. Admin se contact karein.").
- Password reset (kam se kam 6 akshar): us user ke saare purane login turant band, agli login par naya password set karna zaroori.
- Roz ka amount > 0 aur monthly se zyada nahi. Roz × 30 < monthly ho to sirf warning: "Is hisaab se mahina poora nahi hoga".

## 3. Customer, RD account aur QR

**Customer:** naam, mobile (unique), gaon/address, ghar ki GPS location (vasuli wala ek baar save kare), Aadhaar aakhri 4 (optional; Aadhaar scan se bhara jaata hai, sirf aakhri 4 digit save — poora number aur photo kabhi save nahi), photo (optional), vasuli wala, WhatsApp/SMS, RD passbook kiske paas, SB account hai/nahi + no. + passbook kiske paas.

**RD account:** Post Office RD no. (12 digit), ASLAAS no., post office ka naam (koi bhi), monthly amount, roz ka amount, opening date, maturity, status, **kisht pehle jama** (app se pehle khule purane khate: itne mahine jama maane jaate hain, due agle mahine se). Ek customer ke kai account; khata badhane par naya account, purana chalta rahega. Post Office me khata aam taur par 3 saal (36 kisht) baad band karwaya jaata hai; status "closed" karte hi khata app ki saari list se hat jaata hai (data record me rehta hai).

**QR code:** mobile ke aakhri 6 digit + R + account number → `641193R1`, `641193R2`. 8 akshar (bank note me poora aata hai). Do customer ke 6 digit same → doosre ka `S` (641193S1), phir `T`. Account ki koi limit nahi: R9 ke baad agla khaali letter (641193R9 → 641193S1). Code kabhi nahi badalta. QR = owner ki UPI ID (HDFC current account se judi) + code note me + amount khaali. App QR card print/WhatsApp kar sakti hai; kisi ek payment ke liye screen par amount + code wala QR bhi.

## 4. Entry aur paisa bharne ka niyam

Har entry: amount, cash/online, kisne liya, paisa kab mila, kis din/mahine ka (default aaj).

| Roz ₹500, aaj diya | Kya hoga |
| --- | --- |
| ₹500 | Aaj poora |
| ₹600 | Aaj poora; ₹100 pichhle baaki din me (sabse purana pehle); baaki nahi to kal me advance |
| ₹400 | Aaj adhoora, ₹100 baaki |
| ₹200 cash + ₹300 online | Aaj poora |
| ₹150 + 100 + 50 + 200 | Aaj poora |

Kram: aaj → pichhle baaki (opening date tak, purana pehle) → aage (agle mahine ke end tak; 6 Dec ki entry → 31 Jan tak). Admin din/mahina khud chun sakta hai (back date bhi). Dashboard paisa milne ki date se, account page jis din ka paisa hai us se. Entry badli to "Edited" + purani value + kisne kab — record hamesha.

**Roz ka due aur mahina:** mahine ka target = monthly amount (jaise ₹3,000). Har din ka due = roz ka amount (₹100), jab tak us mahine ka target poora na ho. Paisa hamesha 30 din ka liya jaata hai (mahina 28, 30 ya 31 din ka ho), par calendar me tarikh mahine ke end (31) tak rahegi — kuch log der se jama karte hain. Dec me 30 din me ₹3,000 poora → 31 Dec ka due nahi. Sunday/chhutti bhi gine jaate hain; Settings me "Sunday chhodo" on/off (default off).
**Mahine ka shesh:** agar mahine ke due din se target poora nahi ho sakta (beech mahine khula account, Feb, ya Sunday chhodo) to bacha paisa us mahine ka shesh hai — 1 se mahine ke aakhri din tak pending (aakhri due din me jud jaata hai). Jaise 25 Dec ko khula: 25–30 Dec ₹100, 31 Dec ₹100 + ₹2,300.
**Defaulted:** mahine ka target mahine ke aakhri din tak poora nahi → defaulted.
**Beech mahine me khula account:** due opening date se; pehle mahine ka target bhi poora monthly amount (post office me pehli kisht poori jaati hai).
**Status:** maturity = opening + 5 saal (60 mahine), apne aap; admin badal sakta hai. Kisi mahine ka paisa due date tak poora nahi → apne aap "defaulted"; baaki poora hote hi wapas "active". Discontinued/matured/closed admin haath se; admin koi bhi status badal sakta hai.
**PO no.:** optional; jis account me nahi bhara wo Post Office "Ready" list me nahi aayega, aur us par "PO no. baaki" chip.

**Din/mahina chuna aur paisa zyada:** seedha rokna nahi. Preview me "₹X zyada hai — ye aaj / pichhle baaki / aage ke din me jayega"; admin "Theek hai" dabaye tabhi save (zyada paisa normal niyam se). Admin wapas jaake amount/din badal sakta hai.
**60 kisht poori:** naya paisa nahi — "Saari kisht poori — account maturity par hai".
**Band account** (closed/discontinued/matured): entry band. Vasuli wale ki list me "Band", entry button nahi. Admin wajah likh ke entry kar sakta hai (audit). Statement me band account ka QR → entry nahi, "Pehchaan baaki" me "Account band hai".
**Defaulted** database me save nahi hota — har baar baaki se hisaab hota hai (list/dashboard hamesha sahi).

## 5. Offline app aur sync

- Bina net: apne customer, account, baaki, 3 mahine ki entries, nayi entry, raseed, aaj ka hisaab.
- Entry phone me save: unique ID, raseed no., phone ka time, GPS. Net/WiFi aate hi auto sync (app khulne par, har 15 min, "Abhi sync karo"). Ek entry do baar nahi judegi.
- Upar hamesha: "12 entry sync baaki" / "Sab sync ho gaya".
- **Har visit ka nateeja:** vasuli wala har customer ke ghar pe chune — **Cash** (entry), **Online (QR) diya** (amount ke saath; ye paisa nahi, sirf dava — bank statement se confirm hota hai, milan me madad), **Nahi diya** (₹0, wajah). Isse tracking (gaye/chhoote) aur statement milan aasaan.
- **Phone se aayi cash entry kabhi reject nahi** (paisa le liya gaya): limit se zyada, band account, phone ka galat time, purana phone, doosre ka customer — save hogi aur admin ke **Alerts** me dikhegi.
- Server final: sync ke baad naya hisaab phone me aata hai.
- Raseed screen par turant; message (WhatsApp/SMS) jab ho sake.
- App PIN se khulegi, phone ka data encrypted.

## 6. Vasuli wale ki tracking

| Khatra | Rokne ka tarika |
| --- | --- |
| Paisa liya, entry nahi | Customer app/message me har entry; customer "Shikayat" kare |
| Entry delete/kam | Vasuli wala edit/delete nahi kar sakta; sirf admin, wajah ke saath, record hamesha |
| Entry der se | Phone ka time + server time dono dikhte (alert nahi) |
| Phone ka time badla | Settings me "time alert" on/off (default off) + kitne minute; on ho to sync par time farak → alert |
| Ghar gaye bina entry | GPS; ghar se 500 m door entry = flag |
| Haath me cash | Cash-in-hand = cash entry − admin ko diya; handover admin confirm, farak laal (limit nahi) |
| Customer chhoote | Aaj ke due customer list; din ke ant me gaye/chhoote |
| Kisi ko rokna | Admin Block kare (koi phone approval nahi) |

Har vasuli wale ka report: liya, expected vs liya %, gaye/chhoote, haath me cash, handover, time farak, door ki entries, map.

## 7. Online payment ka milan

1. Admin HDFC statement (PDF/Excel/CSV) upload kare. Password wala ho to admin settings me save password se khulega; galat ho to app password poochegi.
2. App sirf credit leti hai (kharche/debit ignore).
3. Note me QR code → us account me online entry.
4. Code nahi → bhejne wala pehle se juda (naam + bank + UPI ID) → us customer me; nahi to "Pehchaan baaki", admin ek tap me jode (aage se yaad) ya "RD nahi".
5. Ek UTR ek hi baar. HDFC me time nahi aata: same date + same bhejne wala (naam + bank + UPI ID) + same amount = "check karein" (sirf warning, entry nahi rukti). Jis bank file me time ho, wahan 2 minute wala niyam.
   Online payment me "kisne liya" khaali (database me null); UI/message me "Online".
6. Din band: statement ka kul credit = juda + RD nahi. Ye sirf ✓ badge hai — entries lock nahi hoti, admin baad me bhi edit kar sakta hai (audit ke saath).
7. Abhi sirf HDFC (PDF/XLS/CSV + password). Axis phase 2 me. SMS reading nahi hai — app me "HDFC statement se" likha aayega.

HDFC PDF statement usi din ki entry bhi deta hai. Detail: `docs/BANK_FORMATS.md`.

## 8. Customer ko message

WhatsApp/SMS link phone se (bina paid API). Types: paisa jama, kam diya (baaki), reminder, default fee, Post Office me jama, naya account/QR, maturity, entry edit. Na bheje gaye "Message baaki" list me.

Templates (sab Hinglish, chhote, SRS ke style me; admin Settings se badal sake): paisa jama, kam diya, reminder, default fee, PO jama, naya account/QR, maturity, entry edit.

## 9. Post Office

Ready list (Agent Portal order = PO account no. chadhte kram me; columns: PO account no., ASLAAS no., customer naam, kitne mahine, amount, default fee; copy/Excel), kam aaya list, default fee (₹1,000 par ₹10 har late mahina; lagatar 3 mahine late = warning, kyunki 4th mahine account discontinue ho sakta hai — ek hi function me), jama ke baad ref no. → "Jama ✓" + message, maturity list. Post office naam se filter.

- Customer ka mahina "late" tab, jab mahine ka paisa aakhiri din (28/30/31) + 5 din chhoot (Settings me badal sakte hain) tak poora na ho.
- Mahine X ki kisht agle mahine (X+1, aam taur par 13–15 tarikh) Post Office me jama = time par. Usse har mahina der = ₹100 par ₹1 default fee (jama form me badal sakte hain). Paisa kam ho tab bhi jama likh sakte hain (rok nahi).
- "3 saal poore — band karwa sakte hain" list (36 kisht) aur 30 din me maturity wali list.
- Sada phone wale customer ke SMS me "Khata: <link>" apne aap — bina login sirf dekhne wala page.

## 10. Admin analytics

Dashboard: aaj/mahine ki vasooli (cash/online), sync baaki, alerts. Reports: vasooli trend, expected vs aaya, har vasuli wala, baaki wale/risk, customer/account, Post Office, online milan, growth, audit log. Date filter.

## 11. Tech aur non-functional

Flutter Android (8+) — GetX, dio (ek ApiClient), encrypted SQLite (offline), workmanager (sync). FastAPI + PostgreSQL — common `crud.py`, pagination, JWT + role + device. Avigronix VPS, roz backup. APK se install (Play Store baad me possible). Saste phone, 2G par chale, bade button, Hinglish, simple code.

## 12. Phases

| Phase | Kya |
| --- | --- |
| 1 | Login, customer, RD account, QR, offline entry + sync, paisa niyam, raseed, cash-in-hand + handover, tracking, dashboard, message |
| 2 | Statement upload + milan, Post Office, analytics + alerts, customer login |
| 3 | PDF/Excel export, Play Store, gateway (agar chahiye), commission (baad me) |
