# White-label: naye client ke liye app banana

Feature code ko haath nahi lagana. Sirf ye 10 kadam (sab commands `app/` folder me chalayein).

1. **Naam, rang, contact** — `lib/core/brand.dart` kholein aur badlein: `appName`, `companyName`,
   `primary` / `primaryDark` / `secondary` rang, `supportPhone`, `supportWhatsApp`, `serverUrl`
   (client ka server, `https://...`), `receiptHeader` / `receiptFooter`, `messagePrefix`.
   `developerCredit` ("Avigronix Technologies") waisa hi rehne dein.
2. **Logo** — `assets/brand/` me chaar files badlein (naam wahi rakhein):
   - `logo.png`: square, 1024×1024
   - `logo_fg.png`: Android icon ke liye sirf nishaan, transparent, beech ke 60% me (bahar phone kaat deta hai)
   - `logo_wide.png`: raseed/QR card ke upar
   - `splash.png`: app khulte waqt dikhne wala, square, beech me logo
3. **Icon/splash ka rang** — `pubspec.yaml` me `flutter_launcher_icons` → `adaptive_icon_background`
   aur `flutter_native_splash` → `color` ko naye brand rang par set karein.
4. **Icon + splash banayein:**
   ```
   dart run flutter_launcher_icons
   dart run flutter_native_splash:create
   ```
5. **Android ID** — `android/app/build.gradle.kts` me `applicationId = "com.client.rd"`
   (har client ka alag; Play Store me ek baar ke baad badal nahi sakta). `namespace` ko mat chhedein.
6. **Android naam** — `android/app/src/main/AndroidManifest.xml` me `android:label="Client RD"`.
7. **iOS ID** — `ios/Runner.xcodeproj/project.pbxproj` me teeno jagah
   `PRODUCT_BUNDLE_IDENTIFIER = com.avigronix.rdCollection` ko naye ID se badlein
   (RunnerTests wali do jagah `.RunnerTests` peeche rehne dein).
8. **iOS naam** — `ios/Runner/Info.plist` me `CFBundleDisplayName` = `Client RD`.
9. **Words (optional)** — koi shabd badalna ho to sirf `lib/core/strings.dart`.
   UPI ID, payee name aur message templates app me nahi: client ke Admin → Settings me bharein.
10. **Check + build:**
    ```
    flutter analyze
    flutter test
    flutter build apk --release        # Android
    flutter build ipa --release        # iOS (Apple Developer account chahiye)
    ```
    Phone par install karke dekhein: naam, icon, splash, login screen ka logo/rang naya hai.

Server: client ka backend alag VPS par (backend/README.md section 6), apna `.env` aur apna database.
