# Client se poochne wale sawaal

App banate waqt jahan niyam saaf nahi tha, wahan ek **abhi ka tareeka (default)** rakha hai, taaki kaam na ruke.
Client jo jawab de, wo yahan likh dein — phir code usi hisaab se badal denge.

| # | Screen | Sawaal | Abhi app kya karti hai (default) | Client ka jawab |
| --- | --- | --- | --- | --- |
| 1 | Vasuli wala → Aaj | "Aaj" list me kaun customer dikhein? | Us vasuli wale ke saare customer jinka koi chalu account hai. Jinka baaki hai wo upar, jo aaj ho gaye ya jinka baaki 0 hai wo neeche ("Poora" chip). Band account wale nahi dikhte. | |
| 2 | Vasuli wala → Nahi diya | "Nahi diya" par wajah (note) likhna zaroori ho? | Zaroori nahi (khaali bhi save ho jata hai). | |
| 3 | Vasuli wala → Online (QR) diya | Customer ne online diya bataya to amount likhna zaroori? | Haan, amount zaroori hai (statement milan isi se hota hai). | |
| 4 | Vasuli wala → Hisaab | "Admin ko cash diya" me amount pehle se kya bhara ho? | Poora haath ka cash pehle se bhara hota hai; vasuli wala badal sakta hai. | |
| 5 | Admin → Online | Upar ki summary me ginti dikhe ya ₹ rakam (design me ₹ hai)? | Ginti dikhti hai: "Mil gaye 12 · Pehchaan baaki 3 · RD nahi 2". ₹ rakam chahiye to backend me ek chhota total jodna padega. | |
| 6 | Admin → Message | Message "bhej diya" kab maana jaye? | WhatsApp/SMS khul gaya to "bhej diya" maan lete hain (app pakka nahi jaan sakti ki user ne Send dabaya). Galti se khula to message dobara nahi dikhega. | |
| 7 | Admin → Post Office | "Ready" list kis mahine ki ho? | Pichhle mahine ki kisht (Dec me Nov ki), jaise root niyam: mahina X ki kisht X+1 me jama. Default fee server ke hisaab se, form me badal sakte hain. | |
| 8 | Admin → Report | Design me "Passbook" aur "SB khulwana" shortcut hain — inme kya dikhe? | Abhi ye do shortcut nahi banaye. Baaki, Mahine ka, Growth, Audit report bane hain. | |
| 9 | Admin → Report | Report ki CSV/Excel download chahiye? | Abhi sirf Post Office (Agent Portal) list ki CSV hai. Baaki report screen par dikhti hain. | |
| 10 | Vasuli wala → Aaj | Design me har customer ke saath "+ Entry" button hai. | Customer par tap karo → sheet khulti hai: Cash / Online diya / Nahi diya. (Ek tap zyada, par galti se entry nahi hoti.) Seedha button chahiye to bata dein. | |
| 11 | Admin → Account → entry tap | Entry badalne me sirf amount badle ya date/mode bhi? | Abhi sirf amount (wajah ke saath, audit me jata hai). Date/mode galat ho to entry hatao + nayi entry karo. | |
| 12 | Customer app | Customer login PIN admin set karta hai. Customer khud PIN badal sake? | Abhi nahi — sirf admin set/reset karta hai (Customer detail → "Customer login PIN"). | |
| 13 | Admin → Shikayat | Shikayat ka jawab customer tak kaise pahunche? | Jawab app me customer ki shikayat list me dikhta hai. WhatsApp/SMS se nahi jata. | |
| 14 | App ki branding | Support ka phone / WhatsApp number kya ho? Asli server ka pata (domain) kya hoga? App ka naam "RD Collection" hi rahe? | Abhi nakli number `9000000000` aur server `https://rd.example.in` hai (`app/lib/core/brand.dart`). Logo bhi abhi sample hai (`app/assets/brand/`). | |

| 15 | Vasuli wala → login | Phone approval rakhna hai? | **Tay ho gaya (08-12-2026):** approval nahi. Vasuli wala banate hi login; rokna ho to admin Block kare. | Faisla ho gaya |
