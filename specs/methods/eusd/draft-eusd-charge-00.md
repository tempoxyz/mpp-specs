---
title: MobileCoin eUSD Charge Intent for HTTP Payment Authentication
abbrev: eUSD Charge
docname: draft-eusd-charge-00
version: 00
category: info
ipr: noModificationTrust200902
submissiontype: IETF
consensus: true

author:
  - name: Michael Divine
    ins: M. Divine
    email: hello@fire.co
    org: Fire Wallet

normative:
  RFC2119:
  RFC3339:
  RFC4648:
  RFC8174:
  RFC8259:
  RFC8785:
  RFC9457:
  I-D.httpauth-payment:
    title: "The 'Payment' HTTP Authentication Scheme"
    target: https://datatracker.ietf.org/doc/draft-ryan-httpauth-payment/
    author:
      - name: Jake Moxey
    date: 2026-01
  I-D.payment-intent-charge:
    title: "'charge' Intent for HTTP Payment Authentication"
    target: https://datatracker.ietf.org/doc/draft-payment-intent-charge/
    author:
      - name: Jake Moxey
      - name: Brendan Ryan
      - name: Tom Meagher
    date: 2026

informative:
  MOBILECOIN:
    title: "MobileCoin"
    target: https://github.com/mobilecoinfoundation/mobilecoin
    author:
      - org: MobileCoin Foundation
---

--- abstract

This document defines the "charge" intent for the "eusd" payment
method within the Payment HTTP Authentication Scheme
{{I-D.httpauth-payment}}. It specifies how a client pays a server in
eUSD on the MobileCoin network, and how the server confirms that
payment with its own view key. The amount, payer, or payee are
encrypted and this information is viewable only by each party.

--- middle

# Introduction

MobileCoin {{MOBILECOIN}} is a payments network whose ledger encrypts
the amount, sender, and recipient of every payment. Each payment
creates outputs: one-time public keys that only the holder of the
recipient's view key can recognize, carrying an amount hidden in a
commitment that only that same key can open. eUSD is a
dollar-to-dollar stablecoin issued on MobileCoin as token id "1",
with six decimal places.

This method of payment lets a server charge for a resource in eUSD
while keeping MobileCoin's privacy: the server learns that it was paid
and how much, and learns nothing about who paid. The client builds and
submits an ordinary MobileCoin payment to an address the server made
for that challenge alone, then presents the payment's output public
key as its credential. The server finds that output on the ledger and
opens it with its own view key. No third party verifies or settles
anything, and no party other than the client and the server takes
part.

The flow proceeds as follows:

~~~
   Client                      Server               MobileCoin network
      |                           |                          |
      |  (1) GET /resource        |                          |
      |-------------------------> |                          |
      |                           |                          |
      |  (2) 402 Payment Required |                          |
      |      method="eusd",       |                          |
      |      intent="charge"      |                          |
      |<------------------------- |                          |
      |                           |                          |
      |  (3) Build, sign, and submit the payment             |
      |----------------------------------------------------> |
      |  (4) The payment lands in a block                    |
      |<---------------------------------------------------- |
      |                           |                          |
      |  (5) GET /resource        |                          |
      |      credential: output   |                          |
      |-------------------------> |                          |
      |                           |  (6) Find the output,    |
      |                           |      open it with the    |
      |                           |      view key            |
      |                           |------------------------> |
      |                           |<------------------------ |
      |                           |                          |
      |  (7) 200 OK, Receipt      |                          |
      |<------------------------- |                          |
~~~

## Relationship to the Charge Intent

This document inherits the shared request semantics of the "charge"
intent from {{I-D.payment-intent-charge}}. It defines only the
eUSD-specific `methodDetails`, `payload`, verification, and settlement
procedures for the "eusd" payment method.

# Requirements Language

{::boilerplate bcp14-tagged}

# Terminology

eUSD
: A dollar stablecoin on the MobileCoin network, token id 1. One eUSD
  is 1,000,000 base units.

Public Address
: A MobileCoin recipient address: a view public key, a spend public
  key, and optionally a Fog report location, encoded in base58 as
  MobileCoin wallets print it.

Challenge Address
: A public address the server makes for one challenge alone,
  typically a subaddress of the server's own account. Paying it is
  what binds a payment to a challenge.

Output
: A MobileCoin transaction output (`TxOut`). It carries a one-time
  `target_key`, a per-output `public_key`, a masked amount, and a
  Pedersen commitment to that amount.

Output Public Key
: The 32-byte `public_key` of the output that pays the server, encoded
  as 64 lowercase hex characters. It is public on the ledger and
  identifies the output without revealing anything about it.

View Key
: The private key that lets an account recognize the outputs that pay
  it and open their amounts. It cannot spend.

Landed
: Included in a block that the MobileCoin consensus network has
  externalized. A landed output is final: MobileCoin's consensus does
  not reorganize blocks.

# Intent Identifier

The intent identifier for this specification is "charge". It MUST be
lowercase.
{: #req-eusd-charge-001}

# Intent: "charge"

The "charge" intent represents one payment of a fixed amount of eUSD,
made to an address the server created for one challenge, submitted to
the network by the client, and confirmed by the server from the
ledger.

# Encoding Conventions {#encoding}

All JSON {{RFC8259}} objects carried in auth-params or HTTP headers in
this specification MUST be serialized using the JSON Canonicalization
Scheme (JCS) {{RFC8785}} and then encoded using base64url {{RFC4648}}
without padding, as {{I-D.httpauth-payment}} requires.
{: #req-eusd-charge-002}

# Request Schema {#request-schema}

## Shared Fields

The `request` auth-param of the `WWW-Authenticate: Payment` header
contains a JSON object with these fields (see {{encoding}}):

| Field | Type | Required | Description |
|-------|------|----------|-------------|
| `amount` | string | REQUIRED | The price in eUSD base units (millionths of a dollar), a decimal string. `"50000"` is $0.05. |
| `currency` | string | REQUIRED | The string `"eusd"`. |
| `recipient` | string | REQUIRED | The challenge address, as a base58 MobileCoin public address. |
| `description` | string | OPTIONAL | What the payment buys, in words. |
| `externalId` | string | OPTIONAL | The server's own reference. |
| `methodDetails` | object | OPTIONAL | See {{method-details}}. |

The `amount` MUST be a positive integer. The `currency` MUST be the
lowercase string "eusd". The `recipient` MUST be a challenge address
that the server has not given out for any other challenge.
{: #req-eusd-charge-003}

An address that names a Fog report carries its location, so its
base58 form runs long: the first live shop's is 244 characters.
Clients and servers MUST accept a `recipient` of at least 512
characters.
{: #req-eusd-charge-025}

The `description` is for the payer's record, such as one call, a
hundred calls, or an hour of access. Clients MUST NOT change their
behavior based on its content.
{: #req-eusd-charge-004}

The challenge's expiry is the `expires` auth-param on
`WWW-Authenticate`, per {{I-D.payment-intent-charge}}. A server MUST
NOT set `expires` later than the time it stops watching the challenge
address.
{: #req-eusd-charge-005}

The amount is what the server receives. The client pays the MobileCoin
network fee (2,560 base units, $0.00256, at the time of writing) on
top of it.

## Method Details {#method-details}

| Field | Type | Required | Description |
|-------|------|----------|-------------|
| `network` | string | OPTIONAL | `"mainnet"` or `"testnet"`. Defaults to `"mainnet"`. |
| `tokenId` | string | OPTIONAL | The string `"1"`, for clients that read token ids rather than currency names. |

When `tokenId` is present, it MUST be "1". A client MUST refuse a
challenge whose `network` is not the network it is configured for.
{: #req-eusd-charge-006}

**Example:**

~~~ json
{
  "amount": "50000",
  "currency": "eusd",
  "description": "One weather report for 94107",
  "methodDetails": {
    "network": "mainnet",
    "tokenId": "1"
  },
  "recipient": "2vRWx8Pp1dHWk4uDdjTcZaN3SKHmPYaVpg8Fu3bDvBVnWhrmbrEhv4PPpMH8jyuK3X3pbuS5o9tkQ3gnwmYM4sVmDqwjnrYc4oV3WCBe"
}
~~~

The address in this example is illustrative.

# Paying {#paying}

Before paying, the client MUST check that the challenge has not
expired, that `currency` is "eusd", that `network` is its own, and
that `amount` is within any limit its owner has set.
{: #req-eusd-charge-007}

The client then builds one MobileCoin transaction, in eUSD, that
creates an output paying at least `amount` to `recipient`, signs it,
and submits it to the network. When the recipient address names a Fog
report, the client fetches and verifies that report to build the
output, as any MobileCoin payment to a Fog address requires.

The output that pays the server SHOULD carry a blank memo. A sender
memo names a hash of the payer's address, which would let the server
link every payment from one payer (see {{payer-privacy}}).
{: #req-eusd-charge-008}

The client waits until the payment has landed, then retries the
original request with the credential in {{credential-schema}}.

A client MUST NOT pay a challenge address it has already paid. A
challenge address belongs to one challenge, so a second payment to it
is never a second purchase. A client that already paid it, and lost
the server's answer or asks again for the same challenge, presents the
output of that payment as its credential (see {{presented-again}}).
{: #req-eusd-charge-026}

# Credential Schema {#credential-schema}

The `Authorization` header carries a single base64url-encoded JSON
token (see {{encoding}}) with these fields:

| Field | Type | Required | Description |
|-------|------|----------|-------------|
| `challenge` | object | REQUIRED | An exact echo of the challenge's auth-params. |
| `payload` | object | REQUIRED | The eUSD payload below. |
| `source` | string | OPTIONAL | A payer identifier, per {{I-D.httpauth-payment}}. |

A client SHOULD omit `source`. Any stable payer identifier would undo
the privacy this method exists to give (see {{payer-privacy}}).
Servers MUST NOT require it.
{: #req-eusd-charge-009}

The `payload` object:

| Field | Type | Required | Description |
|-------|------|----------|-------------|
| `type` | string | REQUIRED | The string `"output"`. |
| `output` | string | REQUIRED | The output public key of the output that pays `recipient`. |
| `block` | string | OPTIONAL | The block index, as a decimal string, at or after which the client saw the payment land. |

The `type` MUST be "output". The `output` MUST be 64 lowercase hex
characters.
{: #req-eusd-charge-010}

The `block` is a hint for where to look. The server MUST NOT treat it
as proof of anything.
{: #req-eusd-charge-011}

Example (decoded):

~~~ json
{
  "challenge": {
    "expires": "2026-12-14T18:05:00Z",
    "id": "Qm7tVx2KpL9sNwRe4HyBcA",
    "intent": "charge",
    "method": "eusd",
    "realm": "api.example.com",
    "request": "eyJhbW91bnQiOiI1MDAwMCIs..."
  },
  "payload": {
    "block": "2214687",
    "output": "8e5b1f0c3a7d29e46b0f8c21d5a3e97f4c62b8d10e7a5f39c2b6d84e1f07a9c3",
    "type": "output"
  }
}
~~~

# Verification Procedure {#verification}

On a request carrying a credential, the server MUST perform these
steps in order:
{: #req-eusd-charge-012}

1. Decode the base64url credential and parse the JSON. Refuse it as
   `malformed-credential` if `challenge` or `payload` is missing, if
   `payload.type` is not "output", or if `payload.output` is not 64
   lowercase hex characters.
2. Find the challenge it issued under `credential.challenge.id`, and
   check that every echoed auth-param (`id`, `realm`, `method`,
   `intent`, `request`, and `expires`) matches it exactly. Refuse it
   as `unknown-challenge` otherwise.
3. If this output was already honored for this same challenge, answer
   as {{presented-again}} says and go no further. Refuse it as
   `already-used` if it was honored for any other challenge.
4. Look for an output with that public key among the blocks landed
   since the challenge was issued, in its own view of the ledger: its
   own node, a full-service node, or a Fog ledger server. If none is
   there yet, answer `not-landed` (see {{errors}}) without consuming
   the challenge.
5. Refuse the output as `wrong-output` if its commitment is all
   zeros. Some scanners skip the commitment check for such outputs,
   which would let a payer claim any amount; a real output with that
   commitment is worth nothing.
6. With its view key `a`, compute the shared secret `s = a * R` from
   the output's `public_key` `R`, and recover the spend key the output
   pays, `target_key - Hs(s) * G`. Refuse the output as `wrong-output`
   unless that is the spend key of the challenge's `recipient`.
7. Open the masked amount with `s` and check it against the
   commitment. Refuse the output as `wrong-token` unless its token id
   is 1, and as `underpaid` unless its value is at least `amount`.
8. Record the output as honored and the challenge as consumed, then
   serve the request with a `Payment-Receipt` (see {{receipt}}).

Steps 6 and 7 are what any MobileCoin wallet does to find its own
outputs, so an output that passes them is one the server's ordinary
wallet can see and spend.

## Expiry {#expiry}

Unlike a method whose credential is a signature waiting to be
submitted, an output that passes steps 4 to 7 is money the server
already holds. A server that still has the challenge MUST honor such
an output even if the credential arrives after `expires`, and MUST NOT
ask for a second payment. The `expires` auth-param bounds when the
client may start paying (see {{paying}}), not when the server may
confirm the payment.
{: #req-eusd-charge-013}

## Presenting a Credential Again {#presented-again}

A client presents the same credential again when it lost the server's
answer, or when a client that restarted asks again for a challenge it
already paid. It is the same purchase. The server MUST answer it as it
answered the first time: the same resource or order, and the same
`Payment-Receipt`, byte for byte. It MUST NOT serve a second purchase
and MUST NOT ask for a second payment.
{: #req-eusd-charge-027}

# Settlement Procedure

Settlement is immediate. The client submits the payment before it
presents the credential, and the server serves only once the output
has landed. Measured on mainnet in November 2026, building and signing
took 0.15 to 0.33 seconds, and a submitted payment landed 2.6 to 10.5
seconds later.

A landed output is final. MobileCoin's consensus protocol externalizes
each block once and does not reorganize the ledger, so a payment the
server has found in a block cannot be undone.

A payment that never lands is absent: the server never finds the
output, serves nothing, and loses nothing. The client's coins return
to it when the transaction's tombstone block passes.

The server MUST record the output as honored and the challenge as
consumed in one atomic operation, together with the decision to serve
the request. If the server then fails to deliver the resource, it MUST
answer with an HTTP error and MUST NOT issue the same challenge again.
{: #req-eusd-charge-014}

Servers MUST include `Cache-Control: no-store` on every HTTP 402
response. A challenge names an address made for one purchase; a cached
copy could lead a client to pay an address the server no longer
watches.
{: #req-eusd-charge-015}

## Receipt Generation {#receipt}

The server MUST include a `Payment-Receipt` header on the response
that serves the request, with these fields:
{: #req-eusd-charge-016}

method
: The string "eusd".

challengeId
: The challenge's `id`.

reference
: The output public key that paid, as 64 lowercase hex characters. It
  is already public on the ledger and reveals nothing without the
  server's view key.

status
: The string "success".

timestamp
: When the server first honored the payment, in {{RFC3339}} format.
  It is recorded with the output, so the receipt for the same output
  and challenge is the same every time it is given.

Example (decoded):

~~~ json
{
  "challengeId": "Qm7tVx2KpL9sNwRe4HyBcA",
  "method": "eusd",
  "reference": "8e5b1f0c3a7d29e46b0f8c21d5a3e97f4c62b8d10e7a5f39c2b6d84e1f07a9c3",
  "status": "success",
  "timestamp": "2026-12-14T18:01:07Z"
}
~~~

# Error Responses {#errors}

When refusing a credential, the server MUST return HTTP 402 (Payment
Required). It SHOULD include a body of Problem Details {{RFC9457}}
with `Content-Type: application/problem+json`. Except for
`not-landed`, it MUST include a fresh `WWW-Authenticate: Payment`
challenge, per {{I-D.httpauth-payment}}, whenever the request can
still be sold. When it cannot, because what was asked for is gone or
the client already holds as many open challenges as the server allows,
the server refuses without a new challenge.
{: #req-eusd-charge-017}

https://paymentauth.org/problems/eusd/malformed-credential
: HTTP 402. The credential could not be decoded, or a required field
  is absent or of the wrong type.

https://paymentauth.org/problems/eusd/unknown-challenge
: HTTP 402. The challenge ID is not one this server issued, or the
  echoed challenge does not match it.

https://paymentauth.org/problems/eusd/already-used
: HTTP 402. This output has already bought a different challenge.

https://paymentauth.org/problems/eusd/wrong-output
: HTTP 402. The output does not pay the challenge's address, or its
  commitment is all zeros.

https://paymentauth.org/problems/eusd/underpaid
: HTTP 402. The output pays less than `amount`.

https://paymentauth.org/problems/eusd/wrong-token
: HTTP 402. The output is not eUSD.

https://paymentauth.org/problems/eusd/not-landed
: HTTP 402. The server has not found the output yet. The client
  retries with the same credential.

The `not-landed` answer is the only one a client retries, and the
client MUST NOT pay again on it. The server MUST answer it with the
same challenge it issued, not a fresh one, and with `Retry-After: 1`,
so a client that reads only the header cannot mistake it for a request
for a new payment. The client SHOULD present the same credential again
about once a second for up to 30 seconds.
{: #req-eusd-charge-018}

Example error response body:

~~~ json
{
  "detail": "The output has not appeared in a block this server has seen.",
  "status": 402,
  "title": "Payment Not Landed",
  "type": "https://paymentauth.org/problems/eusd/not-landed"
}
~~~

# Security Considerations

## Transport Security

All communication MUST use TLS 1.2 or higher. Credentials MUST only be
sent over HTTPS.
{: #req-eusd-charge-019}

## Credential Security

The credential is not a secret. The output public key is on the public
ledger, and knowing it gives nobody the ability to spend or open the
output. What makes it single-use is the server's record of honored
outputs, not its confidentiality.

## Replay Protection

A server MUST record every output it honors, with the challenge it
honored it for, and refuse it as `already-used` for any other
challenge from then on. Checking and recording MUST be atomic: two
requests presenting the same output concurrently MUST end in exactly
one purchase. Both may be answered, with the same resource and
receipt, as {{presented-again}} says.
{: #req-eusd-charge-020}

Because each challenge has its own address, an output that pays one
challenge's address cannot pass step 6 of {{verification}} for any
other challenge, so one payment can never buy two challenges.

## Address Exhaustion

Every 402 answer gives out a challenge address, and a 402 answers any
unauthenticated request. A server SHOULD give the same unpaid
challenge address back to the same client until it expires, limit how
many challenges one client may hold open, and draw challenge addresses
from a pool of their own, so that a flood of requests cannot exhaust
the addresses the rest of its business uses.
{: #req-eusd-charge-021}

## Zero Commitments

A server MUST NOT accept an output whose commitment is all zeros.
{: #req-eusd-charge-022}

## Payer Privacy {#payer-privacy}

This method's purpose is that the server learns it was paid and how
much, and not who paid. Three things keep it that way: a blank memo on
the server's output, since MobileCoin's authenticated sender memo
carries a hash of the payer's address; no `source` in the credential,
since any stable identifier links payments the same way; and a fresh
challenge, with its own address, for every purchase.

A client SHOULD do all three. A server MUST NOT require any of them to
be otherwise.
{: #req-eusd-charge-023}

## View Key Custody

Verification needs the server's view key, which reveals every amount
the server receives. A server SHOULD keep it on the host that
verifies and nowhere else, and MUST NOT give it to a third party to
verify on its behalf. This method needs no facilitator.
{: #req-eusd-charge-024}

# IANA Considerations

## Payment Method Registration

This document requests registration of the following entry in the
"HTTP Payment Methods" registry established by
{{I-D.httpauth-payment}}:

| Method Identifier | Description | Reference |
|-------------------|-------------|-----------|
| `eusd` | eUSD on the MobileCoin network, confirmed by the server from the ledger with its own view key | This document |

Contact: Fire Wallet (<hello@fire.co>)

## Payment Intent Registration

This document requests registration of the following entry in the
"HTTP Payment Intents" registry established by
{{I-D.httpauth-payment}}:

| Intent | Applicable Methods | Description | Reference |
|--------|-------------------|-------------|-----------|
| `charge` | `eusd` | One eUSD payment to an address made for one challenge | This document |

--- back

# Examples

## Charge Example

The client requests a resource:

~~~ http
GET /weather?zip=94107 HTTP/1.1
Host: api.example.com
~~~

The server answers with a challenge:

~~~ http
HTTP/1.1 402 Payment Required
Cache-Control: no-store
WWW-Authenticate: Payment id="Qm7tVx2KpL9sNwRe4HyBcA",
  realm="api.example.com",
  method="eusd",
  intent="charge",
  request="eyJhbW91bnQiOiI1MDAwMCIsImN1cnJlbmN5IjoiZXVzZCIsImRlc2NyaXB0aW9uIjoiT25lIHdlYXRoZXIgcmVwb3J0IGZvciA5NDEwNyIsIm1ldGhvZERldGFpbHMiOnsibmV0d29yayI6Im1haW5uZXQiLCJ0b2tlbklkIjoiMSJ9LCJyZWNpcGllbnQiOiIydlJXeDhQcDFkSFdrNHVEZGpUY1phTjNTS0htUFlhVnBnOEZ1M2JEdkJWbldocm1ickVodjRQUHBNSDhqeXVLM1gzcGJ1UzVvOXRrUTNnbndtWU00c1ZtRHF3am5yWWM0b1YzV0NCZSJ9",
  expires="2026-12-14T18:05:00Z"
~~~

Decoded `request`:

~~~ json
{
  "amount": "50000",
  "currency": "eusd",
  "description": "One weather report for 94107",
  "methodDetails": {
    "network": "mainnet",
    "tokenId": "1"
  },
  "recipient": "2vRWx8Pp1dHWk4uDdjTcZaN3SKHmPYaVpg8Fu3bDvBVnWhrmbrEhv4PPpMH8jyuK3X3pbuS5o9tkQ3gnwmYM4sVmDqwjnrYc4oV3WCBe"
}
~~~

Once the payment has landed, the client retries with the credential,
and the server serves the request with a receipt:

~~~ http
GET /weather?zip=94107 HTTP/1.1
Host: api.example.com
Authorization: Payment eyJjaGFsbGVuZ2UiOnsiZXhwaXJlcyI6IjIwMjYtMTItMTRUMTg6MDU6MDBaIiwiaWQiOiJRbTd0VngyS3BMOXNOd1JlNEh5QmNBIiwiaW50ZW50IjoiY2hhcmdlIiwibWV0aG9kIjoiZXVzZCIsInJlYWxtIjoiYXBpLmV4YW1wbGUuY29tIiwicmVxdWVzdCI6ImV5SmhiVzkxYm5RaU9pSTFNREF3TUNJc0ltTjFjbkpsYm1ONUlqb2laWFZ6WkNJc0ltUmxjMk55YVhCMGFXOXVJam9pVDI1bElIZGxZWFJvWlhJZ2NtVndiM0owSUdadmNpQTVOREV3TnlJc0ltMWxkR2h2WkVSbGRHRnBiSE1pT25zaWJtVjBkMjl5YXlJNkltMWhhVzV1WlhRaUxDSjBiMnRsYmtsa0lqb2lNU0o5TENKeVpXTnBjR2xsYm5RaU9pSXlkbEpYZURoUWNERmtTRmRyTkhWRVpHcFVZMXBoVGpOVFMwaHRVRmxoVm5Cbk9FWjFNMkpFZGtKV2JsZG9jbTFpY2tWb2RqUlFVSEJOU0RocWVYVkxNMWd6Y0dKMVV6VnZPWFJyVVRObmJuZHRXVTAwYzFadFJIRjNhbTV5V1dNMGIxWXpWME5DWlNKOSJ9LCJwYXlsb2FkIjp7ImJsb2NrIjoiMjIxNDY4NyIsIm91dHB1dCI6IjhlNWIxZjBjM2E3ZDI5ZTQ2YjBmOGMyMWQ1YTNlOTdmNGM2MmI4ZDEwZTdhNWYzOWMyYjZkODRlMWYwN2E5YzMiLCJ0eXBlIjoib3V0cHV0In19

HTTP/1.1 200 OK
Payment-Receipt: eyJjaGFsbGVuZ2VJZCI6IlFtN3RWeDJLcEw5c053UmU0SHlCY0EiLCJtZXRob2QiOiJldXNkIiwicmVmZXJlbmNlIjoiOGU1YjFmMGMzYTdkMjllNDZiMGY4YzIxZDVhM2U5N2Y0YzYyYjhkMTBlN2E1ZjM5YzJiNmQ4NGUxZjA3YTljMyIsInN0YXR1cyI6InN1Y2Nlc3MiLCJ0aW1lc3RhbXAiOiIyMDI2LTEyLTE0VDE4OjAxOjA3WiJ9
Content-Type: application/json

{"temperature": 72, "condition": "sunny"}
~~~

Decoded credential:

~~~ json
{
  "challenge": {
    "expires": "2026-12-14T18:05:00Z",
    "id": "Qm7tVx2KpL9sNwRe4HyBcA",
    "intent": "charge",
    "method": "eusd",
    "realm": "api.example.com",
    "request": "eyJhbW91bnQiOiI1MDAwMCIs..."
  },
  "payload": {
    "block": "2214687",
    "output": "8e5b1f0c3a7d29e46b0f8c21d5a3e97f4c62b8d10e7a5f39c2b6d84e1f07a9c3",
    "type": "output"
  }
}
~~~

Decoded receipt:

~~~ json
{
  "challengeId": "Qm7tVx2KpL9sNwRe4HyBcA",
  "method": "eusd",
  "reference": "8e5b1f0c3a7d29e46b0f8c21d5a3e97f4c62b8d10e7a5f39c2b6d84e1f07a9c3",
  "status": "success",
  "timestamp": "2026-12-14T18:01:07Z"
}
~~~

## Not Landed Yet

The client retried before the server's view of the ledger reached the
payment's block. The server answers with the same challenge, which the
client does not pay again:

~~~ http
HTTP/1.1 402 Payment Required
Cache-Control: no-store
Retry-After: 1
WWW-Authenticate: Payment id="Qm7tVx2KpL9sNwRe4HyBcA",
  realm="api.example.com",
  method="eusd",
  intent="charge",
  request="eyJhbW91bnQiOiI1MDAwMCIs...",
  expires="2026-12-14T18:05:00Z"
Content-Type: application/problem+json

{"type": "https://paymentauth.org/problems/eusd/not-landed",
 "title": "Payment Not Landed", "status": 402,
 "detail": "The output has not appeared in a block this server has seen."}
~~~

The client sends the same credential again a second later.
