# Formal models

TLA+ models of the core scheme and the charge drafts, checked with
[everystate](https://github.com/mattzcarey/everystate), a TLC-compatible model checker. Each
model is the servers a draft requires, facing any request a client can build, honest or not.
Each invariant names the requirement IDs it checks (`specs/requirements.lock`).

| Model | Drafts | Checks |
| --- | --- | --- |
| [`core/PaymentAuth.tla`](core/PaymentAuth.tla) | `draft-httpauth-payment-01`, `draft-payment-intent-charge-00` | Single use under concurrent requests, Challenge binding and expiry, other authentication before payment, no effects without payment, Receipts only on success, 401 and 404 consume nothing |
| [`tempo-charge/TempoCharge.tla`](tempo-charge/TempoCharge.tla) | `draft-tempo-charge-00` | No transfer pays twice across modes, realms and instances with their own records; when hash Credentials are allowed; memos per mode; broadcast-pending retries; record lifetime |
| [`tempo-payment/TempoPayment.tla`](tempo-payment/TempoPayment.tla) | `draft-tempo-charge-00` | Every request and every transaction of up to two transfers, in both orders: amounts, splits, currency and memos pay every recipient in full, the primary recipient always gets something, order doesn't matter, pre-standard memos are refused, and what an honest client builds is accepted |
| [`tempo-modes/TempoModes.tla`](tempo-modes/TempoModes.tla) | `draft-tempo-charge-00` | Every supported-mode set, memo, feePayer and fee balance: `supportedModes` is never empty and omitted only when both modes work, every mode an honest client picks is accepted, and a sponsoring server issues Challenges only while it can pay fees |
| [`tempo-client/TempoClient.tla`](tempo-client/TempoClient.tla) | `draft-tempo-charge-00` | Every request a malicious server can send: the client signs only within budget, in the expected currency, to the expected payee and split recipients, with the payee left something |
| [`tempo-proof/TempoProof.tla`](tempo-proof/TempoProof.tla) | `draft-tempo-charge-00` | Zero-amount proof Credentials: no replay across Challenges, realms, accounts, chains or legacy versions, no forgery, access keys only for their accounts, proofs only for zero amounts |
| [`stripe-charge/StripeCharge.tla`](stripe-charge/StripeCharge.tla) | `draft-stripe-charge-00` | One charge per Challenge, Receipts only for a succeeded PaymentIntent, recovery after a crash through the idempotency key, Connect routing from server configuration, Connect fee and transfer bounds |

Session isn't modelled yet: its draft has no requirement IDs.

## Run

```bash
npm install -g everystate@0.4.5   # or brew install mattzcarey/tap/everystate
make formal
```

`.github/workflows/formal.yml` runs the same script on pull requests that change `formal/` or
the ledger. All configs take about ten seconds. TLC reads the same files: run
`tlc2.TLC -deadlock -config <cfg> MC.tla` in a model directory to cross-check.

## Configs

Each model directory has an `MC.tla` with the finite instance and one `MC*.cfg` per check:

- **No `expect` line:** every listed invariant holds in every reachable state.
- **`\* expect: <Invariant>`:** the checker must report that invariant violated. Witnesses
  (`MC_witness_*`) show the behavior the invariants constrain is reachable, so they don't hold
  vacuously. Broken variants (the `Variant` constant) drop one rule and show the property it
  carries fails without it.
  Findings (`MC_finding_*`) are gaps in the drafts as written.

## Findings

Open questions for the drafts, not fixed here:

- **One transfer can pay both the primary amount and a split**
  (`tempo-payment/MC_finding_shared_transfer.cfg`). The draft lists what the primary recipient
  and each split recipient receive (`req-tempo-charge-013`, `req-tempo-charge-014`) but not that
  a transfer counts toward one of them only. When a split pays the primary recipient, checking
  each on its own accepts a single transfer for both, and the payer underpays. The passing model
  counts each transfer once.

- **Two records can count one plain transfer** (`tempo-charge/MC_finding_plain_race.cfg`). Two
  realms, or two instances that keep their own accepted-transfer records, that share a recipient
  both pass the pre-broadcast check for one pull transaction whose transfer has no attribution
  memo, both send it, and both settle on their broadcast-pending records
  (`req-tempo-charge-054`, `req-tempo-charge-055`). An attribution memo on pull transfers, or one
  record per recipient, closes it.
- **One record can count a plain transfer twice after eviction**
  (`tempo-charge/MC_finding_evict_race.cfg`). An entry may go once the Challenge it paid expires
  (`req-tempo-charge-061`). A second Challenge at the same realm that passed the pre-broadcast
  check before the transaction landed can then settle the same transfer on its pending record
  (`req-tempo-charge-055`). Keeping entries until every pending record for the transaction is
  gone, or the same attribution-memo fix, closes it.
- **A `methodDetails.memo` can collide with an attribution memo**
  (`tempo-charge/MC_finding_memo_collision.cfg`). Nothing stops a request's memo from being in
  attribution format. One that matches another realm's Challenge lets a pull settlement be
  redeemed there as a hash Credential (`req-tempo-charge-047`).

- **Retry with a new SPT charges twice** (`stripe-charge/MC_finding_new_spt.cfg`). The
  idempotency key covers the Challenge id and the SPT (`req-stripe-charge-008`). If the server
  crashes after Stripe charged and before it marked the Challenge used, a client that retries
  the same Challenge with a new SPT gets a second PaymentIntent. A key derived from the
  Challenge id alone makes Stripe return the first PaymentIntent, or refuse the mismatched
  parameters, instead.
- **A crash before expiry leaves the payer charged and refused**
  (`stripe-charge/MC_finding_expiry.cfg`). Servers check expiry before the SPT
  (`req-stripe-charge-004`), so a retry after the Challenge expires gets a 402 though Stripe
  charged the first attempt. The draft doesn't say whether the server delivers, refunds or
  neither. `MC_no_expiry.cfg` shows the payer is never refused when the Challenge can't expire.

## What the models leave out

- Encodings: base64url, JCS, field syntax, HMAC computation, `Accept-Payment`, caching and TLS.
  The conformance vectors in `tempoxyz/mpp-tools` cover those.
- More than one split, and transactions of more than two transfers.
- Tempo fee sponsorship beyond when hash Credentials are allowed and whether a sponsor's
  fee balance covers its Challenges: the fee-payer signature and fee-token fields are
  encodings for the test vectors.
- Liveness: that a charged payer is eventually served or refunded.

`formal/check.sh` ends with how many of each modelled draft's requirement IDs the models cite.
