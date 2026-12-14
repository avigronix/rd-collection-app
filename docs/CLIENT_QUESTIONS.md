# Client se poochne wale sawaal

App banate waqt jahan niyam saaf nahi tha, wahan ek **abhi ka tareeka (default)** rakha hai, taaki kaam na ruke.
Client jo jawab de, wo yahan likh dein — phir code usi hisaab se badal denge.

| # | Screen | Sawaal | Abhi app kya karti hai (default) | Client ka jawab |
| --- | --- | --- | --- | --- |
| 1 | Collector → Aaj | "Aaj" list me kaun customer dikhein? | Us collector ke saare customer jinka koi chalu account hai. Jinka baaki hai wo upar, jo aaj ho gaye ya jinka baaki 0 hai wo neeche ("Poora" chip). Band account wale nahi dikhte. | |
| 2 | Collector → Nahi diya | "Nahi diya" par wajah (note) likhna zaroori ho? | Zaroori nahi (khaali bhi save ho jata hai). | |
| 3 | Collector → Online (QR) diya | Customer ne online diya bataya to amount likhna zaroori? | Haan, amount zaroori hai (statement milan isi se hota hai). | |
| 18 | RD account (Vinay) | Ye naya khata hai na? | Is khate me "kisht pehle jama" = 1 bhara tha, isliye Dec ki entry ruk rahi thi. Naya khata hai to account badlein → "Purana khata hai?" band karein → Save. | |

## Client ke jawab (09-12-2026) — ho gaya

- DOB: ab customer me save hoti hai (Aadhaar scan se bharti hai ya khud chunein).
- Gaon: app se hata diya. Customer list me ab mobile ke saath Pata dikhta hai.
- Pata: bada text box (kai line).
- Online aaya: upar har tab ki ginti aur ₹ rakam dono dikhti hai.
- QR ka note: har QR me account ka code (jaise 641193R1) note me pehle se bhara rehta hai; statement aane par isi note se paisa us RD account me apne aap judta hai, chahe kisi ne bhi bheja ho.
- HDFC Excel (XLS) statement: asli sample se check kiya — saare credit aur naam sahi padhe gaye.

## Client ke jawab (09-12-2026, doosra round) — ho gaya

- Maturity: default 5 saal. Jo 3 saal me nikalna chahe, use "3 saal / maturity" list se band karein.
- Naya button **"Paisa nikal diya"** (Post Office → 3 saal / maturity): account Closed ho jata hai aur har list se hat jata hai. Hisaab data me safe rehta hai.
- "Admin ko cash diya": cash pehle se bhara rehta hai. Admin ke confirm karne ke baad collector us din tak ki entry nahi badal sakta.
- Entry badlo:
  - Admin amount, date aur Cash/Online sab badal sakta hai (wajah zaroori, "Edited" dikhta hai, audit me jata hai).
  - Collector sirf apni cash entry ka amount badal sakta hai, aur sirf tab tak jab tak us din ka cash admin ne confirm nahi kiya. Badalte hi admin ke Alerts me "Collector ne entry badli" aata hai.
- Aaj list aur Customer list me har customer ke saath seedha **"+ Entry"** button.
- App me "Vasuli wala" ki jagah ab **"Collector"**.
- Message "bhej diya": WhatsApp/SMS khulte hi bhej diya maana jata hai (jaisa tha).
- Post Office Ready list: pichhle mahine ki kisht (December me November ki), jaisa tha.
- Report me naya **"Khata (RD / SB)"**: do list hain, "Khulna baaki" (RD ka PO no. nahi ya SB nahi khula) aur "Khul gaye".
- Report ki **PDF**: Baaki wale, Mahine ka hisaab, Growth, Khata aur Post Office Ready list.
  - Note: PDF me Hindi (Devanagari) akshar nahi chhapte. Naam English me likhe hon to theek hai.
- Customer khud **"PIN badlo"** kar sakta hai (purana PIN chahiye). Admin bhi badal sakta hai.
- Shikayat ka jawab dete hi WhatsApp/SMS khulta hai, taaki jawab customer ke phone par bhi jaye. "Jawab diya" tab me dobara bhejne ka button hai.
- App ka naam **"Patel RD Saathi"** (Patel Online Center). Naya logo app ne khud banaya hai, kisi design ka copy nahi: "P" ke andar sone ka sikka aur badhte bar.

## Client ke faisle (11-12-2026, teesra round) — abhi banana baaki

- **Hisaab ka niyam (har jagah ek):** pehle purane baaki din (sabse purana pehle) → phir aaj → phir advance. Cash, online, statement sab me yahi.
  - "Paisa kis din ka hai" (Aaj / Date chuno / Is mahina) sab jagah se hatega, admin se bhi. "Zyada paisa — Theek hai?" popup bhi hatega. Galti = entry edit (wajah ke saath), hisaab dobara isi niyam se.
- **Kai khate (ek customer):** paisa pehle sab khaton ka purana + aaj ka (sabse purana khata pehle), phir bacha to advance.
- **Collector entry:** tareekh hamesha aaj, badal nahi sakta. Amount likhte hi neeche calendar khud bhare; adha bhara din aadha hara/aadha laal; calendar ke neeche har adhe din ki line (jama karna / hua / baaki).
- **Collector naya customer/khata khol sakta hai — bina net ke bhi** (client 11-12-2026, pehle 'sirf net' tha). Admin aur collector Home par card "Is mahine naye khate: N" (bina net ke bhi dikhe). Sync par same mobile ka customer pehle se ho to khata usi customer me judega + admin Alert. QR sync ke baad banega.
- **Edit:** collector cash milne se pehle jitni baar chahe (har baar "Edited + samay + wajah"). Cash milne ke baad us din tak sirf admin. Wajah dropdown se: Customer ne call kiya, Galat amount, Galat khata, Do baar entry, Cash/Online galat, Bank statement se mila, Customer ki shikayat, Admin ko cash kam mila, Anya (likhein). Entry me poori history (pehle / ab / kisne / kab / kyun).
- **Admin Home par alag card:** aaj cash, aaj online, statement se match, pehchaan baaki; har collector: laya / admin ko mila / farak. Admin khud "Cash mil gaya" + kitna mila likh sake.
- **QR: ek customer = ek QR** (har RD ka alag nahi). Code ka order (fallback): 1) mobile ke aakhri 4 + Aadhaar ke aakhri 4, 2) mobile ke aakhri 4 + PO RD no. ke aakhri 4, 3) mobile ke aakhri 8. Pehle se kisi ka ho to agla; teeno liye hon to aakhri ank ki jagah letter. Ek baar bana code kabhi nahi badalta. Mobile nahi = QR nahi.
- **Tukdon me online paisa** (dukaan ke grahak ₹200, ₹218…): statement ki har credit us customer ki entry banegi, upar ke niyam se bharegi. Roz 1 tareekh se aaj tak ki statement — UTR se dobara nahi judega.
- **Statement raat ko, collector din me:** collector customer ka screenshot dekh ke "Online diya ₹X" daalega. Customer/collector ko alag dikhega "Online (statement baaki) ₹X" aur calendar me halka rang. Statement aate hi asli jama ban jata hai; statement me kam/nahi mila to admin Alert.
- **Mobile baad me:** khata bina mobile ke ban sakta hai; collector vasuli par mobile daal sakta hai.
- **RD form:** khulne ki tareekh chunte hi maturity (5 saal) turant bhare, badal sakte hain. "Purana khata?" ka naam "Post Office me kitni kisht jama hai", portal list se apne aap bhare.
- **Purane customer:** khulne ki tareekh = passbook/portal wali asli tareekh; maturity apne aap. "Kitne poore mahine jama" + "chal rahe mahine me kitne din ka jama" — utna apne aap bhara maana jaye, agle din se normal. 151 portal khate import honge; admin sirf din bharega.
- **Post Office split (₹20,000):** saare khate pehle se tick, jinka paisa nahi aaya untick; jinki due pichhle mahine ya pehle ki hai unme "kitne mahine" box (amount = mahine × kisht). "Split karo" → har group ka **muldhan (mahine × kisht) ₹20,000 tak**; default fee iske upar ja sakti hai (jaise 20,000 + 260 = 20,260 chalega) — kam se kam group, PDF/Excel phone par. Ek hi khate ka muldhan ₹20,000 se zyada ho to saaf warning, aage nahi badhega jab tak mahine kam na karein. Har group me portal ka reference no. likh ke save.
- **Client jawab 14-12-2026:**
  - Zyada paisa (dukaan ka): **advance limit (agle mahine ka aakhir) hategi** — paisa aage ke din bharta rahega, cash ho ya online. Sirf saari 60 kisht poori hone par bacha paisa admin Alert "Kisht se zyada ₹X" (paisa refuse nahi).
  - **Entry ek customer par:** collector/admin ek amount daale, app khud saare chalu khaton me baante (band khate chhod ke). Ek raseed, ek message (sab khaton ka hisaab). Edit = poori entry dobara baante. Khate ke page par dikhe "is entry me se is khate me ₹X".
  - Baantne ka order: sab khaton ke purane baaki din (tareekh ke hisaab se, ek tareekh par purana khata pehle) → aaj → advance din-ba-din sab khaton me barabar.
  - **Ek mobile = ek customer** (parivaar ka shared phone nahi). Offline khata sync par same mobile = wahi customer.
  - Split me advance mahine **nahi** (har mahina jama hota hai), rebate nahi.
  - Purane customer ka is mahine ka jama **₹ me** (app din khud bharega).
  - "Online diya" (statement se pehle) baaki kam nahi karta; alag "statement baaki ₹X" dikhe, statement aane par pakka.
  - Purane QR (641193R1 jaise) chalte rahenge, paisa us customer me. Testing ki entries naye niyam se dobara hisaab. Split ke baad reference no. = PO "Jama ho gaya". Location ka purana data bhi mitega.
- **Location poori tarah hatana:** ghar ki location, entry GPS, "500 m door" alert — sab.

## Client ko khud karna hai (Settings)

- **Owner UPI ID** bharein (HDFC current account wali, jaise naam@hdfcbank). Khaali ho to customer ka QR kaam nahi karega.
- **Payee naam** = aapka (agent ka) naam — customer ka nahi.
