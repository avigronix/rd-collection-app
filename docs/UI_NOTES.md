# UI Notes — RD Collection App (Flutter)

Images in `docs/ui_design/` are the **admin** screens (390×844, phone). Build Vasuli wala and Customer screens in the same style. `10_QR_Card_Sample.png` shows the QR card (sample UPI ID, not real). `09_Pura_Flow_purana.png` is the older web-app flow; follow `docs/SRS.md` where they differ (SMS reading removed, offline app added).

Live design canvas: https://claude.ai/artifact/5XCu5XZ5Vu8F5PVvYdP2EQ

## Design tokens (put in `lib/core/theme.dart`)

| Token | Value | Use |
| --- | --- | --- |
| Background | #F3F6FA | screens |
| Card | #FFFFFF, halki shadow + border #EDF0F4, radius 18 | cards, lists |
| Text | #0F172A | main |
| Muted | #5B6474 | sub text, labels |
| Primary (teal) | #0E7C66 | primary buttons, active tab |
| Primary dark | #0E4F43 | hero cards (gradient: `AppDecor.hero()`) |
| Cash | #D97706 / chip #FEF3C7 + #92400E | everywhere cash |
| Online | #4F46E5 / chip #E0E7FF + #3730A3 | everywhere online |
| Success chip | #DCFCE7 + #166534 | Poora, Theek, synced |
| Danger chip | #FEE2E2 + #991B1B | baaki, farak |
| Edited chip | #FFEDD5 + #9A3412 | Edited |
| Sync baaki | #FEF3C7 + #92400E | SyncBadge pending |
| Post Office | #9F1239 | PO hero (gradient) |
| Accent | indigo #4F46E5, amber #D97706, rose #E11D48, sky #0284C7, violet #7C3AED, emerald #059669, orange #EA580C | `IconBubble` (rangeen icon dabba), shortcut, avatar (naam se rang) |
| Calendar | Poora #BFE6D8, Adhoora #FDE4B3, Chhoota #FBCACA, Aage #EEF1F3, Aaj #0E7C66 | month calendar |

- Common UI: section heading = `SectionTitle` (rangeen line + bade akshar), icon = `IconBubble`, hero = `AppDecor.hero()`, tabs = SegmentedButton (chuna hua bhara rang). Login: upar gradient + form card.
- Day names in English: Monday, Tuesday, Wednesday, Thursday, Friday, Saturday, Sunday (setting label: "Sunday chhodo"). Not "Ravivar".
- Online screen subtitle: "HDFC statement se" (no SMS, no Axis for now).
- Font: system default (Roboto). Sizes: title 20–22 bold, card title 15–16 semibold, body 14–15, small 12. Amounts with Indian grouping (₹1,02,300).
- Touch targets ≥ 48 dp; primary button 52 dp, full width at bottom.
- Icons: Material icons. No emoji.

## Screens

**Admin** (bottom nav: Home, Customer, Online, Message, Report) — see images 01–08:
1. Dashboard — hero (aaj ki vasooli, is mahine), cash/online tiles, quick actions, aaj ka kaam, vasuli wale cash, **SyncBadge on top**, alerts icon.
2. Customer — search, card, RD accounts with progress, passbook/SB, payers, QR card button.
3. RD Account — month calendar, Jama/Total/Baaki (purane khate ke pehle se jama mahine me "Is mahine ki kisht pehle se jama"), entries with Edited.
4. Nayi Entry — amount, cash/online, collected by, received date, period (aaj / date chuno / poora mahina / month), preview line ("₹600 = aaj ₹500 + 3 Dec ka ₹100"), Save.
5. Online aaya — upload statement (password prompt if needed), split bar, tabs Pata karo/Jud gaye/RD ka nahi (client feedback 09-12-2026), suggestion card; card par naam, UPI ID, note.
6. Message baaki — preview bubble, WhatsApp/SMS, Chhodo.
7. Post Office — ready / kam / jama, Agent Portal list, deposit.
8. Report — charts, collector handover, shortcuts.
Account form: field "Kisht pehle jama" (purana khata, default 0). Account card shows "38/60 kisht" and "Kul jama". Post Office screen tabs: Ready (Agent Portal list + CSV + "Jama karo" with ref no.), Kam aaya, Late (3 mahine) warning, 3 saal poore / maturity, Jama ho chuke.
Extra admin screens (same style): Vasuli wale (naya banao, block/chalu, password badlo — phone approval nahi), Settings (UPI ID, payee name, statement password, Sunday chhodo, online dava alert din, phone time alert on/off + minute, message templates), Alerts, Handover confirm, Complaints, QR card.

**Vasuli wala** (bottom nav: Aaj, Customer, Hisaab):
- Aaj — SyncBadge, today's due list (assigned customers) with Paid/Baaki chips, search, big "+ Entry".
- Nayi Entry — cash only; customer photo + name + due shown; big amount; Save → Raseed screen (raseed no., amount, din, baaki) + WhatsApp/SMS buttons.
- Hisaab — aaj ka liya, haath me cash, handover request, my entries (sync status per entry).

**Customer**:
- Home — my RD accounts with progress and baaki.
- Account — month calendar + entries (kisne liya, cash/online, Edited).
- Mera QR — show + share. Shikayat button.

States on every screen: loading, empty ("Abhi koi entry nahi"), error with retry, offline ("Net nahi hai — entry phone me save ho rahi hai").
