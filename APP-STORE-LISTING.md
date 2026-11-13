# App Store Connect listing — MyEZ 1.1.0

Copy to paste into each App Store Connect field. Character counts are shown against Apple's
limits. The technical/compliance side (privacy manifest, demo account, age rating, encryption)
is in `APP-STORE-SUBMISSION.md` — this file is the listing copy only.

Everything describes features that exist in the build. Nothing here promises something the app
does not do.

---

## App Name — limit 30

```
MyEZ by EZ Inflatables
```
*(21 characters)*

The bundle display name is currently **"My EZ"** with a space. Pick one and make them match —
a store listing called "MyEZ" installing an icon labelled "My EZ" looks like a mistake.

**Alternative if you want the brand first:**
```
EZ Inflatables: MyEZ
```
*(20 characters)*

---

## Subtitle — limit 30

```
Shop, earn points, level up
```
*(27 characters)*

Alternatives:
```
Inflatables, deals & rewards
```
*(28 characters)*
```
Your inflatables rewards app
```
*(28 characters)*

---

## Promotional Text — limit 170

Editable any time without a new build — use it for current campaigns.

```
New: a faster, cleaner store browser with back, forward and home. Plus fresh deals and new ways to earn EZ Points every day.
```
*(123 characters)*

---

## Description — limit 4000

```
MyEZ is the customer app for EZ Inflatables — browse the full catalog, claim deals, and earn
rewards for being part of the EZ family.

SHOP THE FULL CATALOG
Browse every inflatable in stock right inside the app. Search, filter by category, check
dimensions and availability, and add items straight to your cart. Your email is filled in
automatically at checkout, so ordering takes a few taps.

DEALS WORTH CHECKING
A dedicated Deals tab with current offers and promotions. Every deal shows exactly what you get
and when it ends, with a live countdown so you know how long you have. Tap through to the
product, call to order, or add it to your cart on the spot.

EARN EZ POINTS
Collect EZ Points for the things you already do — sharing a post, leaving a review, following
along on social, or reading a tip from the EZ team. Each activity shows what it is worth before
you start.

PLAY AND EARN
A built-in mini-game turns coins into EZ Points, with a daily limit so it stays a bit of fun
rather than a grind.

CLIMB THE RANKS
Your rank grows with your inventory — Minimum Weight, Fly Weight, Bantam Weight, Feather Weight,
Light Weight, Middle Weight and Heavy Weight. See where you stand, what the next tier takes, and
how you compare on the monthly leaderboard.

YOUR UNITS IN ONE PLACE
Every unit you own, in one grid, with your total owned weight and current rank.

TALK TO A HUMAN
The Contact tab reaches the EZ Inflatables team directly by phone or email — no account needed.

EZ Points are a loyalty reward with no cash value. They cannot be purchased, transferred or
redeemed for money.

An EZ Inflatables account is required to use the app.
```

*(~1,660 characters — well inside the limit.)*

⚠️ **Two claims to confirm before you publish this.** I wrote them from the code, but check they
match how you want the business described:
- "Your email is filled in automatically at checkout" — this is real (the injected cart script
  fills the email field), but say so only if you are comfortable advertising it.
- The rank names above are the literal internal tier names from `checkTypeUser`. If the
  customer-facing names differ, use those instead.

---

## Keywords — limit 100 characters total, comma-separated, no spaces after commas

```
inflatable,bounce house,water slide,party rental,moonwalk,rewards,loyalty,deals,ez,inflatables
```
*(94 characters)*

Notes on the choices:
- Do **not** repeat words already in the App Name or Subtitle — Apple indexes those separately
  and repeating them wastes the budget. That is why "shop" and "points" are absent.
- Singular forms are enough; Apple handles plurals.
- No competitor brand names — that is a rejection risk.

---

## What's New in This Version — limit 4000

For 1.1.0:

```
A much better store browser, and fixes to Deals.

• New browser toolbar — back, forward and home, so you never get stuck deep in the catalog
• The store now fits the screen properly. Content no longer hides behind the status bar or the
  tab bar, so you can reach the top and bottom of every page
• Tidier header that leaves more room for what you are actually shopping for
• Fixed: tapping a deal opened the right page, then bounced you back to the store home a moment
  later. It stays where you sent it now
• Fixed: deals ending in a later year showed only the day and month, so a deal ending in December
  2027 looked like it ended in weeks. The year is now shown when it matters
• Faster, smaller app — removed unused components
```

These all correspond to real commits in this release: `e395182`, `b46c3bc`, `d7fc47e`, `a48507c`,
`2922d7a`, `00afc0d`, `0acc345`, `f6b85a2`, `460bc29`.

---

## Other fields

| Field | Value |
|---|---|
| **Primary category** | Shopping |
| **Secondary category** | Business *(optional — the loyalty/rank features justify it)* |
| **Support URL** | `https://www.ezinflatables.com/pages/contact` ✅ verified live ("Contact Customer Service") |
| **Marketing URL** | `https://www.ezinflatables.com` |
| **Privacy Policy URL** | `https://www.ezinflatables.com/policies/privacy-policy` ✅ verified live |
| **Copyright** | `2026 EZ Inflatables` |
| **Version** | 1.1.0 |
| **Price** | Free |
| **In-app purchases** | None |

**Support URL check.** My first guess, `/pages/contact-us`, returns **404**. The real page is
`/pages/contact` ("EZ Inflatables - Contact Customer Service"), confirmed live from the store's
sitemap. Use that one — a dead support URL is an easy rejection.

---

## Screenshots

iPhone-only, so one set at the largest iPhone size is enough; App Store Connect scales down.
Confirm the currently required sizes in App Store Connect — Apple changes them.

Suggested order, strongest first:

1. **Browse** — the catalog with the new red toolbar (shows the app is a real storefront)
2. **Deals** — a card with a live countdown
3. **Points** — the earning activities
4. **MyEZ** — rank badge and leaderboard
5. **Mini-game** — mid-play
6. **Profile / My Units** — the owned-units grid

Avoid putting the Sign-In Required screen in any shot.
