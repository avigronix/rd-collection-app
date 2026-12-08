# A10 — App ko asli phone par chalana (Android + iPhone)

Emulator / Simulator **kabhi nahi** (8 GB RAM). Sirf asli phone, USB cable se.
Har command Mac ke Terminal (ya VS Code terminal) me chalani hai. `#` wali line sirf samjhane ke liye hai.

---

## Sabse jaldi: taiyaar APK (08-12-2026 ko bani)

`release/rd-collection-test-arm64.apk` (naye phone) / `release/rd-collection-test-arm32.apk` (bahut purane phone).
Ye laptop ke server `http://192.168.31.205:8000` se judti hai. Bas:
1. Part 2 se backend chalao (laptop aur phone ek hi WiFi par).
2. Laptop ka IP check karo: `ipconfig getifaddr en0` — **192.168.31.205** hi aana chahiye.
   Router ne IP badal diya ho to Part 3.3 wali command naye IP ke saath chala ke APK dobara banao.
3. APK phone par bhejo (WhatsApp/Drive/USB) → install → Part 6 ki checklist.

## Part 1 — Mac ki taiyaari (sirf ek baar)

> **Is Mac par Android wala hissa (1.1 + 1.2) ho chuka hai** (08-12-2026): Java 21 + Android SDK 36 install, release APK ban ke check ho chuki hai, `flutter doctor` me Android ✓.
> Naye Mac par hi ye dobara karna hai.

### 1.1 Java 21 (Android build ke liye zaroori — 17 par release build ka lint fail hota hai)
```bash
brew install openjdk@21
flutter config --jdk-dir /opt/homebrew/opt/openjdk@21/libexec/openjdk.jdk/Contents/Home
```

### 1.2 Android SDK (Android Studio ke bina, halka tareeka)
```bash
brew install --cask android-commandlinetools
export JAVA_HOME=/opt/homebrew/opt/openjdk@21/libexec/openjdk.jdk/Contents/Home
export ANDROID_HOME=/opt/homebrew/share/android-commandlinetools
yes | sdkmanager --licenses
sdkmanager "platform-tools" "platforms;android-36" "build-tools;36.0.0"
flutter config --android-sdk $ANDROID_HOME
flutter doctor                          # "Android toolchain" ke aage ✓ aana chahiye
```
`adb` command chale, iske liye ye line `~/.zshrc` me daal do (ek baar):
```bash
echo 'export ANDROID_HOME=/opt/homebrew/share/android-commandlinetools' >> ~/.zshrc
echo 'export PATH=$PATH:$ANDROID_HOME/platform-tools' >> ~/.zshrc
```
> Pehla APK build ~10–15 min leta hai (Gradle download). Uske baad 2–4 min.

### 1.3 iPhone ke liye (sirf jab iPhone test karna ho)
1. App Store se **Xcode** install karo. Pehli baar kholne par **iOS Simulator download mat karo** (untick / Skip).
2. ```bash
   sudo xcode-select --switch /Applications/Xcode.app/Contents/Developer
   sudo xcodebuild -runFirstLaunch
   brew install cocoapods
   flutter doctor          # "Xcode" ke aage ✓
   ```
3. Xcode band kar do. Android Studio aur Xcode kabhi ek saath khule na hon.

---

## Part 2 — Laptop ka server phone ke liye chalana

Phone aur laptop **ek hi WiFi** par hone chahiye.

```bash
# 1) Laptop ka WiFi IP nikalo (jaise 192.168.1.5)
ipconfig getifaddr en0

# 2) Backend chalao — test ke liye dev DB (asli data wala DB mat use karo)
cd backend
DATABASE_URL=postgresql+psycopg://rdxvinay@localhost:5432/rd_collection_appdev \
  .venv/bin/uvicorn app.main:app --host 0.0.0.0 --port 8000
```
- Mac poochhe "incoming connections allow?" → **Allow**.
- Phone ke browser me `http://192.168.1.5:8000/docs` kholo (apna IP). Page khula = phone server tak pahunch raha hai.

Test login (dev DB):

| Role | Mobile | Password / PIN |
| --- | --- | --- |
| Admin | 9000000001 | admin123 (app PIN 1234) |
| Vasuli wala | 9000000002 | kapil456 |
| Customer | 9000000011 | PIN 1234 |

> Vasuli wala banate hi login kar sakta hai (koi phone approval nahi). Kisi ko rokna ho: admin → menu (⋯) → *Vasuli wale* → **Block karo**.

Neeche har command me `192.168.1.5` ki jagah **apna IP** likhna.

---

## Part 3 — Android phone par chalana

### 3.1 Phone taiyaar
1. Settings → About phone → **Build number par 7 baar tap** → Developer options on.
2. Settings → Developer options → **USB debugging on**.
3. USB cable lagao, phone par "Allow USB debugging?" → **Allow**.
```bash
cd app
flutter devices        # apna phone list me dikhna chahiye
```

### 3.2 Chalao (fast, speed check ke liye)
```bash
flutter run --profile --dart-define=SERVER_URL=http://192.168.1.5:8000
```
- `--profile` = asli speed (debug mode slow hota hai, usse speed mat jaancho).
- Band karna: terminal me `q`.

### 3.3 APK banana (phone me install karne / vasuli wale ko dene ke liye)
```bash
flutter build apk --release --split-per-abi --dart-define=SERVER_URL=http://192.168.1.5:8000
```
File yahan banegi: `app/build/app/outputs/flutter-apk/app-arm64-v8a-release.apk` (zyada tar phones isi ka use karte hain).
Install:
```bash
adb install -r build/app/outputs/flutter-apk/app-arm64-v8a-release.apk
```
(ya APK WhatsApp/Drive se phone par bhejo aur khol ke install karo — "Unknown apps allow" karna padega).

> **Dhyan:** `SERVER_URL` dena zaroori hai. Bina iske app `brand.dart` wala asli server dhoondhega.
> `http://` wala server sirf test ke liye hai. Asli use me server `https://` par hoga (Part 7).

---

## Part 4 — iPhone par chalana

1. iPhone cable se lagao → iPhone par **Trust this computer**.
2. iPhone: Settings → Privacy & Security → **Developer Mode on** (restart hoga).
3. Signing (sirf ek baar):
   ```bash
   open app/ios/Runner.xcworkspace
   ```
   Xcode me: left me **Runner** → *Signing & Capabilities* → **Team** = apni Apple ID (Add Account).
   Bundle Identifier unique na ho to end me kuch jod do (jaise `com.avigronix.rdCollection.vikas`). Xcode band karo.
4. ```bash
   cd app
   flutter run --release --dart-define=SERVER_URL=http://192.168.1.5:8000
   ```
5. Pehli baar iPhone par: Settings → General → VPN & Device Management → apni Apple ID → **Trust**.
6. App "Local network" permission maange → **Allow** (laptop server ke liye).

> Free Apple ID se app ~7 din chalti hai, phir yahi command dobara chalao.
> Doosre logon ke iPhone par dene ke liye Apple Developer account (saal ki fees) + TestFlight chahiye — wo baad me.

---

## Part 5 — Laptop par admin (Chrome) — sath me test ke liye
```bash
cd app
flutter build web --dart-define=SERVER_URL=http://127.0.0.1:8000
cd build/web && python3 -m http.server 8090
```
Chrome me `http://127.0.0.1:8090`. Kaam khatam → dono terminal me `Ctrl+C` (RAM bachao).

---

## Part 6 — Phone par ye sab check karo (checklist)

Har line ke aage ✅ / ❌ likho. ❌ ho to Part 7 ke tareeke se mujhe batao.

| # | Kya karna hai | Kya hona chahiye | ✅/❌ |
| --- | --- | --- | --- |
| 1 | Admin login → PIN banao → app band karke kholo | Sirf PIN maange, app 2 sec me khule | |
| 2 | 10 min app background me rakho, wapas aao | PIN maange | |
| 3 | **Airplane mode on** → customer kholo → 3 cash entry | Raseed bane, upar "3 sync baaki" | |
| 4 | Airplane mode off | Thodi der me "Sab sync", server par 3 hi entry (double nahi) | |
| 5 | Airplane mode me entry → app poori band → net on → app kholo | Entry sync ho jaye | |
| 6 | Naya customer → **Aadhaar scan** | Camera seedha khule, naam + aakhri 4 number bhar jayein | |
| 7 | Customer page → **Location save** (bahar khade hokar) | Location save, permission ek baar maange | |
| 8 | Raseed → **WhatsApp bhejo** | WhatsApp khule, message bhara ho | |
| 9 | Message tab → SMS wala message bhejo | SMS app khule | |
| 10 | QR card → Share | QR image share ho | |
| 11 | Online tab → HDFC statement upload (password wali file bhi) | File chune, password maange, milan dikhe | |
| 12 | Vasuli wala phone: Aaj list → Cash / Online diya / Nahi diya | Teeno save ho, list me chip badle | |
| 13 | Vasuli wala: Hisaab → Admin ko cash diya → admin confirm | Haath ka cash sahi ghate | |
| 14 | Customer login (PIN) → account → calendar, QR, Shikayat | Sab dikhe, shikayat admin ko pahunche | |
| 15 | Post Office → CSV share | CSV file share ho | |
| 16 | Phone ka font bada karo (Settings → Font size) | Screen tooti na dikhe | |
| 17 | Sasta Android phone: lambi list scroll, entry screen | Atke nahi (lag na ho) | |
| 18 | 15+ min app band rakho (Android), beech me entry pending ho | Background me sync ho jaye (kabhi-kabhi Android der karta hai — chalega) | |
| 19 | iPhone: upar wale 1, 3, 4, 6, 7, 8 | Same result | |

---

## Part 7 — Problem mile to mujhe aise batao

1. Checklist ka **number** (jaise "#6 Aadhaar scan").
2. Phone (jaise "Redmi 9, Android 11" / "iPhone 12").
3. Kya kiya → kya hua → kya hona chahiye tha.
4. **Screenshot** + agar `flutter run` chal raha tha to terminal ki laal lines copy karke.

---

## Part 8 — Asli use (baad me, jab test poora ho)

1. **Server:** backend ko online server par `https://` ke saath chalana (`backend/deploy/` me nginx + service file hain). Phir `brand.dart` me `serverUrl` asli pata.
2. **Android release key** (Play Store / hamesha ke liye — ye file kho gayi to app update nahi hogi, backup rakho, kisi ko mat bhejo):
   ```bash
   keytool -genkey -v -keystore ~/rd-release.jks -keyalg RSA -keysize 2048 -validity 10000 -alias rd
   ```
   Phir `app/android/key.properties` banao (ye git me nahi jati):
   ```
   storeFile=/Users/rdxvinay/rd-release.jks
   storePassword=APNA_PASSWORD
   keyAlias=rd
   keyPassword=APNA_PASSWORD
   ```
   Ab `flutter build apk --release` / `flutter build appbundle` apne aap is key se sign hoga.
3. **iPhone sab ke liye:** Apple Developer account → `flutter build ipa` → TestFlight.
