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

## Client ko khud karna hai (Settings)

- **Owner UPI ID** bharein (HDFC current account wali, jaise naam@hdfcbank). Khaali ho to customer ka QR kaam nahi karega.
- **Payee naam** = aapka (agent ka) naam — customer ka nahi.
