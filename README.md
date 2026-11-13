# MyEZ App — iOS Client

B2B iOS platform for EZ Inflatables customers. Turns inflatable equipment
ownership into a ranked loyalty experience — owned fleet, weight tiers,
monthly leagues, exclusive deals, and push notifications.

**Owner:** Javier Gomez — sole engineer, architect, and product owner.

---

## Live API

```
https://myez-odooapi-production.up.railway.app
```

---

## Stack

| Layer | Technology |
|---|---|
| iOS App | Swift, SwiftUI (UIKit app delegate, a few legacy view controllers) |
| API Middleware | FastAPI on Railway |
| ERP | Odoo 19 — ezinflatables.odoo.com |
| Realtime Database | Firebase Realtime Database |
| Auth (end users) | Firebase Auth (email/password) |
| Auth (admin) | Firebase Auth — myez-admin.web.app only |
| Cloud Jobs | Google Cloud Run |
| Push Notifications | FCM v1 |
| Product Images | Dropbox — shared folder links per SKU |
| Deal/Profile Images | Firebase Storage |
| Mini-game | HTML5 canvas in WKWebView — bundled, not hosted |
| App Shop | Odoo website via WebView |
| Admin Panel | Single HTML file on Firebase Hosting |

---

## Repos

| Repo | Description |
|---|---|
| github.com/javiergomezgit/MyEZ-App | iOS app (this repo) |
| github.com/javiergomezgit/myez-odoo-api | FastAPI middleware |
| github.com/javiergomezgit/ezclock-api | EZClock internal app |

---

## Setup

```bash
git clone https://github.com/javiergomezgit/MyEZ-App
cd MyEZ-App
pod install
open MyEZ.xcworkspace
```

---

## Key Views

| View | Description |
|---|---|
| LoginView | Firebase Auth email/password login + signup |
| ProfileView | Reads from Firebase — name, rank, owned weight, company |
| MyEZView | Virtual warehouse — owned units grid with Dropbox images |
| DealsView | Reads `dealsLinks` node, sorts by `sort`. Does **not** filter expired |
| LeaderboardView | Top customers ranked by weight, personal placement row |
| GamificationView | Tier progress, distance to next tier, rank badge |
| DownloadUnitSheet | Fetches Dropbox link per SKU — manual + photo downloads |
| MiniGameView | Weekend Warrior — bundled HTML5 game, coins convert to EZ Points |

---

## Auth Flow

1. User logs in via Firebase Auth (email + password)
2. Firebase UID used as primary identifier and node key
3. User data read from `users/{firebaseUID}/` in Firebase Realtime Database
4. FCM token registered to `users/{firebaseUID}/fcmTokens/{deviceKey}`

> iOS never calls Odoo directly. All Odoo XML-RPC is server-side via FastAPI.

---

## Firebase Structure

```
users/
  {firebaseUID}/
    uid: string                     — Firebase UID (primary key)
    partner_id: int                 — res.partner ID from Odoo
    name: string
    email: string
    phone: string
    zipCode: string
    company_name: string
    profile_image_url: string
    owned_weight: int               — cumulative lbs owned
    typeuser: string                — rank tier name
    activeAt: int                   — Unix timestamp
    createdAt: string
    createdIn: string               — "shopify" | "my_ez" | "web_shop" | "sm_manual"
    subscribed: bool
    fcmTokens/
      {deviceKey}: string
    units/
      {SKU}/
        qty: int
        product_id: int

dealsLinks/
  {timestamp}/
    name, sort, imageURL, emoji, actionType, actionValue, expiresAt

rank_cache/
  {partner_id}: string             — rank tier name

appConfig/
  ios/
    minimumVersion: string          — forced-update gate; absent means no gate
    message: string                 — optional copy for the update screen
    appStoreURL: string             — optional; the Update Now button's target
```

> `appConfig` does not exist yet. Creating it arms the forced-update gate, which
> blocks every build older than `minimumVersion`. It also needs a public read
> rule — without one, guests can't read it and the gate silently never fires.

---

## Rank Tiers

| Rank | Owned Weight | Discount | Monthly Prize |
|---|---|---|---|
| Minimumweight | 0 lb | 0% | $20 credit |
| Flyweight | 1,000 lb | 2% | $40 credit |
| Bantamweight | 2,000 lb | 3% | $60 credit |
| Featherweight | 4,000 lb | 4% | $90 credit |
| Lightweight | 6,000 lb | 5% | $100 credit |
| Middleweight | 9,000 lb | 6% | $150 credit |
| Heavyweight | 13,000+ lb | 7% | $150 credit |

- Rank is permanent — never resets
- Discount applies automatically on every purchase
- Tier promotion fires a push notification + immediate discount upgrade
- App always shows lbs needed to reach next tier

---

## Monthly League System

- Leaderboard resets on the 1st of every month
- Each customer competes only within their own tier
- Top point earner wins store credit or equivalent catalog product
- Minimumweight customers compete from day one — no purchase required

### Points Engine (resets monthly)

| Action | Points |
|---|---|
| Purchase (per $1,000 spent) | 100 pts |
| Referring a new customer | 50 pts |
| Watching a product video | 20 pts |
| Sharing a deal | 15 pts |
| Reading an article | 10 pts |
| Daily login streak | 5 pts |
| Tapping a deal | 5 pts |
| Weekend Warrior mini-game | 1 pt per 15 coins, max 100 pts/day |

---

## Weekend Warrior Mini-game

HTML5 canvas game in `MyEZ/Games/minigame.html`, opened from the floating button
on the Deals page. Runs in a `WKWebView` loaded from the **app bundle** — it is
not hosted, so changing the game requires a new App Store submission.

**Award rule**

- 15 coins = 1 EZ Point
- Capped at 100 EZ Points per day
- Leftover coins bank and carry indefinitely until they convert — nothing is
  rounded away
- The daily cap is the one exception: once a day is maxed out, that day's
  remaining coins are spent rather than carried
- Quitting mid-run still banks the coins earned so far
- Guests earn nothing — a Firebase session is required

Scores are stored per game at `users/{uid}/gameScores/{gameKey}/{autoId}`. EZ
Points are **derived**, not stored: the ledger replays those rows in play order.
Awards write `users/{uid}/pointTransactions/game_{gameID}` and increment
`leaderboards/{yyyy-MM}/{uid}/score`.

Sprites (`ww-*.png`) live beside the HTML. `MyEZ/Games` is a synchronized folder
group, so files dropped there are bundled automatically — and a missing sprite
produces an artless game rather than a build error.

---

## User Registration — Phase 1 (3 paths)

### 1. Shopify Webhook
Trigger: `customers/create` → `POST /shopify/customer-created`
Creates Odoo portal user + Firebase entry. `createdIn: "shopify"`

### 2. MyEZ App Signup
Firebase Auth creates account → FastAPI creates Odoo records → Firebase write.
`createdIn: "my_ez"`

### 3. Sales Master CSV Import
```bash
python3 SM-Importer/run_all.py --customers /path/to/customers.csv --purchases /path/to/purchases.csv
```
`run_all.py` runs the four scripts in order: `sm_customers.py` (Auth users + profiles),
`sm_purchases.py` (transactions, units, `owned_weight`), `update_ranks.py` (`typeuser`,
rank-up FCM), `update_leaderboard.py`. Either CSV may be omitted; ranks and the
leaderboard always run afterwards. A single script also runs on its own, e.g.
`python3 SM-Importer/sm_customers.py --csv /path/to/customers.csv`.

Customer CSV columns: Name, Company, Address, Address 2, City, State, Zip, Phone, Email, CreatedOn, SalesRep

- Skips rows missing email or name
- Duplicate email in Odoo → skip
- Same email twice in CSV → add delivery address to existing partner
- Firebase Auth user created silently — no email is sent at import time. The customer
  activates by tapping Create Account in the app, hitting `emailAlreadyInUse`, and using
  "Email Me a Link" (`sendSetPasswordLink`), which sends the Firebase password-reset
  action link they use to set a first password.
- `createdIn: "sm_manual"`

---

## FastAPI Endpoints

| Method | Endpoint | Description |
|---|---|---|
| GET | /ping | Health check |
| GET | /clients/odoo | Client list from Odoo |
| GET | /clients/odoo/ranking | Clients ranked by weight |
| GET | /clients/owned-units/{partner_id} | Owned units + rank |
| GET | /products | Published products |
| GET | /products/image/{sku} | Dropbox shared folder URL |
| POST | /shopify/customer-created | Shopify webhook |
| POST | /notify/register-token | Register FCM token |
| POST | /notify/user/{partner_id} | Push to all user devices |
| POST | /gamification/check-rank-changes | Manual bulk rank check |

Full backend docs: github.com/javiergomezgit/myez-odoo-api

---

## Odoo Configuration

- **URL:** https://ezinflatables.odoo.com
- **DB:** devops-ghost-test-ezinflatables-main-14244209
- **Company ID:** 25 / **Portal Group ID:** 10
- **Portal user creation:** `"group_ids": [[6, 0, [10]]]` — Odoo 19 only
- Do NOT use: `groups_id`, `sel_groups_*`, `share: True` — broken in Odoo 19

---

## Railway Env Vars

```
ODOO_URL / ODOO_DB / ODOO_USER / ODOO_PASSWORD
FIREBASE_SERVICE_ACCOUNT    — base64-encoded service account JSON
SHOPIFY_WEBHOOK_SECRET
DROPBOX_TOKEN / DROPBOX_REFRESH_TOKEN
DROPBOX_APP_KEY             — z0wqyom5n6h3nbv
DROPBOX_APP_SECRET
```

---

## Live URLs

| Service | URL |
|---|---|
| FastAPI | https://myez-odooapi-production.up.railway.app |
| Firebase DB | https://myezfirebase.firebaseio.com |
| Admin Panel | https://myez-admin.web.app |
| Cloud Run | https://odoo-sync-o3ey4wctia-uc.a.run.app |
| Odoo | https://ezinflatables.odoo.com |

---

## Phase Roadmap

**Phase 1 — Live (Manual Bridge Mode)**
App is live. Registration automated. Orders and weight updates are manual
during transition from Sales Master to Odoo. Orders in Odoo do not
auto-sync to Firebase yet.

**Phase 2 — Planned (Full Odoo Migration)**
Shopify and Sales Master retired. Odoo becomes order engine and website
host. Purchases auto-trigger Firebase updates and gamification.

**Phase 3 — TBD** after Phase 2 ships.

---

## Active Backlog

Tracked in Notion (Power / MyEZ App / MyEZ Tasks). The short version as of
2026-11-13, while 1.1.0 is being prepared for the App Store:

| Task | Priority |
|---|---|
| Demo account for App Review — every Firebase tab is gated, so a reviewer sees four locked tabs without one | Critical |
| `PrivacyInfo.xcprivacy` missing from the app target (ITMS-91053) | High |
| Privacy policy covers the Shopify store, not the app's own data collection | High |
| Firebase email enumeration protection still off | High |
| Invoice email system (Gmail API) | High |
| Auth email custom domain still `NOT_STARTED`, Hotmail filters the mail | High |
| A deal advertises 15% off; the cart shows 20% | Medium |
| Age rating — the embedded browser is unrestricted, which means 17+ unless it is fenced in | Medium |
| Cloud Run sync job documentation | Medium |

**Done since the last update:** the in-app browser's missing margins and missing
back button. 1.1.0 adds content insets plus a red toolbar with back, forward and
home. Submission material is in `APP-STORE-SUBMISSION.md` and
`APP-STORE-LISTING.md`.

---

## Author

Javier Gomez — Senior Software Engineer
