# Orders data — schema and backend requirements

Draft for Notion #113. Written 2026-12-22.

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

## 2. Stages — PLACEHOLDER, REPLACE THIS

Invented, ordered, for wiring only:

| # | key | placeholder label |
|---|-----|-------------------|
| 1 | `order_received` | Order Received |
| 2 | `in_production` | In Production |
| 3 | `quality_check` | Quality Check |
| 4 | `ready_to_ship` | Ready to Ship |
| 5 | `shipped` | Shipped |
| 6 | `delivered` | Delivered |

The progress bar is `index ÷ count`, so the list must be **ordered** and **complete** —
every state an order can be in, including the unhappy ones (on hold, back-ordered,
awaiting deposit). An order that lands on a stage the app doesn't know renders as
"Status unavailable" rather than a wrong bar.

**What's needed from you:** the real ordered list, each with a key and the label a
customer should see. Keys lowercase snake_case, stable forever — the label can change
freely afterwards, the key cannot.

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
