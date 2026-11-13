# App Store submission — MyEZ 1.1.0

Everything below was read out of this project on 2026-11-13, not from memory. Where a value
is a guess or needs checking in App Store Connect, it says so.

Every action in this file is tracked in Notion under **Power / MyEZ App / MyEZ Tasks**:

| Ticket | Covers |
|---|---|
| [Release 1.1.0 — App Store submission](https://app.notion.com/p/417bd276a092819b974cefcb5755492b) | the umbrella checklist, demo account, screenshots, name mismatch |
| [Add PrivacyInfo.xcprivacy (ITMS-91053)](https://app.notion.com/p/417bd276a092819aa8a4f37360b82039) | section 2.1 |
| [Info.plist — microphone string, encryption exempt](https://app.notion.com/p/417bd276a092810b9071d5dd23cb51db) | sections 2.2 and 4 |
| [Privacy policy does not cover the app](https://app.notion.com/p/417bd276a09281ef9b28e177c8cdaeeb) | section 5 |
| [Age rating — unrestricted web access](https://app.notion.com/p/417bd276a09281d89d6ee9fcfcef0750) | section 6 |
| [Device-only tests: call_now and the mail sheet](https://app.notion.com/p/417bd276a0928137a0d9de8a40bbcf54) | section 9 |
| [Deal says 15% off, cart shows 20%](https://app.notion.com/p/417bd276a092810188dfe48c311ebf69) | section 9 |

---

## 1. Build identity

| Field | Value | Source |
|---|---|---|
| Display name | **My EZ** | `CFBundleDisplayName` |
| Bundle ID | **com.jdev.myez** | `PRODUCT_BUNDLE_IDENTIFIER` |
| Version (marketing) | **1.1.0** | `MARKETING_VERSION` |
| Build | **1.1.0** | `CURRENT_PROJECT_VERSION` |
| Team ID | SJK4QJY486 | `DEVELOPMENT_TEAM` |
| Minimum iOS | **17.6** | target-level `IPHONEOS_DEPLOYMENT_TARGET` |
| Devices | **iPhone only** | target-level `TARGETED_DEVICE_FAMILY = 1` |
| Push environment | `development` in entitlements | correct — release gets production from the profile at export |

**Note on the two inconsistent values.** The *project*-level settings still say iOS 16.6 and
`TARGETED_DEVICE_FAMILY = "1,2"` (iPhone + iPad). Target-level settings win, so the build is
iPhone-only on 17.6 and **no iPad screenshots are required**. The project-level values are inert
leftovers, but they are confusing and worth cleaning up.

**Build number.** Using `1.1.0` for `CURRENT_PROJECT_VERSION` works, but App Store Connect
requires the build number to increase for every upload against the same version. If 1.1.0 is
rejected and you re-upload, you will need `1.1.0.1` or similar. A plain integer that you bump
each upload is easier to live with.

---

## 2. Do this before uploading

### 2.1 Privacy manifest — most likely to bite

There is **no `PrivacyInfo.xcprivacy` in the app target** (21 of the pods ship their own; the app
does not). Eight source files use `UserDefaults`, which is a "required reason" API.

Apple emails an **ITMS-91053 "Missing API declaration"** notice for this, usually right after
upload. It does not always block the first submission, but it is the single most likely thing to
come back at you.

What is needed: a `PrivacyInfo.xcprivacy` declaring at minimum

- `NSPrivacyAccessedAPICategoryUserDefaults` — reason **CA92.1** (access to app's own defaults)

plus the data-collection entries matching section 4 below.

### 2.2 Export compliance

`ITSAppUsesNonExemptEncryption` is **not set** in `Info.plist`, so App Store Connect will ask the
encryption question on **every single upload**.

The app uses HTTPS and Firebase only, with no custom cryptography, so the answer is **No / exempt**.
Adding `ITSAppUsesNonExemptEncryption = false` to `Info.plist` stops it asking. `Info.plist` lives
in the gitignored `MyEZ/Security/` folder, so this is a change to make locally and keep.

### 2.3 Push notifications will not wake the app in the background

The device log shows, on every launch:

```
You've implemented -[<UIApplicationDelegate> application:didReceiveRemoteNotification:
fetchCompletionHandler:], but you still need to add "remote-notification" to the list of
your supported UIBackgroundModes
```

`UIBackgroundModes` is absent from `Info.plist`. Foreground and tapped notifications work;
silent/background delivery does not. Not a submission blocker — decide whether you want it.

---

## 3. App Review information — **the critical one**

**Reviewers cannot see the app without an account.** Since the Firebase lockdown every
Firebase-backed tab (Browse, Deals, MyEZ, Profile) is gated on `hasFirebaseSession` and shows
"Sign in to see…" instead. Only Contact works signed out.

If you submit without working demo credentials, the reviewer sees four locked tabs and rejects it
under Guideline 2.1 for incomplete information. This is close to a guaranteed rejection.

Fill in **App Review Information → Sign-In Required**:

- Username: a real Firebase Auth account
- Password: its password
- Notes: explain that Browse opens the EZ Inflatables store in an embedded browser, that Deals and
  Points are merchandising content loaded from Firebase, and that the mini-game awards EZ Points
  which are a loyalty currency with **no real-world monetary value and no purchase path**.

Verify that account signs in on a clean install **before** you submit.

---

## 4. App Privacy ("nutrition label")

No analytics or crash SDKs are present — the Firebase pods are Auth, Database, Storage and
Messaging only. So nothing is collected for tracking or advertising.

Data the app actually writes, from `createFirebaseProfile` and the auth flow:

| Data | Field | Purpose | Linked to user |
|---|---|---|---|
| Email address | `email` | App functionality (account) | Yes |
| Name | `name` | App functionality | Yes |
| Phone number | `phone` | App functionality | Yes |
| Company / business name | `company_name` | App functionality | Yes |
| Coarse location (zip only) | `zipCode` | App functionality — auto-fills signup | Yes |
| Photos | `profile_image_url` | App functionality — profile picture | Yes |
| Device ID (push token) | `fcmTokens` | App functionality — notifications | Yes |
| Purchase/loyalty history | `units`, `owned_weight`, `pointTransactions` | App functionality | Yes |

Answer **"Data Not Used to Track You"** and, for each row above, "Used for App Functionality",
"Linked to the user", "Not used for tracking".

**Permission strings already in `Info.plist`** (these are what the user sees):

- Camera — "Used to take a photo for your profile"
- Photo Library — "Used to store coupon images and Take photo for your profile"
- Photo Library Add — "Used to store coupon images"
- Microphone — "Used to record audio for video attachments"
- Location When In Use — "Used to auto-fill your zip code during signup"

⚠️ **The microphone string describes a feature that does not exist — remove it.** The only media
picker in the app is `YPImagePicker` in `ProfileView.swift`, configured with
`config.screens = [.library, .photo]` and `showsVideoTrimmer = false`. There is no video or audio
capture anywhere. Declaring a microphone purpose the app cannot demonstrate is a Guideline 5.1.1
risk, and "record audio for video attachments" invites exactly the question you do not want.
Delete `NSMicrophoneUsageDescription` from `Info.plist`.

⚠️ The photo-library string mixes two purposes in one awkward sentence and has a stray capital
("and Take photo"). Worth rewriting.

---

## 5. Privacy policy URL

**https://www.ezinflatables.com/policies/privacy-policy** — verified live, last updated
October 29, 2026.

⚠️ It is the **Shopify store's** policy. It covers the website and shopping, and says the store is
"powered by Shopify". It does **not** mention the app's own collection: Firebase accounts,
location for zip code, profile photos, or push tokens. Apple will accept the URL, but the policy
should be extended to cover the app. This is a genuine compliance gap, not a formality.

---

## 6. Age rating questionnaire

Two answers need thought:

- **Unrestricted web access — answer Yes.** The Browse tab is a real `WKWebView` that follows any
  link on the store, and the new toolbar gives back/forward/home. It starts on your store, but it
  is not restricted to it. Answering Yes typically pushes the rating to **17+**. Answering No when
  a general-purpose browser is embedded is the kind of thing that gets caught on review.
  If 17+ is unacceptable, the fix is restricting navigation to your own domains in
  `AuthenticatedBrowserViewController` — there is already a `blockCheckoutNavigation` hook to build on.
- **Contests / gambling — answer No.** The mini-game awards EZ Points, which are loyalty points
  with no cash value and no way to buy or cash out.

---

## 7. Store listing assets

- **App icon** — complete: all 25 entries in `AppIcon.appiconset` have files, including 1024.png.
- **Launch screen** — `LaunchScreen` storyboard, present.
- **Screenshots** — none exist in this repo; you need to capture them. iPhone-only, so one set at
  the largest iPhone size is enough and App Store Connect scales down. Apple changes the exact
  required sizes periodically — confirm the current list in App Store Connect rather than trusting
  a number here.

Good screens to capture, now that the browser chrome is fixed: Browse with the new red toolbar,
Deals, Points, the mini-game, and the rank/leaderboard screen.

---

## 8. Things a reviewer may ask about

- **`NSAllowsArbitraryLoads = true`** in `Info.plist`. Normally this needs justification, but it is
  defensible here because the app embeds a browser for a third-party storefront. Have the reason
  ready.
- **Unused URL schemes.** `Info.plist` still registers Facebook (`fb206796909851696`), Dropbox
  (`db-7j7jsju5oljdw8g`) and a Google reversed-client-ID scheme, and queries `tiktok`, `youtube`,
  `fb-messenger-api` and others in `LSApplicationQueriesSchemes`. **No code uses any of them** —
  there is no Google, Facebook or Apple sign-in anywhere in the app. They are leftovers from the
  old UIKit build. Harmless, but they advertise integrations that do not exist.
- **Sign in with Apple is _not_ required.** Guideline 4.8 only applies if you offer third-party
  social login. You do not — auth is email/password only. Confirmed by grep: no `GoogleSignIn`,
  no `FBSDK`, no `ASAuthorization`.
- **`UIRequiredDeviceCapabilities = ["armv7"]`** is a 2017 leftover and meaningless for an arm64
  iOS 17.6 app. Harmless, but wrong.

---

## 9. Known gaps at submission time

None are blockers, but you should know what has not been proven. These were migrated from
`TESTING-BACKLOG.md` into Notion on 2026-11-13, and that file is gone:

- **`call_now` deals are untested.** `tel://` is a no-op in the simulator; never verified on a device.
- **The mail sheet fix is untested.** `canSendMail()` is false in the simulator.
- **The deals feed cap fix has never been observed working** — `dealsLinks` has had exactly 5 rows
  on every test, which is also the old cap, so the two are indistinguishable.
- **Expired deals have no current coverage** — every row is non-expired right now.
- **A deal advertises 15% off but the cart shows 20%** ($995 from $1,245). Unresolved. This one is
  customer-visible.
- **The forced-update gate is dormant** — the `appConfig/ios` node does not exist, and the gate
  fails open, logging `⚠️ Update config unreadable, gate off`. That is correct and intended.
  Remember it exists: raising `appConfig/ios/minimumVersion` above an installed version will lock
  those users out of the whole app until they update.
- **The Ailerons font is not registered.** `UIAppFonts` lists only `proxima_nova_reg-webfont.ttf`.
  Any text asking for Ailerons silently falls back to the system font.
