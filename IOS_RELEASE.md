# LexNLand on the App Store — from Windows, no Mac

Builds run on Codemagic's cloud Macs. Everything else happens in a browser.
You need an iPhone/iPad **twice**: once to enroll (India requires the Apple
Developer app) and once to test the TestFlight build. A friend's device works.

## A. One-time accounts

1. **Apple Developer Program (₹8,700/yr)** — on a borrowed iPhone/iPad, install
   the *Apple Developer* app, sign in with **your** Apple ID, enroll as an
   Individual and pay. Then sign out of the device.
2. **Identifier** — developer.apple.com → Certificates, IDs & Profiles →
   Identifiers → `+` → App ID → Bundle ID `com.lexnland.app` →
   tick **Sign In with Apple** → Register.
3. **App Store Connect** — appstoreconnect.apple.com → Apps → `+` → New App,
   platform iOS, bundle ID `com.lexnland.app`, name *LexNLand*.
   Note the **Apple ID** number under App Information.
4. **API key for Codemagic** — App Store Connect → Users and Access →
   Integrations → App Store Connect API → `+`, role **App Manager**.
   Download the `.p8` (only once!), note Issuer ID and Key ID.

## B. Firebase (iOS app + Apple login)

1. Firebase console → project *lexnland-2f518* → Add app → iOS →
   bundle ID `com.lexnland.app`.
2. Authentication → Sign-in method → enable **Apple**.
3. On Windows, in the `lexnland` folder:
   ```
   dart pub global activate flutterfire_cli
   flutterfire configure --project=lexnland-2f518 --platforms=android,ios,web
   ```
   This rewrites `lib/firebase_options.dart` with the real iOS app id
   (right now the iOS entry wrongly uses the web app id).

## C. Create the iOS project (Windows)

```
flutter create --platforms=ios --org com.lexnland .
dart run tool/setup_ios.dart
```
The script sets the bundle ID, iOS 13 minimum, permission texts (camera,
photos, mic, location), Razorpay UPI schemes, the Firebase sign-in URL scheme
and the Sign in with Apple capability. Commit the new `ios/` folder.

## D. Codemagic

1. codemagic.io → sign up with GitHub → add the `lexnland` repo.
2. Settings → Integrations → Developer Portal → add the API key from A4 and
   name it exactly **LexNLand ASC**.
3. In `codemagic.yaml` set `APP_STORE_APPLE_ID` (A3) and `API_BASE_URL`
   (your HTTPS backend — iOS blocks plain `http`).
4. Start the **iOS → TestFlight** workflow. ~10–15 min later the build is in
   TestFlight.

## E. Test, then submit

1. Install **TestFlight** on the borrowed iPhone, add that Apple ID as an
   internal tester, install LexNLand.
2. Check: Sign in with Apple, Google, posting a plot with photos, chat with a
   voice note, map/location, one Razorpay test payment.
3. App Store Connect → the app → screenshots (6.9" iPhone), description,
   privacy policy URL, **account deletion** (required), App Privacy answers,
   demo login for the reviewer → Add for Review.

## Before submitting — open decisions

- **Payments (guideline 3.1.1):** ₹199 chat unlock and ₹399 legal unlock are
  digital features, so Apple expects In-App Purchase for them. Lawyer case
  fees are a real-world service, so Razorpay is fine there. Decide: IAP on iOS,
  free on iOS, or drop the unlocks.
- **Account deletion:** must exist in the app before review.
- **Sign in with Apple:** done in code (main login screen, iPhone only).
