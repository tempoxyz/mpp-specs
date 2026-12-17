---
title: Nano Charge Intent for HTTP Payment Authentication
abbrev: Nano Charge
docname: draft-nano-charge-00
version: 00
category: info
ipr: noModificationTrust200902
submissiontype: independent
consensus: false

author:
  - name: With Silex
    ins: With Silex
    email: admin@withsilex.com
    org: With Silex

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
      - name: Brendan Ryan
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
  RFC7693:
  RFC8032:
  RFC9110:
  CAIP-2:
    title: "CAIP-2: Blockchain ID Specification"
    target: https://chainagnostic.org/CAIPs/caip-2
    author:
      - org: Chain Agnostic Standards Alliance
    date: 2022
  DID-PKH:
    title: "did:pkh Method Specification"
    target: https://github.com/w3c-ccg/did-pkh
    author:
      - org: W3C CCG
  NANO-ORV:
    title: "Nano Protocol Design: Open Representative Voting"
    target: https://docs.nano.org/protocol-design/orv-consensus/
    author:
      - org: Nano Foundation
  NANO-RPC:
    title: "Nano Node RPC Protocol"
    target: https://docs.nano.org/commands/rpc-protocol/
    author:
      - org: Nano Foundation
---

--- abstract

This document defines the "charge" intent for the "nano" payment
method within the Payment HTTP Authentication Scheme. A charge settles
directly peer-to-peer as a feeless Nano (XNO) state send block
confirmed by Open Representative Voting (ORV), with deterministic
sub-second finality and zero network fees.

The client broadcasts the send block to the Nano network and presents
its 64-character uppercase hexadecimal block hash in the Payment
credential. The server verifies confirmation across an independent
multi-node archival Remote Procedure Call (RPC) quorum and enforces
atomic replay protection before delivering the requested resource and
an unpadded base64url Payment-Receipt header.

--- middle

# Introduction

The `charge` intent represents a one-time payment of a specified
amount, as defined in {{I-D.payment-intent-charge}}. This document
defines the `nano` payment method for the `charge` intent within the
Payment HTTP Authentication Scheme {{I-D.httpauth-payment}}.

Nano is a feeless, block-lattice digital currency whose consensus
mechanism, Open Representative Voting (ORV) {{NANO-ORV}}, provides
deterministic finality (typically ~350 milliseconds) with zero
reorganization window once a block is cemented. Because every send
transaction carries zero protocol fee and settles directly from payer
to recipient, servers do not sponsor gas, custody client funds, or
hold signing keys (`ZERO-KEY-GEN`).

## Payment Flow {#payment-flow}

~~~
   Client                        Server                   Nano Network
      |                             |                           |
      |  (1) GET /resource          |                           |
      |-------------------------->  |                           |
      |                             |                           |
      |  (2) 402 Payment Required   |                           |
      |      WWW-Authenticate:      |                           |
      |      Payment method="nano"  |                           |
      |<--------------------------  |                           |
      |                             |                           |
      |  (3) Build, sign & broadcast|                           |
      |      feeless state send     |                           |
      |-------------------------------------------------------->|
      |  (4) ORV cemented (~350ms)  |                           |
      |<--------------------------------------------------------|
      |                             |                           |
      |  (5) GET /resource          |                           |
      |      Authorization: Payment |                           |
      |      (with txHash)          |                           |
      |-------------------------->  |                           |
      |                             |  (6) block_info quorum    |
      |                             |      (>=2 archival nodes) |
      |                             |-------------------------->|
      |                             |  (7) Confirmed send block |
      |                             |<--------------------------|
      |                             |  (8) Atomic txHash claim  |
      |  (9) 200 OK                 |                           |
      |      Payment-Receipt: ...   |                           |
      |<--------------------------  |                           |
~~~

## Relationship to the Charge Intent

This document inherits the shared challenge, credential, and receipt
mechanics of {{I-D.httpauth-payment}} and the `charge` intent
semantics of {{I-D.payment-intent-charge}}. It defines only the
Nano-specific identifiers, `request` fields, credential `payload`,
multi-node ORV verification procedure, replay protection, and receipt
mapping.

# Requirements Language

{::boilerplate bcp14-tagged}

# Terminology

raw
: The indivisible base unit of Nano (`XNO`), where
  `1 XNO = 10^30 raw`. All wire amounts in this specification are
  decimal integer strings in `raw`.

State Send Block
: A Nano universal `state` block whose subtype is `send`, debiting
  the sender account's balance and setting `link` to the 32-byte
  Ed25519 public key of the recipient (`link_as_account`).

Open Representative Voting (ORV)
: Nano's deterministic consensus mechanism {{NANO-ORV}} in which
  principal representatives vote on blocks until election confirmation
  cements the block permanently into node ledgers.

Archival RPC Quorum
: Two or more independently operated archival Nano RPC nodes queried
  via `block_info` {{NANO-RPC}} with `"json_block": "true"` to
  confirm block subtype, recipient, amount, and cemented finality.

CAIP-2 Network Identifier
: A chain identifier following {{CAIP-2}}: `nano:mainnet` for Nano
  mainnet and `nano:beta` for the Nano beta test network.

# Method Identifier {#method-identifier}

This specification registers the lowercase ASCII payment method
identifier:

~~~
nano
~~~

The identifier is case-sensitive and MUST be lowercase `nano`.
This document defines the `charge` intent for `method="nano"`.

# Primitives and Encoding {#primitives}

## Base Units (`raw`) {#units}

Nano's base unit is `raw` (`1 XNO = 10^30 raw`). Every `amount` value
in a challenge `request` MUST be a canonical base-10 positive integer
string matching `^[1-9][0-9]*$` with no sign, decimal point,
exponent, whitespace, or leading zero.

Because Nano's maximum supply (approximately `1.33248297 * 10^38 raw`)
exceeds IEEE-754 double-precision integer range (`2^53 - 1`),
implementations MUST parse and compare all `raw` amounts using
arbitrary-precision or 128-bit unsigned integer arithmetic and MUST
NOT convert `raw` values through IEEE-754 floating-point numbers.

## Nano Account Addresses {#addresses}

Every Nano address (`recipient` and any payer address in `source`)
MUST be a 65-character lowercase ASCII string matching:

~~~
^nano_[13][13456789abcdefghijkmnopqrstuwxyz]{59}$
~~~

Legacy `xrb_` prefixes and uppercase letters MUST be rejected.

In addition to syntactic validation, clients and servers MUST verify
the mandatory 5-byte Blake2b-40 checksum {{RFC7693}}:

1. Decode the 52 characters immediately following `nano_` using the
   Nano base-32 alphabet (`13456789abcdefghijkmnopqrstuwxyz`, 260 bits
   with 4 leading zero padding bits) to recover the 32-byte Ed25519
   {{RFC8032}} public key.
2. Compute the 5-byte `BLAKE2b-40` digest over the 32-byte public key
   and reverse its byte order.
3. Encode the reversed 5 bytes into 8 Nano base-32 characters and
   verify exact equality with the final 8 characters of the address.

Any address failing syntax or Blake2b-40 verification MUST be
rejected.

## Transaction Hash (`txHash`) {#tx-hash}

A Nano send block hash (`txHash`) MUST be a 64-character uppercase
hexadecimal string matching `^[0-9A-F]{64}$`. The all-zeros hash
(`0000000000000000000000000000000000000000000000000000000000000000`)
MUST be rejected.

# Request Schema {#request-schema}

For `method="nano"` and `intent="charge"`, the `request` parameter of
the `WWW-Authenticate: Payment` challenge contains a JSON object
{{RFC8259}} serialized with JSON Canonicalization Scheme (JCS)
{{RFC8785}} and encoded with unpadded RFC 4648 base64url {{RFC4648}}
per {{I-D.httpauth-payment}}.

## Shared Fields

| Field | Type | Presence | Description |
|-------|------|----------|-------------|
| `amount` | string | REQUIRED | Positive base-10 integer string in `raw` (`1 XNO = 10^30 raw`) |
| `currency` | string | REQUIRED | Literal string `"XNO"` |
| `recipient` | string | REQUIRED | 65-character lowercase `nano_` recipient address |
| `description` | string | OPTIONAL | Human-readable payment description |
| `externalId` | string | OPTIONAL | Merchant reference identifier |

Challenge expiry is conveyed via the `expires` auth-param in the
`WWW-Authenticate` header per {{I-D.httpauth-payment}}.

The `currency` field MUST equal `"XNO"`. The `recipient` field MUST
pass the syntactic and Blake2b-40 checksum rules in {{addresses}}.

## Method Details

| Field | Type | Presence | Description |
|-------|------|----------|-------------|
| `methodDetails.network` | string | REQUIRED | CAIP-2 Nano network (`"nano:mainnet"` or `"nano:beta"`) |

Servers MUST set `methodDetails.network` to `"nano:mainnet"` for
production charges and MAY use `"nano:beta"` for testing. Clients
MUST reject unknown network identifiers and MUST NOT broadcast a
mainnet send block for a beta challenge or vice versa.

**Example:**

~~~json
{
  "amount": "1000000000000000000000000000",
  "currency": "XNO",
  "description": "API access",
  "methodDetails": {
    "network": "nano:mainnet"
  },
  "recipient": "nano_16aj46aj46aj46aj46aj46aj46aj46aj46aj46aj46aj46aj46ajbtsyew7c"
}
~~~

# Credential Schema {#credential-schema}

After broadcasting the feeless `state` send block to the Nano network
and observing confirmation, the client retries the request with an
`Authorization: Payment <token>` header carrying an unpadded
base64url-encoded {{RFC4648}} JSON credential per
{{I-D.httpauth-payment}}.

## Credential Structure

| Field | Type | Presence | Description |
|-------|------|----------|-------------|
| `challenge` | object | REQUIRED | Echo of challenge auth-params from `WWW-Authenticate` |
| `payload` | object | REQUIRED | Nano-specific payment proof object |
| `source` | string | OPTIONAL | Payer identifier (`did:pkh`) |

If `source` is present, it SHOULD use `did:pkh` {{DID-PKH}} formatted
as `did:pkh:<network>:<nano_address>` (for example,
`did:pkh:nano:mainnet:nano_1aj46...`).

## Payload Structure {#payload-schema}

| Field | Type | Presence | Description |
|-------|------|----------|-------------|
| `txHash` | string | REQUIRED | 64-character uppercase hex Nano send block hash |

`payload.txHash` MUST satisfy the syntax and non-zero rules in
{{tx-hash}}.

**Example:**

~~~json
{
  "challenge": {
    "expires": "2026-12-16T19:20:00Z",
    "id": "kM9xPqWvT2nJrHsY4aDfEb",
    "intent": "charge",
    "method": "nano",
    "realm": "api.example.com",
    "request": "eyJhbW91bnQiOiIxMDAwMDAwMDAwMDAwMDAwMDAwMDAwMDAwMDAwIiwiY3VycmVuY3kiOiJYTk8iLCJkZXNjcmlwdGlvbiI6IkFQSSBhY2Nlc3MiLCJtZXRob2REZXRhaWxzIjp7Im5ldHdvcmsiOiJuYW5vOm1haW5uZXQifSwicmVjaXBpZW50IjoibmFub18xNmFqNDZhajQ2YWo0NmFqNDZhajQ2YWo0NmFqNDZhajQ2YWo0NmFqNDZhajQ2YWo0NmFqYnRzeWV3N2MifQ"
  },
  "payload": {
    "txHash": "A1B2C3D4E5F67890A1B2C3D4E5F67890A1B2C3D4E5F67890A1B2C3D4E5F67890"
  },
  "source": "did:pkh:nano:mainnet:nano_1aj46aj46aj46aj46aj46aj46aj46aj46aj46aj46aj46aj46aj4ykus34mi"
}
~~~

# Verification Procedure {#verification}

Servers MUST validate every credential against their own authoritative
challenge parameters (never trusting echoed `challenge.request` values
without verifying challenge integrity) before fulfilling the request.

Every credential validation failure MUST fail closed with HTTP status
`402 Payment Required` and an RFC 9457 Problem Details body {{RFC9457}}
as defined in {{I-D.httpauth-payment}}. Servers MUST NOT return HTTP
`401 Unauthorized` for payment credential verification failures.

Servers MUST execute the following checks in order:

1. **Challenge and structure validation:** Verify that the credential
   decodes as valid unpadded base64url JSON, `challenge.method` equals
   `"nano"`, `challenge.intent` equals `"charge"`, `challenge.id`
   matches a valid challenge issued by this server, and the current
   time does not exceed `challenge.expires` (plus any configured clock
   skew allowance). Return `malformed-credential`, `invalid-challenge`,
   or `payment-expired` (HTTP `402`) on failure.

2. **Payload validation:** Verify that `payload.txHash` is present,
   matches `^[0-9A-F]{64}$`, and is not the all-zeros hash. Return
   `invalid-payload` (HTTP `402`) on failure.

3. **Recipient validation:** Verify that the challenge `recipient`
   matches the 65-character `nano_` format and passes Blake2b-40
   checksum verification ({{addresses}}).

4. **Multi-node archival ORV quorum check:** Query at least two (`>= 2`)
   independently operated archival Nano RPC nodes for `payload.txHash`
   using `block_info` {{NANO-RPC}} with `"json_block": "true"`:
   - If fewer than two independent nodes respond or the nodes disagree
     on `subtype`, `confirmed`, `contents.link_as_account`, `amount`,
     or `block_account`, the server MUST fail closed with HTTP `500`
     (`internal-payment-error`) or HTTP `503` without marking `txHash`
     as consumed.
   - Verify `subtype` equals `"send"`. If not, return
     `verification-failed` (HTTP `402`).
   - Verify `confirmed` equals `"true"` (cemented by ORV quorum, zero
     reorg window). If the block exists but is not yet confirmed, the
     server MUST NOT consume `txHash` and MUST return
     `verification-failed` (HTTP `402`) with a `Retry-After` header
     {{RFC9110}} so the client may retry after confirmation.
   - Verify `contents.link_as_account` equals `recipient` exactly. If
     not, return `verification-failed` (HTTP `402`).
   - Parse `block.amount` and `request.amount` using arbitrary-precision
     integer arithmetic and verify `amount >= request.amount`. If
     strictly less, return `payment-insufficient` (HTTP `402`) without
     consuming `txHash`.
   - Verify the block's `local_timestamp` (when non-zero) falls within
     the server's accepted proof age window for the challenge.

5. **Atomic replay verification:** Claim the canonical replay key
   atomically across all server instances per {{replay-protection}}
   before executing the protected resource handler.

# Settlement and Receipt {#settlement}

## Settlement Semantics {#settlement-semantics}

Settlement on Nano completes peer-to-peer on-chain before the client
presents `payload.txHash`. Once `confirmed` equals `"true"` across the
archival RPC quorum, finality is deterministic with zero
reorganization risk; the recipient account MAY be unopened at
settlement time and MAY publish its corresponding `receive` block at
any later time without affecting finality.

Overpayments (`block.amount > request.amount`) MUST be accepted as
satisfying the charge and grant no additional credit or entitlement.
Because cemented Nano send blocks are irreversible, this specification
defines no on-chain refund path.

## Payment-Receipt Header {#receipt}

Upon successful verification and atomic replay claim, the server MUST
return a `Payment-Receipt` header per {{I-D.httpauth-payment}}
containing an unpadded RFC 4648 base64url-encoded {{RFC4648}} JSON
object with the following fields:

| Field | Type | Presence | Description |
|-------|------|----------|-------------|
| `status` | string | REQUIRED | Literal string `"success"` |
| `method` | string | REQUIRED | Literal string `"nano"` |
| `reference` | string | REQUIRED | 64-character uppercase hex `txHash` |
| `timestamp` | string | REQUIRED | {{RFC3339}} UTC settlement timestamp |
| `externalId` | string | OPTIONAL | Echoed from challenge `request` |

**Example:**

~~~json
{
  "method": "nano",
  "reference": "A1B2C3D4E5F67890A1B2C3D4E5F67890A1B2C3D4E5F67890A1B2C3D4E5F67890",
  "status": "success",
  "timestamp": "2026-12-16T19:05:17Z"
}
~~~

# Error Handling {#error-codes}

All payment validation and settlement errors MUST return HTTP status
`402 Payment Required` (never HTTP `401 Unauthorized`) using the
problem types defined in {{I-D.httpauth-payment}} and
`settlement-failed`:

| Code | HTTP | Description |
|------|------|-------------|
| `malformed-credential` | 402 | Credential is not valid unpadded base64url JSON |
| `invalid-challenge` | 402 | Challenge ID is unknown, tampered, or mismatched |
| `payment-expired` | 402 | Challenge `expires` timestamp has passed |
| `invalid-payload` | 402 | `txHash` missing, malformed, or all-zeros |
| `payment-insufficient` | 402 | Confirmed `raw` send amount is below required `amount` |
| `verification-failed` | 402 | Block not confirmed, wrong subtype/recipient, or replayed `txHash` |
| `settlement-failed` | 402 | Atomic replay claim or settlement finalization failed |
| `internal-payment-error` | 500 | Archival RPC quorum unavailable or disagreeing |

# Security Considerations {#security}

## Transport Security

All challenges, credentials, and receipts MUST be transmitted over
HTTPS using TLS 1.2 or higher. Because `payload.txHash` becomes
public on the Nano ledger once broadcast, unencrypted transport
exposes credentials to interception and front-running prior to server
settlement.

## Atomic Cross-Worker Replay Protection {#replay-protection}

Nano's ledger records that a send block transferred value to
`recipient`, not whether an HTTP server has already delivered a
resource for that block. Servers MUST therefore enforce atomic,
cross-worker replay protection keyed by the canonical ASCII string:

~~~
<network>:<TX_HASH>
~~~

For example:

~~~
nano:mainnet:A1B2C3D4E5F67890A1B2C3D4E5F67890A1B2C3D4E5F67890A1B2C3D4E5F67890
~~~

The existence check and insertion MUST execute as a single atomic
operation in a restart-durable store shared across every worker or
process serving `recipient` (for example, a transactional unique
constraint or single-writer durable lock). Of two concurrent HTTP
requests presenting the same `txHash`, strictly one MUST succeed and
the other MUST fail with HTTP `402` (`verification-failed`).

In-memory per-process caches are NOT compliant across horizontally
scaled or stateless edge workers. Consumed keys MUST be retained for
at least the maximum accepted proof age window and SHOULD be retained
indefinitely.

## Non-Custodial Facilitator Safety (`ZERO-KEY-GEN`)

Because Nano transfers carry `$0.00` protocol fees and are signed and
broadcast directly by the client, servers verifying `method="nano"`
charges do not need to sponsor network fees, custody user balances, or
generate or hold wallet private keys. Compromising a resource server
cannot drain client accounts or incur server gas exhaustion.

## Archival RPC Quorum Independence

Relying on a single Nano RPC node introduces equivocation, pruning,
and availability risks. Requiring agreement across at least two
independently operated archival nodes prevents a compromised or
out-of-sync node from forging `confirmed: "true"` responses. Servers
SHOULD rate-limit unverified `txHash` lookups to prevent RPC
exhaustion denial-of-service attacks.

## Client Verification Before Broadcast

Because cemented Nano send blocks are irreversible, clients MUST
decode and validate `request.amount`, `request.currency`,
`request.recipient` (including its Blake2b-40 checksum), and
`methodDetails.network` against local spend policies before signing
and broadcasting any block.

## Privacy Considerations

Nano addresses and block hashes are recorded on a public ledger.
Reusing a single `recipient` or payer address across requests allows
third parties to correlate payment volumes on-chain. Servers and
clients requiring stronger unlinkability MAY rotate addresses per
session or per request.

# IANA Considerations {#iana}

## Payment Method Registration

This document registers the following payment method in the "HTTP
Payment Methods" registry established by {{I-D.httpauth-payment}}:

| Method Identifier | Description | Reference |
|-------------------|-------------|-----------|
| `nano` | Feeless Nano (XNO) state send block transfer | This document |

Contact: With Silex (<admin@withsilex.com>)

## Payment Intent Registration

This document registers the following payment intent binding in the
"HTTP Payment Intents" registry established by
{{I-D.httpauth-payment}}:

| Intent | Applicable Methods | Description | Reference |
|--------|-------------------|-------------|-----------|
| `charge` | `nano` | One-time feeless Nano (XNO) transfer | This document |

--- back

# ABNF Collected

~~~ abnf
nano-charge-challenge = "Payment" 1*SP
  "id=" quoted-string ","
  "realm=" quoted-string ","
  "method=" DQUOTE "nano" DQUOTE ","
  "intent=" DQUOTE "charge" DQUOTE ","
  "request=" quoted-string

nano-charge-credential = "Payment" 1*SP base64url-nopad

nano-charge-receipt = base64url-nopad

; Base64url encoding without padding per RFC 4648 Section 5
base64url-nopad = 1*( ALPHA / DIGIT / "-" / "_" )
~~~

# Examples

## End-to-End Nano Charge Example

**Challenge:**

~~~http
HTTP/1.1 402 Payment Required
WWW-Authenticate: Payment id="kM9xPqWvT2nJrHsY4aDfEb",
  realm="api.example.com",
  method="nano",
  intent="charge",
  request="eyJhbW91bnQiOiIxMDAwMDAwMDAwMDAwMDAwMDAwMDAwMDAwMDAwIiwiY3V
    ycmVuY3kiOiJYTk8iLCJkZXNjcmlwdGlvbiI6IkFQSSBhY2Nlc3MiLCJtZXRob2RE
    ZXRhaWxzIjp7Im5ldHdvcmsiOiJuYW5vOm1haW5uZXQifSwicmVjaXBpZW50Ijoib
    mFub18xNmFqNDZhajQ2YWo0NmFqNDZhajQ2YWo0NmFqNDZhajQ2YWo0NmFqNDZhaj
    Q2YWo0NmFqYnRzeWV3N2MifQ",
  expires="2026-12-16T19:20:00Z"
Cache-Control: no-store
~~~

Decoded request:

~~~json
{
  "amount": "1000000000000000000000000000",
  "currency": "XNO",
  "description": "API access",
  "methodDetails": {
    "network": "nano:mainnet"
  },
  "recipient": "nano_16aj46aj46aj46aj46aj46aj46aj46aj46aj46aj46aj46aj46ajbtsyew7c"
}
~~~

This requests a feeless transfer of `0.001 XNO`
(`1000000000000000000000000000` raw) on `nano:mainnet`.

**Credential:**

~~~http
GET /api/resource HTTP/1.1
Host: api.example.com
Authorization: Payment
  eyJjaGFsbGVuZ2UiOnsiZXhwaXJlcyI6IjIwMjYtMTItMTZUMTk6MjA6MDBaIiwiaWQi
  OiJrTTl4UHFXdlQybkpySHNZNGFEZkViIiwiaW50ZW50IjoiY2hhcmdlIiwibWV0aG9k
  IjoibmFubyIsInJlYWxtIjoiYXBpLmV4YW1wbGUuY29tIiwicmVxdWVzdCI6ImV5Smhi
  VzkxYm5RaU9pSXhNREF3TURBd01EQXdNREF3TURBd01EQXdNREF3TURBd01EQXdJaXdp
  WTNWeWNtVnVZM2tpT2lKWVRrOGlMQ0prWlhOamNtbHdkR2x2YmlJNklrRlFTU0JoWTJO
  bGMzTWlMQ0p0WlhSb2IyUkVaWFJoYVd4eklqcDdJbTVsZEhkdmNtc2lPaUp1WVc1dk9t
  MWhhVzV1WlhRaWZTd2ljbVZqYVhCcFpXNTBJam9pYm1GdWIxOHhObUZxTkRaaGFqUTJZ
  V28wTm1GcU5EWmhhalEyWVdvME5tRnFORFpoYWpRMllXbzBObUZxTkRaaGFqUTJZV28w
  Tm1GcVluUnplV1YzTjJNaWZRIn0sInBheWxvYWQiOnsidHhIYXNoIjoiQTFCMkMzRDRF
  NUY2Nzg5MEExQjJDM0Q0RTVGNjc4OTBBMUIyQzNENEU1RjY3ODkwQTFCMkMzRDRFNUY2
  Nzg5MCJ9LCJzb3VyY2UiOiJkaWQ6cGtoOm5hbm86bWFpbm5ldDpuYW5vXzFhajQ2YWo0
  NmFqNDZhajQ2YWo0NmFqNDZhajQ2YWo0NmFqNDZhajQ2YWo0NmFqNDZhajR5a3VzMzRt
  aSJ9
~~~

Decoded credential:

~~~json
{
  "challenge": {
    "expires": "2026-12-16T19:20:00Z",
    "id": "kM9xPqWvT2nJrHsY4aDfEb",
    "intent": "charge",
    "method": "nano",
    "realm": "api.example.com",
    "request": "eyJhbW91bnQiOiIxMDAwMDAwMDAwMDAwMDAwMDAwMDAwMDAwMDAwIiwiY3VycmVuY3kiOiJYTk8iLCJkZXNjcmlwdGlvbiI6IkFQSSBhY2Nlc3MiLCJtZXRob2REZXRhaWxzIjp7Im5ldHdvcmsiOiJuYW5vOm1haW5uZXQifSwicmVjaXBpZW50IjoibmFub18xNmFqNDZhajQ2YWo0NmFqNDZhajQ2YWo0NmFqNDZhajQ2YWo0NmFqNDZhajQ2YWo0NmFqYnRzeWV3N2MifQ"
  },
  "payload": {
    "txHash": "A1B2C3D4E5F67890A1B2C3D4E5F67890A1B2C3D4E5F67890A1B2C3D4E5F67890"
  },
  "source": "did:pkh:nano:mainnet:nano_1aj46aj46aj46aj46aj46aj46aj46aj46aj46aj46aj46aj46aj4ykus34mi"
}
~~~

**Response:**

~~~http
HTTP/1.1 200 OK
Content-Type: application/json
Payment-Receipt: eyJtZXRob2QiOiJuYW5vIiwicmVmZXJlbmNlIjoiQTFCMkMzRDRF
  NUY2Nzg5MEExQjJDM0Q0RTVGNjc4OTBBMUIyQzNENEU1RjY3ODkwQTFCMkMzRDRFNUY2
  Nzg5MCIsInN0YXR1cyI6InN1Y2Nlc3MiLCJ0aW1lc3RhbXAiOiIyMDI2LTEyLTE2VDE5
  OjA1OjE3WiJ9

{"status":"ok"}
~~~

Decoded receipt:

~~~json
{
  "method": "nano",
  "reference": "A1B2C3D4E5F67890A1B2C3D4E5F67890A1B2C3D4E5F67890A1B2C3D4E5F67890",
  "status": "success",
  "timestamp": "2026-12-16T19:05:17Z"
}
~~~
