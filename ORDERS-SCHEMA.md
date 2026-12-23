# Orders data — schema and backend requirements

Draft for Notion #113. Written 2026-12-22.

> **Settled 2026-12-23 — the path question in §7.1 is closed, the other way.** The backend
> shipped per-line stages under **`users/{uid}/orders/{orderNo}/lines/{lineId}/stage`**, not
> under a new top-level `orders/{uid}`. 315 orders and 1,225 units were backfilled for
> Dec 1–23, plus amounts for 317 orders, and the 10:30 PM job keeps them current. The app now
> reads that one node for both displays and no longer looks for a top-level node, so the
> security rule proposed in §4 is not needed. Everything in §2 (stages), §3 (requirements) and
> §6 (app side) still holds — only the path changed.
>
> Two consequences of the backfill, handled in the app: Complete orders came back as far as
> 2022, so Open Orders excludes any order whose `status` is Complete or cancelled regardless
> of balance, and stage strips are shown only for units on an order still in motion — a
> Complete order would otherwise put a full bar under nearly every unit owned.

Feeds two displays on the MyEZ tab, which measure **different things**:

- **One progress bar per open order, measuring money.** Fill is
  `amountPaid ÷ total` — how much of that order the customer has paid, not how far
  along it is. Several open orders means several bars, one each.
- **A small progress bar and a status line under each unit, measuring stage.** Fill is
  the unit's position in the stage list from §2. The status reads "In Production",
  "Delivered", "Coming 14 Jan" and so on.

Keeping these apart matters: an order can be paid in full and still be weeks from
shipping, and a unit can be delivered on an order that still carries a balance. One
bar must never be derived from the other.

> **The stage list in this document is a placeholder.** Every `stage` value below is
> invented. Nothing should be built against these names. Replace §2 with the real
> list before the job writes a single row; everything else here is independent of
> what the stages turn out to be.

---

## 1. Shape

Orders live under the user, same as `units` and `gameScores`:

```
orders/
  {uid}/
    {orderId}/
      orderNumber   string   "SO-12345"      as the customer sees it
      status        string   "open" | "closed" | "cancelled"
      stage         string   stage key, from §2
      placedAt      number   epoch seconds, UTC
      updatedAt     number   epoch seconds, UTC — when the job last touched this row
      total         number   12450.00
      amountPaid    number   8300.00         drives the order progress bar
      balanceDue    number   4150.00         0 when paid in full
      currency      string   "USD"
      etaAt         number   epoch seconds, UTC — omit entirely if unknown
      lines/
        {lineId}/
          sku       string   "BB2355"        must match a key in users/{uid}/units
          qty       number   2
          unitPrice number   2075.00
          stage     string   stage key — per-unit, may differ from the order's
          etaAt     number   epoch seconds — this line's date, omit if unknown
```

A worked example:

```json
{
  "orders": {
    "kJ3nR...uid": {
      "SO-12345": {
        "orderNumber": "SO-12345",
        "status": "open",
        "stage": "in_production",
        "placedAt": 1764547200,
        "updatedAt": 1766361600,
        "total": 12450.00,
        "amountPaid": 8300.00,
        "balanceDue": 4150.00,
        "currency": "USD",
        "etaAt": 1767456000,
        "lines": {
          "1": { "sku": "BB2355",   "qty": 2, "unitPrice": 2075.00, "stage": "in_production", "etaAt": 1767456000 },
          "2": { "sku": "CEZ-SP04", "qty": 1, "unitPrice": 8300.00, "stage": "quality_check", "etaAt": 1766851200 }
        }
      }
    }
  }
}
```

### Why this shape

**Keyed by uid, not by order number.** The app reads `orders/{uid}` and nothing else,
so a customer's whole order list is one read and the security rule is one line.

**`stage` is a key, not a label.** The app owns the display text. Renaming
"In Production" to "Being Built" is then an app change, not a data migration across
every historical order.

**`lines` is a map, not an array.** Firebase has no arrays — a JSON array becomes
integer keys and reorders badly on partial update. Any stable string works as
`lineId`: the MySQL line id is ideal.

**`amountPaid` is stored, not derived.** The app could compute `total - balanceDue`,
but a credit, a partial refund or a rounding difference would then make the bar
disagree with the balance printed beside it. Write all three and let them be checked
against each other.

**`etaAt` exists on both the order and the line.** "Coming 14 Jan" is shown per unit,
and two lines on one order can ship on different dates. The order's `etaAt` is the
headline date; a line's own value wins for that unit when present.

**Money is a number.** The app has an `intFromAny` helper precisely because existing
data arrives as `Int`, `Double`, `NSNumber` or `String` interchangeably. Don't extend
that mess here — write JSON numbers, two decimal places, never strings, never
`"$4,150.00"`.

---

## 2. Stages — confirmed

From the SalesMaster spec, 2026-12-22. Bar fill is step ÷ 5.

| step | key | label |
|---|-----|-------|
| 1 | `not_shipped` | Not Shipped |
| 2 | `in_progress` | In Progress |
| 3 | `ready_for_shipment` | Ready for Shipment |
| 4 | `in_transit` | In Transit |
| 5 | `complete` | Complete |

`complete` means shipped or picked up. **SalesMaster does not record delivery**, so the app
never says "Delivered" — it would be claiming knowledge the business doesn't have. The final
stage reads "Complete".

Implemented in `OrderStage` (`MyEZViewModel.swift`). A key not in this list parses as `nil`
and renders "Status unavailable" rather than a wrong bar.

---

## 3. Backend requirements

For whoever extends the daily MySQL → CSV → Firebase job.

### 3.1 Identity — the one genuinely hard part

MySQL keys customers its own way. Firebase keys everything by **Firebase uid**, which
only exists once that customer has created an account in the app. The job must resolve
one to the other, and there is no mapping today.

Requirements:

- Resolve by **email**, lowercased and trimmed, as the only field both systems hold.
- Maintain an index — `emailToUid/{sanitizedEmail}: uid` — written when a profile is
  saved. Scanning all of `users` per run doesn't scale and reads the whole table.
- An order whose email matches no account is **not an error**. Skip it and count it.
  Plenty of customers have never installed the app. Log the count; a sudden jump means
  the index is broken.
- **Never invent a uid, and never write orders to a uid you are not certain of.** Writing
  one customer's order totals under another customer's account is the worst failure this
  job can have.

### 3.2 Writing

- **Use the Admin SDK with a service account.** Not the web API key, not a signed-in
  user. The rules in §4 deny client writes outright; the Admin SDK bypasses rules.
- **Patch, never overwrite.** `update()` on `orders/{uid}/{orderId}`, never `set()` on
  `orders/{uid}` — a `set()` on the parent deletes every order not in that payload. If a
  run ever produces a partial CSV, `set()` silently wipes real data and `update()` doesn't.
- **One multi-path update per order**, so an order is never half-written mid-crash.
- **`orderId` must be a sanitized, stable key.** Firebase forbids `. $ # [ ] /` in keys.
  Derive from the order number, substituting a `-`, and keep the raw value in
  `orderNumber`. Stable across runs — a changing key creates duplicates every day.
- **Always set `updatedAt`**, every run, even when nothing else changed. It's how the app
  tells "paid in full this morning" from "this row has been stale for three weeks".
- **Idempotent.** Running twice must produce the same tree as running once.

### 3.3 Cancellations and disappearances

An order vanishing from the CSV is ambiguous — cancelled, archived, or the export broke.

- **Don't delete on absence.** Write `status: "cancelled"` when MySQL says cancelled.
- An order that simply stops appearing keeps its last known state. The app shows it as
  stale rather than silently losing a customer's record.
- Purge only deliberately, by a separate job with its own rules.

### 3.4 Volume and safety rails

- Only **open orders plus the last 12 months** of closed ones. The app reads the whole
  node on every MyEZ load; unbounded history makes that read grow forever.
- **Abort the run if the CSV is implausibly small** — say under 50% of the previous
  row count. A truncated export that gets written row by row is how good data turns
  into a half-empty tree.
- Log per run: rows read, orders written, emails unmatched, rows skipped as malformed.

### 3.5 Don't repeat these

Two traps this codebase already has; don't extend them into `orders`.

- **No placeholder children.** `users/{uid}/units` contains a literal `"SKU"` child that
  the app skips by special case. Don't write a `"ORDER"` sentinel.
- **One spelling per field.** Existing data has `typeuser`/`typeUser`,
  `imageURL`/`imageUrl`/`image_url`, and the app carries alias helpers to cope. The names
  in §1 are the only spellings; camelCase throughout.

---

## 4. Security rules — proposed, not applied

Production rules are not to be changed without sign-off, so this is for review only:

```json
"orders": {
  "$uid": {
    ".read": "auth != null && auth.uid === $uid",
    ".write": false
  }
}
```

A customer reads their own orders and nothing else. All writes come from the Admin SDK,
which bypasses rules entirely — so `".write": false` locks out every client without
affecting the job. Order totals and balances are commercially sensitive; this node should
never be readable across accounts.

---

## 5. Where to run it

You asked whether to keep extending the current scheduled task or move to Railway.

**Keep it where it is for now.** The job already runs, already pulls the CSV, already
authenticates to Firebase. Adding a second writer to an existing working job is a much
smaller change than relocating it, and the schema above doesn't care where it runs from.

Move it when one of these becomes true, not before:

- You need it more than daily. Order stages change through the day, and a customer
  watching a progress bar that updates once overnight will notice.
- The run becomes something you need to monitor, retry, or alert on.
- The machine it's on becomes a single point of failure you can't tolerate.

The identity index in §3.1 is the part worth building carefully regardless of host.

---

## 6. App side — once data exists

Not blocked on the real stages; the display layer is a lookup table.

- A view model reading `orders/{uid}` once per MyEZ load, alongside the existing units read.
- A stage-key → label + index map, as the single place the order of stages is known.
- Two sections below "Your Products": open orders with a progress bar and balance, and
  a stage chip on each unit card, matched by `lines.sku`.

Sections 2 and 3 of #112 stay blocked until §2 of this document is real.

---

## 7. Answers to the backend's two questions

### 7.1 Path: top-level `orders/{uid}`, not `users/{uid}/orders`

Three reasons, the third being the one that matters:

1. **`users/{uid}` is read whole on every sign-in.** `AuthService.loadOrCreateFirebaseProfile`
   does `observeSingleEvent` on `users/{uid}`, which pulls down every child — profile,
   `units`, `transactions`, `rank_update`, and today `orders` too. Orders are the fastest
   growing of those and none of it is needed at sign-in. Moving them out makes that read
   smaller every month instead of larger.
2. **Separate read rules.** Order totals and balances are commercially sensitive and deserve
   their own rule, rather than inheriting whatever `users/{uid}` ends up with.
3. **It puts orders out of reach of the app's one destructive write.** See §7.2 — the app has
   a `setValue` on `users/{uid}`. While it is currently gated, a node that doesn't live under
   `users/{uid}` cannot be erased by it, today or by some future edit to that code.

Keep writing the current `users/{uid}/orders` until the app ships its reader for the new node.
The app reads `orders/{uid}` first and falls back to the old node for payment bars, so both
work during the changeover. Say when `orders/{uid}` is backfilled and the fallback comes out.

### 7.2 Missing balances: yes, the app has one full-record write — but it is gated

The app writes `users/{uid}` wholesale in exactly one place:

`AuthService.swift:189`, in `createFirebaseProfile`, a `setValue` with a fixed starter record:
`name`, `email`, `createdIn`, `zipCode`, `activeAt`, `typeuser: "minimumweight"`,
`owned_weight: 0`, `units: {"SKU": 1}`, `company_name`, `createdAt`, `phone`, `fcmTokens`,
`profile_image_url`, `subscribed`.

`setValue` replaces the node, so if this ran against an existing customer it would erase
`units`, `transactions`, `owned_weight`, `rank_update` and `orders` in one shot — and reset
the rank to minimumweight. It is also the origin of the `"SKU": 1` placeholder child.

**It is guarded.** Both callers reach it only when the record is absent: the sign-up path
(new account), and `loadOrCreateFirebaseProfile`, which calls it from the `else` of
`if snapshot.exists()`. A *failed* read goes to a separate error closure and does not create.
So an ordinary sign-in by an existing customer cannot trigger it.

Everything else the app writes is a patch or a leaf: `updateChildValues` for profile fields
and `subscribed`, and `setValue` on single children (`activeAt`, `profile_image_url`,
`fcmTokens/{device}`, `gameScores`, `pointTransactions`). **Nothing in the app writes
`orders` or `units` at all.**

So for the Dec 18 disappearance, in order of likelihood:

1. **Delete Account was used on the test account.** `ProfileViewModel.swift:199` does
   `removeValue()` on `users/{uid}` — a deliberate, total delete. Signing up again afterwards
   produces a *new* uid, so the nightly job keeps writing to the old one and the new account
   looks permanently empty. This fits "disappeared and didn't come back" exactly.
2. **The order left whatever window the job writes**, or its status changed so it stopped
   being exported.
3. **The gated `setValue` fired** because the record genuinely was absent at that moment —
   which, if it happened, means something else had already removed it.

Worth checking first: does the uid the backend writes to still match the uid the test account
signs in with? If they differ, cause 1 is confirmed.

**Recommended regardless:** change `createFirebaseProfile` to `updateChildValues`, and drop
`units`, `owned_weight` and `typeuser` from the starter payload so the app never seeds
backend-owned fields. The create would then be additive and incapable of erasing anything,
whatever future edits do to the guard. Small change; worth doing before this grows a second
caller. Not done yet — it touches auth, so it wants its own ticket and a deliberate test.

### 7.3 Two smaller things from the spec

- **Lines are grouped by `lineId`, as asked.** But the units grid is keyed by SKU — it comes
  from `users/{uid}/units`, which is `{sku: qty}`. When one SKU appears on several lines at
  different stages, the card shows the **least advanced** of them, since that is what the
  customer is still waiting on. One card cannot show two stages; if that turns out to matter,
  the grid needs to be per line rather than per SKU, which is a bigger change.
- **A unit on order but not yet owned will not appear at all**, because the grid is driven by
  `units`. If SalesMaster only adds to `units` once an order completes, customers cannot see
  the thing they are most curious about — the one still in production. Worth confirming when
  `units` gains a SKU.
