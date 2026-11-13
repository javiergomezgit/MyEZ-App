# Testing backlog

Checks that could not be completed in a session, and what specifically is needed to
close each one. Written because the Notion connector is unavailable — move these to
Notion when it is back, then delete them here.

Last updated: 2026-11-13.

---

## 1. The `prefix(5)` deals cap has never actually been observed as fixed

**Status:** parked by the owner on 2026-11-13 ("i dont care about a 6th deal for now").
**Area:** Deals. **Priority:** low — but it is an *unverified* fix, not a verified one.

`DealsViewModel.load()` used to cap the feed with `Array(items.prefix(5))`. The cap was
removed in `4eb9a8a` and `self.deals = items` is what ships now.

The problem is that `dealsLinks` has had **exactly 5 rows** on both test runs
(2026-11-13, twice). At 5 rows the capped code and the fixed code produce byte-identical
output and byte-identical diagnostics:

```
✅ dealsLinks: 5 rows in Firebase, 5 shown
```

So the fix rests on reading the diff, not on observing behaviour. It is very probably
fine — the line is gone — but no test has distinguished the two versions.

**To close:** add a 6th row to `dealsLinks` in Firebase and open the Deals tab. The
diagnostic should read `6 rows in Firebase, 6 shown` and all six should render. One tap,
once the row exists.

**Do not** "fix" the other `prefix(5)` in `MyEZViewModel.swift` while doing this — that
one is the leaderboard top five and is deliberate.

---

## 2. Expired deals have no coverage in the current data

**Area:** Deals. **Priority:** medium.

`DealItem.isExpired` disables the card's button, and `handleAction` refuses expired deals
outright with `⚠️ Ignored action on expired deal …`. This was verified in an earlier
session, but every row in `dealsLinks` and `pointsActivities` is now non-expired, so the
2026-11-13 run exercised only the `isExpired == false` branch.

**To close:** leave one row with an `expiresAt` in the past. Its badge should read
"Expired", its button should be disabled, and tapping it should log the warning rather
than act. Both branches then get covered in a single pass.

---

## 3. `call_now` cannot be tested in the simulator

**Area:** Deals. **Priority:** medium.

`handleAction` opens `tel://<digits>` for `call_now` deals. The iOS Simulator has no
Phone app, so the tap is a silent no-op there — it neither proves the number is right nor
that the URL is well-formed. Verified only that it does not crash.

**To close:** tap **Call Now** on "Call in to place an order!" on a real device and check
the dialer opens with the right number.

---

## 4. Mail sheet dismissal needs a real device

**Area:** Contact / Deals (`email_now`). **Priority:** medium.

`EmailSender` was made a singleton in `6a0ad7e` because a local instance deallocated
before `mailComposeDelegate` fired, leaving the sheet stuck. `canSendMail()` is false in
the simulator, so the fix cannot be exercised there.

**To close:** on a device with a Mail account configured, open the mail sheet from
Contact and from an `email_now` deal, then Cancel. The sheet should dismiss.

---

## 5. Deal discount does not match the card copy

**Area:** Deals / store data. **Priority:** worth a look — it is a public price claim.
**Found:** 2026-11-13.

The "Get World Cup Ready" card says **15% OFF Soccer Dart + Movie Screen Game**. Adding it
to the cart produced:

| | |
|---|---|
| Price | $995 USD |
| Compare-at | $1,245 USD |
| Saving shown | $250 USD — **20.1%**, not 15% |

No discount code was applied in the cart. This may be entirely correct if $1,245 is a list
price, $995 the standing sale price, and the 15% comes off at checkout via a code — that
could not be determined from the cart screen.

**To close:** confirm what the 15% is supposed to apply to, and whether a code is meant to
be attached to this deal.

---

## 6. Firebase console / DNS items (owner only)

Carried over from the EZ-92 investigation. None of these are code.

- Verify the Firebase custom email domain (Authentication → Templates → custom domain).
  The DNS on `ez-inflatables.com` is already published and valid, but
  `customDomainState` is `NOT_STARTED`, so auth mail still sends from
  `myezfirebase.firebaseapp.com`.
- Add DMARC to `ez-inflatables.com`:
  `_dmarc.ez-inflatables.com TXT "v=DMARC1; p=none; rua=mailto:dmarc@ez-inflatables.com"`.
  `p=none` only monitors; safe to add immediately.
- Enable email enumeration protection. `accounts:sendOobCode` currently returns
  `EMAIL_NOT_FOUND` and `createAuthUri` returns `registered: true/false`, and the API key
  ships inside the app — so anyone can test whether an address has a MyEZ account.
- Delete the duplicate SPF record on `ezinflatables.com` (the non-hyphenated domain). Two
  SPF records is a PERMERROR under RFC 7208; SPF fails outright for every message from
  that domain. The full detail is in the EZ-92 findings.
