---
title: The "Payment" HTTP Authentication Scheme
abbrev: Payment Auth Scheme
docname: draft-httpauth-payment-01
version: "01"
category: std
ipr: noModificationTrust200902
submissiontype: IETF
consensus: true

author:
  - name: Brendan Ryan
    ins: B. Ryan
    email: brendan@tempo.xyz
    org: Tempo Labs
    country: US
  - name: Jake Moxey
    ins: J. Moxey
    email: jake@tempo.xyz
    org: Tempo Labs
    country: US
  - name: Tom Meagher
    ins: T. Meagher
    email: tom@tempo.xyz
    org: Tempo Labs
    country: US
  - name: Jeff Weinstein
    ins: J. Weinstein
    email: jweinstein@stripe.com
    org: Stripe
    country: US
  - name: Steve Kaliski
    ins: S. Kaliski
    email: stevekaliski@stripe.com
    org: Stripe
    country: US

normative:
  RFC2119:
  RFC3339:
  RFC3629:
  RFC4648:
  RFC5234:
  RFC5246:
  RFC8126:
  RFC8174:
  RFC8259:
  RFC8446:
  RFC8785:
  RFC9110:
  RFC9111:
  RFC9457:
  RFC9530:

informative:
  RFC9421:
  W3C-DID:
    title: "Decentralized Identifiers (DIDs) v1.0"
    target: https://www.w3.org/TR/did-core/
    author:
      - org: W3C
  W3C-PMI:
    title: "Payment Method Identifiers"
    target: https://www.w3.org/TR/payment-method-id/
    author:
      - org: W3C
---

--- abstract

This document defines the "Payment" HTTP authentication scheme, enabling
HTTP resources to require a payment challenge to be fulfilled before access.
The scheme extends HTTP Authentication, using the HTTP 402 "Payment Required"
status code.

The protocol is payment-method agnostic, supporting any payment network
or currency through registered payment method identifiers. Specific
payment methods are defined in separate payment method specifications.

--- middle

# Introduction

HTTP 402 "Payment Required" was reserved in HTTP/one-point-one {{RFC9110}} but never
standardized for common use. This specification defines the "Payment"
authentication scheme that gives 402 its semantics, enabling resources to
require a payment challenge to be fulfilled before access.

## Relationship to Payment Method Specifications

This specification defines the abstract protocol framework. Concrete
payment methods are defined in payment method specifications that:

- Register a payment method identifier
- Define the `request` schema for that method
- Define the `payload` schema for that method
- Specify verification and settlement procedures

# Requirements Language

{::boilerplate bcp14-tagged}

# Terminology

Payment Challenge
: A `WWW-Authenticate` header with scheme "Payment" indicating the
  payment requirements for accessing a resource.

Payment Credential
: An HTTP header field with scheme "Payment" containing payment
  authorization data. The default field name is `Authorization`. A
  Payment challenge MAY select `Payment-Authorization` with the
  `header` parameter (see {{credential-header}}).
  {: #req-core-001}

Payment Method
: A mechanism for transferring value, identified by a registered
  identifier.

Payment Intent
: The type of payment request, identified by a registered value in the
  IANA "HTTP Payment Intents" registry. Intents are defined by separate
  intent specifications.

Request
: Method-specific data in the challenge enabling payment completion.
  Encoded as base64url JSON in the `request` parameter.

Payload
: Method-specific data in the credential proving payment.

# Protocol Overview

## Request Flow

~~~
   Client                                            Server
      │                                                 │
      │  (1) GET /resource                              │
      ├────────────────────────────────────────────────>│
      │                                                 │
      │  (2) 402 Payment Required                       │
      │      WWW-Authenticate: Payment id="..",         │
      │        method="..", intent="..", request=".."   │
      │<────────────────────────────────────────────────┤
      │                                                 │
      │  (3) Client fulfills payment challenge          │
      │      (signs transaction, pays invoice, etc.)    │
      │                                                 │
      │  (4) GET /resource                              │
      │      Authorization: Payment <credential>        │
      ├────────────────────────────────────────────────>│
      │                                                 │
      │  (5) Server verifies and settles                │
      │                                                 │
      │  (6) 200 OK                                     │
      │      Payment-Receipt: <receipt>                 │
      │<────────────────────────────────────────────────┤
      │                                                 │
~~~

Step (4) uses the default `Authorization` header because the challenge
did not include a specific header field.

## Status Codes {#response-status-codes}

The following table defines how servers MUST respond to payment-related
conditions.
{: #req-core-002}

| Condition | Status | Response |
|-----------|--------|----------|
| Resource requires payment, no credential provided | 402 | Fresh challenge in `WWW-Authenticate` |
| Malformed credential (invalid base64url, bad JSON) | 402 | Fresh challenge + `malformed-credential` problem |
| Unknown or already-used challenge `id` | 402 | Fresh challenge + `invalid-challenge` problem |
| Expired challenge `id` | 402 | Fresh challenge + `payment-expired` problem |
| Payment proof invalid or verification failed | 402 | Fresh challenge + `verification-failed` problem |
| Payment outcome not yet known | 402 | No challenge; `payment-outcome-unknown` problem |
| Payment verified, access granted | 200 | Resource + optional `Payment-Receipt` |
| Payment verified, but policy denies access | 403 | No challenge (payment was valid) |
| Valid credential, but resource no longer exists | 404 or 410 | No challenge; credential not consumed |

Servers MUST return 402 with a `WWW-Authenticate: Payment` header when
payment is required or when a payment credential fails validation
(see {{usage-of-402}} for details). The exception is an unknown
payment outcome ({{outcome-unknown}}).
{: #req-core-003}

When a Credential passes validation but the resource no longer exists,
servers MUST NOT consume the Credential or settle the payment, and
respond 404 or 410 without a Challenge. This does not apply to a retry
answered with the stored response of a request that already succeeded
(see {{idempotency-and-side-effects}}).
{: #req-core-101}

For payment methods where payment settles before the Credential is
presented (see {{relationship-to-401}}), recovery is defined by the
payment method specification.

Error details are provided in the response body using Problem Details
{{RFC9457}} rather than in the `WWW-Authenticate` header parameters.

## Relationship to 401 Unauthorized {#relationship-to-401}

This specification uses 402 (Payment Required) consistently for all
payment-related challenges, including failed credential validation.
This diverges from the traditional 401 pattern used by other HTTP
authentication schemes. The distinction is intentional:

- **402** indicates a payment barrier (initial challenge or retry needed)
- **401** is reserved for authentication failures unrelated to payment
- **403** indicates access is denied by policy. After a paid request,
  it means either that the payment succeeded but policy denies access
  ({{response-status-codes}}), or that other authentication denied
  access and no payment settled ({{other-authentication}}). Servers
  SHOULD say which in the Problem Details {{RFC9457}} body.
  {: #req-core-004}

This design ensures clients can distinguish payment requirements from
other authentication schemes that use 401.

## Usage of 402 Payment Required {#usage-of-402}

### When to Return 402

Servers SHOULD return 402 when:
{: #req-core-005}

- The resource requires payment as a precondition for access
- The server can provide a Payment challenge that the client may fulfill
- Payment is the primary barrier to access (not authentication or authorization)

Servers MAY return 402 when:
{: #req-core-006}

- Offering optional paid features or premium content
- Indicating that a previously-paid resource requires additional payment
- The payment requirement applies to a subset of request methods

### When NOT to Return 402

Servers SHOULD NOT return 402 when:
{: #req-core-007}

- The client lacks authentication credentials (use 401)
- The client is authenticated but lacks authorization (use 403)
- The resource does not exist (use 404)
- No Payment challenge can be constructed for the request, except
  as {{outcome-unknown}} requires

Except as {{outcome-unknown}} requires, servers MUST NOT return 402
without including a `WWW-Authenticate` header containing at least one
Payment challenge.
{: #req-core-008}

### Unknown Payment Outcome {#outcome-unknown}

A payment outcome is unknown when the server has submitted a payment,
or may have submitted it, and cannot yet tell whether it is final.
This is not a verification failure. Each payment method defines when
a payment is final. While the outcome is unknown, the server MUST
respond 402 with the `payment-outcome-unknown` problem type, MUST NOT
include a Payment challenge, MUST NOT serve the resource, and MUST
NOT send a `Payment-Receipt` header.
{: #req-core-102}

The response SHOULD include a `Retry-After` header {{RFC9110}}.
{: #req-core-103}

The server MUST NOT treat the Credential or its challenge as used
while the outcome is unknown. It MUST accept the same Credential
again, and doing so is not a replay. Such retries are subject to
{{concurrent-requests}}: at most one settlement and one delivery.
{: #req-core-104}

A server that first received a Credential before the challenge's
`expires` time MUST accept it again after that time while the outcome
is unknown. A server MAY stop checking the outcome after a period it
chooses. It MUST then continue to respond `payment-outcome-unknown`,
without `Retry-After`, and MUST NOT offer a new challenge for that
Credential.
{: #req-core-105}

Once the server learns the outcome, it MUST answer the Credential
accordingly: a final payment is a verified payment, and a payment
that failed is refused with a fresh challenge, as for any other
verification failure.
{: #req-core-106}

A client that receives `payment-outcome-unknown` MUST NOT authorize
another payment for that request, and MUST NOT send the request
without that Credential in order to obtain a new challenge. It MAY
send the request again with the same Credential, after the time
`Retry-After` gives.
{: #req-core-107}

A client that stops retrying SHOULD tell its caller that the payment
may still complete.
{: #req-core-108}

### Interaction with Other Authentication Schemes {#other-authentication}

The Payment scheme carries payment. Apart from the payer identifier
(`source`) and any proof a payment method defines inside `payload`,
it does not identify the client, the payer's principal, or any other
party. A resource MAY require any other HTTP authentication scheme,
or any other means of authenticating a request, alongside Payment,
such as a Bearer token, HTTP Message Signatures {{RFC9421}}, or an
attestation carried in an application-defined header field. This
specification calls these "other authentication" and does not define,
register, or constrain them. Proofs that a payment method defines
inside a Payment credential are part of the Payment scheme, not other
authentication. The rules in this section apply to every other
authentication mechanism, so that any of them composes with Payment
without changes to either.
{: #req-core-009}

#### Ordering

When a resource requires both other authentication and payment,
servers SHOULD:
{: #req-core-010}

1. First verify the other authentication
2. If it is missing or fails verification, return 401 with that
   mechanism's challenge, or, for a mechanism that defines no
   `WWW-Authenticate` challenge, the error response that mechanism
   defines; if it verifies but policy denies access, return 403
3. Return 402 with a Payment challenge only after the other
   authentication succeeds

This ordering prevents information leakage about payment requirements
to unauthenticated clients. A response sent under step 2 SHOULD NOT
include a Payment challenge.
{: #req-core-011}

When a request carries a Payment credential, servers MUST verify the
other authentication before verifying, consuming, or settling the
Payment credential. When the response denies access on the basis of
other authentication, whether with 401, 403, or a mechanism-defined
error, servers MUST NOT settle the payment, MUST NOT consume the
challenge or the Payment credential, and MUST NOT issue a
`Payment-Receipt`.
{: #req-core-012}

#### Field Selection

When the other authentication uses the `Authorization` header field,
the server SHOULD include the `header` parameter in its Payment
challenge to select `Payment-Authorization` instead of the default
`Authorization` for the Payment credential (see {{credential-header}}).
A challenge that omits `header` defaults to `Authorization`. A
challenge that includes `header="Payment-Authorization"` requires the
client to send the Payment credential in the `Payment-Authorization`
header. This allows the client to retain its other authentication
credential in `Authorization`.
{: #req-core-013}

The subsequent request can then carry both a Bearer credential and a
Payment credential:

~~~http
GET /resource HTTP/1.1
Host: api.example.com
Authorization: Bearer mF_9.B5f-4.1JqM
Payment-Authorization: Payment eyJjaGFsbGVuZ2UiOiJ...
~~~

#### Retries

When a client retries a request with a Payment credential, it MUST
send the other authentication it sent on the request that elicited
the 402, refreshed if that mechanism requires a fresh proof per
request (for example, a new signature with a new nonce).
{: #req-core-014}

A 401 never follows settlement, because servers verify other
authentication first and do not consume the Payment credential when
it fails. A client that receives a 401 in response to a request
carrying a Payment credential MAY therefore refresh its other
authentication and resend the same Payment credential while its
challenge has not expired. This lets a client recover from, for
example, an access token that expired between the 402 and the paid
retry, without paying twice when the payment method requires paying
before presenting the credential. A server MUST process such a
resent credential as if presented for the first time. Clients MUST
NOT resend a Payment credential with a different challenge.
{: #req-core-015}

A 403 does not by itself tell the client whether the payment settled
(see {{relationship-to-401}}). Clients SHOULD NOT resend a Payment
credential to recover from a 403, unless the response states, in its
Problem Details body or as the other authentication mechanism
defines, that other authentication denied access and no payment
settled. In that case the client MAY resend the same Payment
credential under the same conditions as after a 401. This section
does not restrict retries that other sections permit, such as
retries with an `Idempotency-Key`
({{idempotency-and-side-effects}}).
{: #req-core-016}

#### Binding Other Authentication to a Challenge

Other authentication MAY bind its proof to a specific Payment
challenge, so that the proof cannot be reused with a different
payment. This specification does not define such a binding. A
mechanism that defines one SHOULD cover the challenge `id`, which
servers already bind to the payment terms ({{challenge-binding}}). For
example, an HTTP Message Signature {{RFC9421}} that covers the field
carrying the Payment credential covers the echoed challenge, and
through it the challenge `id`.
{: #req-core-017}

# The Payment Authentication Scheme

## Challenge (WWW-Authenticate)

The Payment challenge is sent in the `WWW-Authenticate` header per
{{RFC9110}}. The challenge uses the auth-param syntax defined in Section 11
of {{RFC9110}}:

~~~abnf
challenge       = "Payment" [ 1*SP auth-params ]
auth-params     = auth-param *( OWS "," OWS auth-param )
auth-param      = token BWS "=" BWS ( token / quoted-string )
~~~

### Required Parameters

**`id`**: Unique challenge identifier. This parameter is REQUIRED and its
  value MUST be non-empty after `auth-param` parsing and `quoted-string`
  unescaping. Servers MUST NOT emit a Payment challenge with a missing or
  empty `id`; clients and parsers MUST reject challenges whose `id` is
  missing or empty. Servers MUST bind this value to the challenge
  parameters as described in {{challenge-binding}}. Clients MUST include
  this value unchanged in the credential.
{: #req-core-018}

**`realm`**: Protection space identifier per {{RFC9110}}. Servers MUST
  include this parameter to define the scope of the payment requirement.
{: #req-core-019}

**`method`**: Payment method identifier ({{payment-methods}}). MUST be a lowercase
  ASCII string.
{: #req-core-020}

**`intent`**: Payment intent type ({{payment-intents}}). The value MUST be a
  registered entry in the IANA "HTTP Payment Intents" registry.
{: #req-core-021}

**`request`**: Base64url-encoded {{RFC4648}} JSON {{RFC8259}} containing
  payment-method-specific data needed to complete payment. Structure is
  defined by the payment method specification. Padding characters ("=")
  MUST NOT be included. The JSON MUST be serialized using JSON
  Canonicalization Scheme (JCS) {{RFC8785}} to ensure deterministic
  encoding across implementations. This is critical for challenge binding
  ({{challenge-binding}}): since the HMAC input includes the base64url-encoded
  request as it appears on the wire, different JSON serialization orders
  would produce different HMAC values, breaking cross-implementation
  interoperability.
{: #req-core-022}

### Optional Parameters

**`digest`**: Content digest of the request body, formatted per [RFC9530].
  Servers SHOULD include this parameter when the payment challenge applies
  to a request with a body (e.g., POST, PUT, PATCH). When present, clients
  MUST submit the credential with a request body whose digest matches this
  value. See {{request-body-digest-binding}} for body binding
  requirements.
{: #req-core-023}

**`expires`**: Timestamp indicating when this challenge expires, formatted
  as an {{RFC3339}} date-time string (e.g., `"2025-01-15T12:00:00Z"`).
  Servers SHOULD include this parameter. Clients MUST NOT submit
  credentials for expired challenges.
{: #req-core-024}

**`description`**: Human-readable description of the resource or payment
  purpose. This parameter is for display purposes only and MUST NOT be
  relied upon for payment verification (see {{amount-verification}}).
{: #req-core-025}

**`header`**: Selects the HTTP field for the Payment credential, as
  specified in {{credential-header}}. When present, the value MUST be
  `Payment-Authorization` to avoid collision with other HTTP fields.
  The default field is
  `Authorization`. A challenge that omits this parameter selects that
  default: the client MUST send the credential in the `Authorization`
  header. A challenge that includes this parameter selects
  `Payment-Authorization`; the client MUST send the credential in that
  field. Clients MUST NOT send the credential in a different field than
  the one selected by the challenge. Clients that do not support
  `Payment-Authorization` MUST NOT send a Payment credential for that
  challenge. Servers MUST include this parameter in the challenge
  binding when it is present. Clients MUST echo it unchanged in the
  credential's `challenge` object. `Payment-Authorization` is
  RECOMMENDED when a resource needs to preserve `Authorization` for
  ordinary authentication.
{: #req-core-026}

**`opaque`**: Base64url-encoded {{RFC4648}} JSON {{RFC8259}} containing
  server-defined correlation data (e.g., a payment processor intent
  identifier). The value MUST be a JSON object whose values are strings
  (a flat string-to-string map). Clients MUST return this parameter
  unchanged in the credential and MUST NOT modify it. The JSON MUST be
  serialized using JSON Canonicalization Scheme (JCS) {{RFC8785}} before
  base64url encoding. Servers MUST include `opaque` in the challenge
  binding ({{challenge-binding}}) to ensure tamper protection.
{: #req-core-027}

Unknown parameters MUST be ignored by clients.
{: #req-core-028}

#### Challenge Binding

Servers MUST bind the challenge `id` to `realm`, `method`, `intent`, and
`request`, and to `expires`, `digest`, `opaque`, and `header` when present. This
prevents request integrity attacks where a client signs or submits a
payment different from what the server intended. The `description`
parameter is excluded because it is not used for payment verification.
{: #req-core-029}

Servers MUST verify the binding when processing a credential and MUST
reject a credential whose echoed challenge parameters do not match the
expected binding.
{: #req-core-030}

The binding mechanism is implementation-defined. Servers MAY use stateful
storage (e.g., database lookup) or stateless verification (e.g., HMAC,
authenticated encryption) to validate the binding.
{: #req-core-031}

##### Recommended: HMAC-SHA256 Binding

Servers using HMAC-SHA256 for stateless challenge binding SHOULD compute
the challenge `id` as follows:
{: #req-core-032}

The HMAC input consists of six fixed prefix slots, an optional `header`
slot, and a final `opaque` slot. Required fields supply their string value;
optional fields use an empty string (`""`) when absent. The `header` slot
is omitted when `header` is absent. When `header` is present, its slot is
inserted immediately before `opaque`. Thus the two layouts are:

~~~
realm|method|intent|request|expires|digest|opaque
realm|method|intent|request|expires|digest|header|opaque
~~~

This preserves the HMAC input for challenges that predate `header`. The
slots are:

| Slot | Field | Value |
|------|-------|-------|
| 0 | `realm` | Required. String value. |
| 1 | `method` | Required. String value. |
| 2 | `intent` | Required. String value. |
| 3 | `request` | Required. JCS-serialized per {{RFC8785}}, then base64url-encoded. |
| 4 | `expires` | Optional. String value if present; empty string if absent. |
| 5 | `digest` | Optional. String value if present; empty string if absent. |
| 6 | `header` | Present only when the `header` parameter is present. The value `Payment-Authorization`. |
| last | `opaque` | Optional. JCS-serialized per {{RFC8785}}, then base64url-encoded if present; empty string if absent. |

The computation proceeds as follows:

1. Populate the six prefix slots as described above. If `header` is
   present, append its value. Append the `opaque` value last, using an empty
   string when it is absent.

2. Join the populated slots with the pipe character (`|`) as delimiter.
   Every slot other than `header` is always present in the joined string;
   absent optional fields appear as empty segments (e.g.,
   `...|expires||opaque_b64url` when `digest` is absent and `header` is
   omitted). The `header` slot is omitted entirely when the parameter is
   absent.

3. Compute HMAC-SHA256 over the resulting string using a server secret.

4. Encode the HMAC output as base64url without padding ({{RFC4648}}
   Section 5).

~~~
values = [
    realm,
    method,
    intent,
    request_b64url,
    expires or "",
    digest or "",
]
if header is present:
    values.append(header)
values.append(opaque_b64url or "")
input = "|".join(values)
id = base64url(HMAC-SHA256(server_secret, input))
~~~

The base optional fields use fixed positional slots with empty strings when
absent, rather than being omitted. This avoids ambiguity between
combinations of optional fields — for example, `(expires set, no digest)`
and `(no expires, digest set)` produce distinct inputs. Clients echo the
challenge `id` and bound fields; they do not know the server secret and do
not recompute this HMAC. A deterministic construction nevertheless allows
different server components and implementations to issue and verify the
same challenge.

###### HMAC-SHA256 Test Vectors

The following vectors use the UTF-8 server secret `test-vector-secret` and
this request object:

~~~json
{"amount":"1000000"}
~~~

Its JCS serialization has the base64url encoding
`eyJhbW91bnQiOiIxMDAwMDAwIn0`. All vectors omit `expires` and `digest`.

In the following inputs, adjacent quoted strings are concatenated without
whitespace. The legacy layout, with neither `header` nor `opaque`, is:

~~~
input = "api.example.com|tempo|charge|"
        "eyJhbW91bnQiOiIxMDAwMDAwIn0|||"
~~~

Its challenge `id` is:

~~~
X6v1eo7fJ76gAxqY0xN9Jd__4lUyDDYmriryOM-5FO4
~~~

With `header="Payment-Authorization"` and no `opaque`, the input is:

~~~
input = "api.example.com|tempo|charge|"
        "eyJhbW91bnQiOiIxMDAwMDAwIn0|||"
        "Payment-Authorization|"
~~~

Its challenge `id` is:

~~~
S91xi-OFGZPMs-j7GsX0FDpIkmCcZT1P9XyV58WNy_U
~~~

Finally, with `header="Payment-Authorization"` and the following `opaque`
object:

~~~json
{"pi":"pi_123"}
~~~

the base64url-encoded `opaque` value is `eyJwaSI6InBpXzEyMyJ9`, and the
input is:

~~~
input = "api.example.com|tempo|charge|"
        "eyJhbW91bnQiOiIxMDAwMDAwIn0|||"
        "Payment-Authorization|eyJwaSI6InBpXzEyMyJ9"
~~~

Its challenge `id` is:

~~~
CJ4X1O4aTDmS59hfdhnhBtxIQjWDOf0bcrhsswwMOW8
~~~

#### Example Challenge

This challenge omits `header` and therefore selects the default
credential field `Authorization` (see {{credential-header}}).

~~~http
HTTP/1.1 402 Payment Required
Cache-Control: no-store
WWW-Authenticate: Payment id="x7Tg2pLqR9mKvNwY3hBcZa",
    realm="api.example.com",
    method="example",
    intent="charge",
    expires="2025-01-15T12:05:00Z",
    request="eyJhbW91bnQiOiIxMDAwIiwiY3VycmVuY3kiOiJ1c2QiLCJyZWNpcGllbnQiOiJhY2N0XzEyMyJ9"
~~~

Decoded `request` example:

~~~json
{
  "amount": "1000",
  "currency": "usd",
  "recipient": "acct_123"
}
~~~

#### Example Challenge Selecting an Alternate Header

This challenge includes `header="Payment-Authorization"`. The client
MUST send the corresponding Payment credential in the
`Payment-Authorization` header, not in `Authorization`.
{: #req-core-033}

~~~http
HTTP/1.1 402 Payment Required
Cache-Control: no-store
WWW-Authenticate: Payment id="x7Tg2pLqR9mKvNwY3hBcZa",
    realm="api.example.com",
    method="example",
    intent="charge",
    header="Payment-Authorization",
    expires="2025-01-15T12:05:00Z",
    request="eyJhbW91bnQiOiIxMDAwIiwiY3VycmVuY3kiOiJ1c2QiLCJyZWNpcGllbnQiOiJhY2N0XzEyMyJ9"
~~~

### Request Body Digest Binding

Servers SHOULD include the `digest` parameter when issuing challenges for
requests with bodies. The digest value is computed per [RFC9530]:
{: #req-core-034}

~~~http
WWW-Authenticate: Payment id="...",
    realm="api.example.com",
    method="example",
    intent="charge",
    digest="sha-256=:X48E9qOokqqrvdts8nOJRJN3OWDUoyWxBf7kbu9DBPE=:",
    expires="2025-01-15T12:05:00Z",
    request="..."
~~~

When verifying a credential with a `digest` parameter, servers MUST:
{: #req-core-035}

1. Compute the digest of the current request body per [RFC9530]
2. Compare it with the `digest` value from the challenge
3. Reject the credential if the digests do not match


## Credentials {#credential-header}

The default HTTP field for the Payment credential is `Authorization`.

A challenge that omits the `header` parameter selects this default.
Clients receiving such a challenge MUST send the Payment credential in
the `Authorization` header.
{: #req-core-036}

A challenge that includes the `header` parameter selects
`Payment-Authorization` instead of the default. The value MUST be
`Payment-Authorization`; this specification does not allow any other
field name, to avoid collision with other HTTP fields. Servers MUST NOT
emit a `header` parameter with any other value. Clients receiving such a
challenge MUST send the Payment credential in the
`Payment-Authorization` header. Clients MUST NOT send the credential in
a different field than the one selected by the challenge. Clients MUST
treat any other `header` value as an unrecognized challenge and MUST NOT
send a Payment credential for it.
{: #req-core-037}

Servers MUST accept a Payment credential for a given challenge only from
the field selected by that challenge. A Payment credential received in
any other field MUST NOT satisfy the challenge.
{: #req-core-038}

The field value uses base64url encoding without
padding per {{RFC4648}} Section 5:

~~~abnf
credentials     = "Payment" 1*SP base64url-nopad
base64url-nopad = 1*( ALPHA / DIGIT / "-" / "_" )
~~~

The base64url-nopad value is a base64url-encoded JSON object (without padding)
containing:

| Field | Type | Required | Description |
|-------|------|----------|-------------|
| `challenge` | object | Yes | Echoed challenge parameters |
| `source` | string | No | Payer identifier (see below) |
| `payload` | object | Yes | Method-specific payment proof |

It is RECOMMENDED that `source` use the DID format [W3C-DID].
{: #req-core-100}

The `challenge` object contains the parameters from the original challenge:

| Field | Type | Description |
|-------|------|-------------|
| `id` | string | Challenge identifier |
| `realm` | string | Protection space |
| `method` | string | Payment method identifier |
| `intent` | string | Payment intent type |
| `request` | string | Base64url-encoded payment request |
| `description` | string | Human-readable payment purpose (if present in challenge) |
| `opaque` | string | Base64url-encoded server correlation data (if present in challenge) |
| `digest` | string | Content digest  |
| `expires` | string | Challenge expiration timestamp |
| `header` | string | `Payment-Authorization` when the challenge selected that field (included only when the challenge contained `header`) |

The `payload` field contains the payment-method-specific data needed to
complete the payment challenge. Payment method specifications define the
exact structure.

When the original challenge omitted `header`, clients MUST NOT include a
`header` field in the credential's `challenge` object.
{: #req-core-039}

### Example Credential

This credential corresponds to a challenge that omitted `header`, so it
is sent in the default `Authorization` field:

~~~http
GET /api/data HTTP/1.1
Host: api.example.com
Authorization: Payment eyJjaGFsbGVuZ2UiOnsiaWQiOiJ4N1RnMnBMcVI5bUt2TndZM2hCY1phIiwicmVhbG0iOiJhcGkuZXhhbXBsZS5jb20iLCJtZXRob2QiOiJleGFtcGxlIiwiaW50ZW50IjoiY2hhcmdlIiwicmVxdWVzdCI6ImV5SmhiVzkxYm5RaU9pSXhNREF3SWl3aVkzVnljbVZ1WTNraU9pSjFjMlFpTENKeVpXTnBjR2xsYm5RaU9pSmhZMk4wWHpFeU15SjkiLCJleHBpcmVzIjoiMjAyNS0wMS0xNVQxMjowNTowMFoifSwicGF5bG9hZCI6eyJwcm9vZiI6IjB4YWJjMTIzLi4uIn19
~~~

Decoded credential:

~~~json
{
  "challenge": {
    "id": "x7Tg2pLqR9mKvNwY3hBcZa",
    "realm": "api.example.com",
    "method": "example",
    "intent": "charge",
    "request": "eyJhbW91bnQiOiIxMDAwIiwiY3VycmVuY3kiOiJ1c2QiLCJyZWNpcGllbnQiOiJhY2N0XzEyMyJ9",
    "expires": "2025-01-15T12:05:00Z"
  },
  "payload": {
    "proof": "0xabc123..."
  }
}
~~~

### Example Credential with Alternate Header

This credential corresponds to a challenge that included
`header="Payment-Authorization"`. The client MUST send it in
`Payment-Authorization`, and MUST echo `header` in the credential's
`challenge` object:
{: #req-core-040}

~~~http
GET /api/data HTTP/1.1
Host: api.example.com
Authorization: Bearer mF_9.B5f-4.1JqM
Payment-Authorization: Payment eyJjaGFsbGVuZ2UiOnsiaWQiOiJ4N1RnMnBMcVI5bUt2TndZM2hCY1phIiwicmVhbG0iOiJhcGkuZXhhbXBsZS5jb20iLCJtZXRob2QiOiJleGFtcGxlIiwiaW50ZW50IjoiY2hhcmdlIiwicmVxdWVzdCI6ImV5SmhiVzkxYm5RaU9pSXhNREF3SWl3aVkzVnljbVZ1WTNraU9pSjFjMlFpTENKeVpXTnBjR2xsYm5RaU9pSmhZMk4wWHpFeU15SjkiLCJoZWFkZXIiOiJQYXltZW50LUF1dGhvcml6YXRpb24iLCJleHBpcmVzIjoiMjAyNS0wMS0xNVQxMjowNTowMFoifSwicGF5bG9hZCI6eyJwcm9vZiI6IjB4YWJjMTIzLi4uIn19
~~~

Decoded credential:

~~~json
{
  "challenge": {
    "id": "x7Tg2pLqR9mKvNwY3hBcZa",
    "realm": "api.example.com",
    "method": "example",
    "intent": "charge",
    "request": "eyJhbW91bnQiOiIxMDAwIiwiY3VycmVuY3kiOiJ1c2QiLCJyZWNpcGllbnQiOiJhY2N0XzEyMyJ9",
    "header": "Payment-Authorization",
    "expires": "2025-01-15T12:05:00Z"
  },
  "payload": {
    "proof": "0xabc123..."
  }
}
~~~

## Payment-Receipt Header {#payment-receipt-header}

Servers SHOULD include a `Payment-Receipt` header on successful responses:
{: #req-core-041}

~~~abnf
Payment-Receipt = base64url-nopad
~~~

The decoded JSON object contains:

| Field | Type | Description |
|-------|------|-------------|
| `status` | string | `"success"` — receipts are only issued on successful payment |
| `method` | string | Payment method used |
| `timestamp` | string | {{RFC3339}} settlement timestamp |
| `reference` | string | Method-specific reference (tx hash, invoice id, etc.) |

Payment method specifications MAY define additional fields for receipts.
{: #req-core-042}

### Receipt Status Semantics

The `status` field MUST be `"success"`, indicating the payment was
verified and settled successfully. Receipts are only issued on
successful payment responses (2xx status codes).
{: #req-core-043}

Servers MUST NOT return a `Payment-Receipt` header on error responses.
Payment failures are communicated via HTTP status codes and Problem
Details {{RFC9457}}. Servers MUST return 402 with a fresh challenge
and appropriate problem type when payment verification fails.
{: #req-core-044}

# Payment Methods {#payment-methods}

## Method Identifier Format

Payment methods are identified by lowercase ASCII letters:

~~~abnf
payment-method-id = 1*LOWERALPHA
~~~

Method identifiers are case-sensitive and MUST be lowercase.
{: #req-core-045}

## Method Registry

Payment methods are registered in the HTTP Payment Methods registry
({{payment-method-registry}}). Each registered method has an associated specification
that defines the `request` and `payload` schemas.

# Payment Intents {#payment-intents}

Payment intents describe the type of payment being requested.

## Intent Identifiers

~~~abnf
intent = 1*( ALPHA / DIGIT / "-" )
~~~

## Intent Specifications

Payment intents are defined in separate intent specifications that:

- Define the semantic meaning of the intent
- Specify required and optional `request` fields
- Specify `payload` requirements
- Define verification and settlement semantics
- Register the intent in the Payment Intent Registry ({{payment-intent-registry}})

See the Payment Intent Registry for registered intents.

## Intent Negotiation

If a server supports multiple intents, it MAY issue multiple challenges:
{: #req-core-046}

~~~http
WWW-Authenticate: Payment id="abc", realm="api.example.com", method="example", intent="charge", request="..."
WWW-Authenticate: Payment id="def", realm="api.example.com", method="example", intent="authorize", request="..."
~~~

Clients choose which challenge to respond to. Clients that do not
recognize an intent SHOULD treat the challenge as unsupported.
{: #req-core-047}

## Client Payment Preferences {#client-payment-preferences}

Clients MAY send an `Accept-Payment` request header to declare which
payment method and intent combinations they support.
{: #req-core-048}

The header uses the same weighted-preference model as other HTTP
negotiation fields: omitted `q` values are equivalent to `q=1`, and
`q=0` means "do not use".

~~~abnf
Accept-Payment = #payment-range
payment-range  = payment-token [ weight ]
payment-token  = payment-method-or-wildcard "/" intent-or-wildcard
payment-method-or-wildcard = payment-method-id / "*"
intent-or-wildcard         = intent-token / "*"
~~~

Examples:

~~~http
Accept-Payment: tempo/charge, tempo/session, stripe/charge;q=0.5, solana/charge;q=0.3
Accept-Payment: tempo/*, solana/*;q=0.6, */session;q=0.3
Accept-Payment: tempo/charge, tempo/session;q=0, solana/charge
~~~

When `Accept-Payment` is present, servers SHOULD consider it when
choosing which Payment challenges to return.
{: #req-core-049}

Specifically, servers SHOULD:
{: #req-core-050}

- Filter challenges to those matching at least one declared range with `q>0`
- Order matching challenges by descending client `q` value
- Preserve server preference order when multiple matches have the same `q`
- Prefer the most specific matching range when multiple ranges match the same challenge

If `Accept-Payment` is absent, servers MUST behave as though the client
accepts any method and intent combination.
{: #req-core-051}

If `Accept-Payment` is malformed, servers MAY ignore it.
{: #req-core-052}

If `Accept-Payment` is present but no available challenge matches a
declared range with `q>0`, servers MAY ignore the header and return
their normal set of challenges.
{: #req-core-053}

The `WWW-Authenticate: Payment` challenge remains authoritative even
when `Accept-Payment` is used. Clients MUST validate the returned
challenge before authorizing payment.
{: #req-core-054}

# Error Handling

## Error Response Format

Servers SHOULD return Problem Details {{RFC9457}} error bodies for
payment-related errors, using the HTTP status defined below. For example:
{: #req-core-055}

~~~json
{
  "type": "https://paymentauth.org/problems/payment-required",
  "title": "Payment Required",
  "status": 402,
  "detail": "Human-readable description"
}
~~~

The `type` URI SHOULD correspond to one of the problem types defined
below, and the canonical base URI for problem types is
`https://paymentauth.org/problems/`.
{: #req-core-056}

## Error Codes

| Code | HTTP | Description |
|------|------|-------------|
| `payment-required` | 402 | Resource requires payment |
| `payment-insufficient` | 402 | Amount too low |
| `payment-expired` | 402 | Challenge or authorization expired |
| `verification-failed` | 402 | Proof invalid |
| `payment-outcome-unknown` | 402 | Payment may still complete; do not pay again |
| `method-unsupported` | 400 | Method not accepted |
| `malformed-credential` | 402 | Invalid credential format |
| `invalid-challenge` | 402 | Challenge ID unknown or already used |
| `bad-request` | 400 | Malformed request or invalid parameters |
| `invalid-payload` | 402 | Credential payload does not match schema |
| `internal-payment-error` | 500 | Unexpected payment processing error |
| `payment-action-required` | 402 | Payment requires additional action |

## Retry Behavior

Servers SHOULD use the `Retry-After` HTTP header {{RFC9110}} to indicate
when clients may retry:
{: #req-core-057}

~~~http
HTTP/1.1 402 Payment Required
Retry-After: 60
WWW-Authenticate: Payment ...
~~~

# Extensibility

## Payment Method Specifications

Payment method specifications MUST define:
{: #req-core-058}

1. **Method Identifier**: Unique lowercase string
2. **Request Schema**: JSON structure for the `request` parameter
3. **Payload Schema**: JSON structure for credential payloads
4. **Verification Procedure**: How servers validate proofs
5. **Settlement Procedure**: How payment is finalized
6. **Security Considerations**: Method-specific threats and mitigations

## Versioning {#versioning}

The Payment scheme uses a layered versioning strategy:

### Core Protocol

The `Payment` scheme name is the stable identifier. The core protocol
does NOT carry a version on the wire, consistent with all deployed HTTP
authentication schemes (`Basic`, `Bearer`, `Digest`). Evolution happens
through adding optional parameters and fields; implementations MUST
ignore unknown parameters and fields. If a future change is truly
incompatible, a new scheme name (e.g., `Payment2`) would be registered.
{: #req-core-059}

### Payment Methods {#versioning-payment-methods}

Payment method specifications MAY include a `version` field in their
`methodDetails`. The absence of a `version` field is implicitly
version 1. When a breaking change is needed, the method specification
adds a `version` field starting at `2`. Compatible changes (adding
optional fields, defining defaults) do not require a version change.
Methods MAY also register a new identifier for changes fundamental
enough to warrant a distinct name.
{: #req-core-060}

### Payment Intents {#versioning-payment-intents}

Payment intents do not carry a version. They evolve through the same
compatibility rules as the core: adding optional fields with defined
defaults is compatible, and breaking changes require a new intent
identifier (e.g., `charge-v2`).

## Custom Parameters

Implementations MAY define additional parameters in challenges:
{: #req-core-061}

- Parameters MUST use lowercase names
  {: #req-core-062}
- Unknown parameters MUST be ignored by clients
  {: #req-core-063}

## Size Considerations

Servers SHOULD keep challenges under 8KB. Clients MUST be able to handle
challenges of at least 4KB. Servers MUST be able to handle credentials
of at least 4KB.
{: #req-core-064}

# Internationalization Considerations

## Character Encoding

All string values use UTF-8 encoding {{RFC3629}}:

- The `request` and credential payloads are JSON {{RFC8259}}
- Payment method identifiers are restricted to ASCII lowercase
- The `realm` parameter SHOULD use ASCII-only values per {{RFC9110}}
  {: #req-core-065}

## Human-Readable Text

The `description` parameter may contain localized text. Servers SHOULD
use the `Accept-Language` request header {{RFC9110}} to determine the
appropriate language.
{: #req-core-066}

# Security Considerations

## Threat Model

This specification assumes:

- Attackers can observe all network traffic
- Attackers can inject, modify, or replay messages
- Attackers may control malicious servers or clients

## Transport Security

This specification REQUIRES TLS 1.2 {{!RFC5246}} or later for all Payment
authentication flows. TLS 1.3 {{RFC8446}} is RECOMMENDED.
{: #req-core-067}

Implementations MUST use TLS when transmitting Payment challenges and
credentials. Payment credentials contain sensitive authorization data
that could result in financial loss if intercepted.
{: #req-core-068}

Servers MUST NOT issue Payment challenges over unencrypted HTTP. Clients
MUST NOT send Payment credentials over unencrypted HTTP. Implementations
SHOULD reject Payment protocol messages received over non-TLS connections.
{: #req-core-069}

### Credential Handling

Payment credentials are bearer tokens that authorize financial transactions.
Servers and intermediaries MUST NOT log Payment credentials or include them
in error messages, debugging output, or analytics. Credential exposure could
enable replay attacks or unauthorized payments.
{: #req-core-070}

Implementations MUST treat Payment credentials with the same care as
authentication passwords or session tokens. Credentials SHOULD be stored
only in memory and cleared after use.
{: #req-core-071}

### Challenge-Binding Secret Management

Implementations that use a shared secret for stateless challenge binding
(for example, HMAC) MUST keep that secret on trusted server-side systems
only and MUST NOT disclose it to clients. Servers MUST NOT log the secret
or include it in error messages, debugging output, or analytics.
{: #req-core-072}

If a server rotates a challenge-binding secret, it SHOULD continue
verifying challenges issued under the previous secret until those
challenges expire, or use an equivalent migration strategy that avoids
invalidating unexpired challenges.
{: #req-core-073}


## Replay Protection

Payment methods used with this specification MUST provide single-use
proof semantics. A payment proof MUST be usable exactly once; subsequent
attempts to use the same proof MUST be rejected by the payment method
infrastructure.
{: #req-core-074}


## Idempotency and Side Effects {#idempotency-and-side-effects}

Servers MUST NOT perform side effects (database writes, external API
calls, resource creation) for requests that have not been paid. The
unpaid request that triggers a 402 challenge MUST NOT modify server
state beyond recording the challenge itself.
{: #req-core-075}

For non-idempotent methods (POST, PUT, DELETE), servers SHOULD accept
an `Idempotency-Key` header to enable safe client retries. When a client
retries a request with the same `Idempotency-Key` and a valid Payment
credential, the server SHOULD return the same response as the original
successful request without re-executing the operation.
{: #req-core-076}

A `payment-outcome-unknown` response ({{outcome-unknown}}) is not the
response of a successful request. Servers MUST NOT store it and replay
it for a later request with the same `Idempotency-Key`.
{: #req-core-109}

## Concurrent Request Handling {#concurrent-requests}

Servers MUST ensure that concurrent requests with the same Payment
credential result in at most one successful payment settlement and one
resource delivery. Race conditions between parallel requests could
otherwise cause double-payment or double-delivery.
{: #req-core-077}

Implementations SHOULD use atomic operations or distributed locks when
verifying and consuming Payment credentials. The credential verification
and resource delivery SHOULD be performed as an atomic operation where
possible.
{: #req-core-078}

## Amount Verification {#amount-verification}

Clients MUST verify before authorizing payment:
{: #req-core-079}

1. Requested amount is reasonable for the resource
2. Recipient/address is expected
3. Currency/asset is as expected
4. Validity window is appropriate

Clients MUST NOT rely on the `description` parameter for payment
verification. Malicious servers could provide a misleading description
while the actual `request` payload requests a different amount.
{: #req-core-080}

## Privacy

- Servers MUST NOT require user accounts for payment. A resource MAY
  still require other authentication for access, as a policy separate
  from payment.
  {: #req-core-081}
- Payment methods SHOULD support pseudonymous options where possible.
  {: #req-core-082}
- Servers SHOULD NOT log Payment credentials in plaintext
  {: #req-core-083}

## Credential Storage

Implementations MUST treat any header carrying a Payment credential and
`Payment-Receipt` headers as sensitive data.
{: #req-core-084}

## Other Authentication Credentials

Credentials for other authentication ({{other-authentication}}) can
be bearer tokens that any holder can replay. Clients SHOULD send them
only to the origins they were issued for, and MUST NOT send them on a
redirect to another origin. Intermediaries that forward a paid
request to another origin MUST NOT forward the client's other
authentication credentials unless that mechanism permits it. Servers
MUST NOT accept a proof of other authentication from a
`Payment-Receipt` or from a Payment credential's `opaque` value.
Proofs that a payment method defines inside `payload` are part of the
Payment scheme and are governed by that method's specification.
{: #req-core-085}

## Intermediary Handling of 402

HTTP intermediaries (proxies, caches, CDNs) may not recognize 402 as an
authentication challenge in the same way they handle 401. While this
specification uses `WWW-Authenticate` headers with 402 responses following
the same syntax as {{RFC9110}}, intermediaries that perform special
processing for 401 (such as stripping credentials or triggering
authentication prompts) may not apply the same behavior to 402.

Servers SHOULD NOT rely on intermediary-specific handling of 402 responses.
Clients MUST be prepared to receive 402 responses through any intermediary.
{: #req-core-086}

## Caching

Payment challenges contain unique identifiers and time-sensitive payment
data that MUST NOT be cached or reused. To prevent challenge replay and
stale payment information:
{: #req-core-087}

Servers MUST send `Cache-Control: no-store` {{RFC9111}} with 402 responses; this ensures no shared cache reuse.
{: #req-core-088}

Responses containing `Payment-Receipt` headers MUST include
`Cache-Control: private` to prevent shared caches from storing
payment receipts.
{: #req-core-089}

When a request carries a Payment credential in a field other than
`Authorization`, every corresponding response MUST include
`Cache-Control: private` or `Cache-Control: no-store`. {{RFC9111}}
Section 3.5 restricts shared caching of responses to requests that
contain `Authorization`; that protection does not apply to
`Payment-Authorization`. `Payment-Receipt` is optional and does not by
itself prevent shared caches from storing those responses.
{: #req-core-090}

## Cross-Origin Considerations

Clients (particularly browser-based wallets) SHOULD:
{: #req-core-091}

- Clearly display the origin requesting payment
- Require explicit user confirmation before authorizing payments
- Not automatically respond to Payment challenges

## Denial of Service

Servers SHOULD implement rate limiting on challenges issued and
credential verification attempts.
{: #req-core-092}

# IANA Considerations

## Authentication Scheme Registration

This document registers the "Payment" authentication scheme in the
"Hypertext Transfer Protocol (HTTP) Authentication Scheme Registry"
established by {{RFC9110}}:

- **Authentication Scheme Name**: Payment
- **Reference**: This document, {{the-payment-authentication-scheme}}
- **Notes**: Used with HTTP 402 status code for proof-of-payment flows

## Header Field Registration

This document registers the following header fields:

| Field Name | Status | Reference |
|------------|--------|-----------|
| Accept-Payment | permanent | This document, {{client-payment-preferences}} |
| Payment-Authorization | permanent | This document, {{credential-header}} |
| Payment-Receipt | permanent | This document, {{payment-receipt-header}} |

## Payment Method Registry {#payment-method-registry}

This document establishes the "HTTP Payment Methods" registry. This
registry uses the "Specification Required" policy defined in {{RFC8126}}.

Registration requests must include:

- **Method Identifier**: Unique lowercase ASCII letters (`a-z`)
- **Description**: Brief payment-method description
- **Specification pointer**: Reference to the specification document
- **Registrant Contact**: Contact information for the registrant

## Payment Intent Registry {#payment-intent-registry}

This document establishes the "HTTP Payment Intents" registry. This
registry uses the "Specification Required" policy defined in {{RFC8126}}.

Registration requests must include:

- **Intent Identifier**: Unique lowercase ASCII string
- **Description**: Brief description of the intent semantics
- **Specification pointer**: Reference to the specification document
- **Registrant Contact**: Contact information for the registrant

The registry is initially empty. Intent specifications register their
identifiers upon publication.

--- back

# ABNF Collected

~~~abnf
; HTTP Authentication Challenge (following RFC 7235 Section 2.1)
payment-challenge = "Payment" [ 1*SP auth-params ]
auth-params       = auth-param *( OWS "," OWS auth-param )
auth-param        = token BWS "=" BWS ( token / quoted-string )

; Required parameters: id, realm, method, intent, request
; The id parameter is required by prose to be non-empty after parsing.
; Optional parameters: expires, digest, description, header, opaque

; Payment credential field value (Authorization by default;
; Payment-Authorization when the challenge includes header)
payment-credentials = "Payment" 1*SP base64url-nopad
Payment-Authorization = payment-credentials

; Client payment preferences
Accept-Payment = #payment-range
payment-range = payment-token [ weight ]
payment-token = payment-method-or-wildcard "/" intent-or-wildcard
payment-method-or-wildcard = payment-method-id / "*"
intent-or-wildcard = intent-token / "*"

; Payment-Receipt header field value
Payment-Receipt = base64url-nopad

; Base64url encoding without padding per RFC 4648 Section 5
base64url-nopad = 1*( ALPHA / DIGIT / "-" / "_" )

; Payment method identifier (lowercase only)
payment-method-id   = 1*LOWERALPHA
LOWERALPHA          = %x61-7A  ; a-z

; Payment intent
intent-token = 1*( ALPHA / DIGIT / "-" )
~~~

# Examples

## One-Time Charge

A client requests a resource, receives a payment challenge, fulfills
the payment, and receives the resource with a receipt.

~~~
Client                                 Server
   │                                      │
   │  (1) GET /resource                   │
   ├─────────────────────────────────────>│
   │                                      │
   │  (2) 402 Payment Required            │
   │      WWW-Authenticate: Payment ...   │
   │<─────────────────────────────────────┤
   │                                      │
   │  (3) Fulfill payment challenge       │
   │      (method-specific)               │
   │                                      │
   │  (4) GET /resource                   │
   │      Authorization: Payment ...      │
   ├─────────────────────────────────────>│
   │                                      │
   │  (5) 200 OK                          │
   │      Payment-Receipt: ...            │
   │<─────────────────────────────────────┤
   │                                      │
~~~

**Challenge:**

~~~http
HTTP/1.1 402 Payment Required
Cache-Control: no-store
Content-Type: application/problem+json
WWW-Authenticate: Payment id="qB3wErTyU7iOpAsD9fGhJk",
    realm="api.example.com",
    method="invoice",
    intent="charge",
    expires="2025-01-15T12:05:00Z",
    request="eyJhbW91bnQiOiIxMDAwIiwiY3VycmVuY3kiOiJ1c2QiLCJpbnZvaWNlIjoiaW52XzEyMzQ1In0"

{
  "type": "https://paymentauth.org/problems/payment-required",
  "title": "Payment Required",
  "status": 402,
  "detail": "Payment required for access.",
  "challengeId": "qB3wErTyU7iOpAsD9fGhJk"
}
~~~

Decoded `request`:

~~~json
{
  "amount": "1000",
  "currency": "usd",
  "invoice": "inv_12345"
}
~~~

**Credential:**

~~~http
GET /resource HTTP/1.1
Host: api.example.com
Authorization: Payment eyJjaGFsbGVuZ2UiOnsiZXhwaXJlcyI6IjIwMjUtMDEtMTVUMTI6MDU6MDBaIiwiaWQiOiJxQjN3RXJUeVU3aU9wQXNEOWZHaEprIiwiaW50ZW50IjoiY2hhcmdlIiwibWV0aG9kIjoiaW52b2ljZSIsInJlYWxtIjoiYXBpLmV4YW1wbGUuY29tIiwicmVxdWVzdCI6ImV5SmhiVzkxYm5RaU9pSXhNREF3SWl3aVkzVnljbVZ1WTNraU9pSjFjMlFpTENKcGJuWnZhV05sSWpvaWFXNTJYekV5TXpRMUluMCJ9LCJwYXlsb2FkIjp7InByZWltYWdlIjoiMHhhYmMxMjMuLi4ifX0
~~~

Decoded credential:

~~~json
{
  "challenge": {
    "id": "qB3wErTyU7iOpAsD9fGhJk",
    "realm": "api.example.com",
    "method": "invoice",
    "intent": "charge",
    "request": "eyJhbW91bnQiOiIxMDAwIiwiY3VycmVuY3kiOiJ1c2QiLCJpbnZvaWNlIjoiaW52XzEyMzQ1In0",
    "expires": "2025-01-15T12:05:00Z"
  },
  "payload": {
    "preimage": "0xabc123..."
  }
}
~~~

**Success:**

~~~http
HTTP/1.1 200 OK
Cache-Control: private
Payment-Receipt: eyJzdGF0dXMiOiJzdWNjZXNzIiwibWV0aG9kIjoiaW52b2ljZSIsInRpbWVzdGFtcCI6IjIwMjUtMDEtMTVUMTI6MDA6MDBaIiwicmVmZXJlbmNlIjoiaW52XzEyMzQ1In0
Content-Type: application/json

{"data": "..."}
~~~

## Challenge Negotiation with Accept-Payment

The client can pre-declare its supported payment capabilities and let
the server tailor the 402 response:

~~~http
GET /resource HTTP/1.1
Host: api.example.com
Accept-Payment: tempo/charge, tempo/session, stripe/charge;q=0.5, solana/charge;q=0.3
~~~

If the server supports all four combinations, it SHOULD prefer the
higher-ranked `tempo` challenges, then `stripe/charge`, then
`solana/charge`:
{: #req-core-093}

~~~http
HTTP/1.1 402 Payment Required
Cache-Control: no-store
WWW-Authenticate: Payment id="pT7yHnKmQ2wErXsZ5vCbNl", realm="api.example.com", method="tempo", intent="charge", request="..."
WWW-Authenticate: Payment id="nH6xJkLpO3qRtYsA6wDcVb", realm="api.example.com", method="tempo", intent="session", request="..."
WWW-Authenticate: Payment id="mF8uJkLpO3qRtYsA6wDcVb", realm="api.example.com", method="stripe", intent="charge", request="..."
WWW-Authenticate: Payment id="kD4vLmNpQ2rStUwX5yAbCe", realm="api.example.com", method="solana", intent="charge", request="..."
~~~

When multiple entries omit `q`, they are equally preferred. In that
case, the server MAY order the returned challenges according to its own
policy:
{: #req-core-094}

~~~http
GET /resource HTTP/1.1
Host: api.example.com
Accept-Payment: tempo/charge, solana/charge
~~~

~~~http
HTTP/1.1 402 Payment Required
Cache-Control: no-store
WWW-Authenticate: Payment id="sK9vLmQwErTyUiOpA2dFgH", realm="api.example.com", method="solana", intent="charge", request="..."
WWW-Authenticate: Payment id="rJ8uKnLpO3qWtYsA6wDcVb", realm="api.example.com", method="tempo", intent="charge", request="..."
~~~

Clients can also use wildcards to express broader support. In the
following example, the client prefers any `tempo` payment method, then
any `solana` method, and least prefers `stripe/charge`:

~~~http
GET /stream HTTP/1.1
Host: api.example.com
Accept-Payment: tempo/*, solana/*;q=0.6, stripe/charge;q=0.2
~~~

If the server can offer `tempo/session`, `tempo/charge`,
`solana/charge`, and `stripe/charge`, it SHOULD rank the `tempo` offers
first, then `solana/charge`, then `stripe/charge`:
{: #req-core-095}

~~~http
HTTP/1.1 402 Payment Required
Cache-Control: no-store
WWW-Authenticate: Payment id="tM4nOpQrS5uVwXyZ6aBcDe", realm="api.example.com", method="tempo", intent="session", request="..."
WWW-Authenticate: Payment id="uN5oPqRsT6vWxYzA7bCdEf", realm="api.example.com", method="tempo", intent="charge", request="..."
WWW-Authenticate: Payment id="qE3rFgHiJ4kLmNpO5sAtBu", realm="api.example.com", method="solana", intent="charge", request="..."
WWW-Authenticate: Payment id="vP6qRtSuV7wXyZaB8cDeFg", realm="api.example.com", method="stripe", intent="charge", request="..."
~~~

Clients can set `q=0` to declare that a capability is not acceptable.
In this example, the client is able to use `tempo/session`, but does not
wish to receive that challenge for this request:

~~~http
GET /download HTTP/1.1
Host: api.example.com
Accept-Payment: tempo/charge, tempo/session;q=0, solana/charge;q=0.8, stripe/charge;q=0.4
~~~

If the server would otherwise offer `tempo/charge`, `tempo/session`,
`solana/charge`, and `stripe/charge`, it SHOULD omit `tempo/session`
from the ranked set:
{: #req-core-096}

~~~http
HTTP/1.1 402 Payment Required
Cache-Control: no-store
WWW-Authenticate: Payment id="wQ7rStTuV8xYzAbC9dEfGh", realm="api.example.com", method="tempo", intent="charge", request="..."
WWW-Authenticate: Payment id="yR5tUvWxY6zAbCdE7fGhIj", realm="api.example.com", method="solana", intent="charge", request="..."
WWW-Authenticate: Payment id="xR8sTuUvW9yZaBcD0eFgHi", realm="api.example.com", method="stripe", intent="charge", request="..."
~~~

## Signed Authorization

A payment method using cryptographic signatures:

**Challenge:**

~~~http
HTTP/1.1 402 Payment Required
Cache-Control: no-store
WWW-Authenticate: Payment id="zL4xCvBnM6kJhGfD8sAaWe",
    realm="api.example.com",
    method="signed",
    intent="charge",
    expires="2025-01-15T12:05:00Z",
    request="eyJhbW91bnQiOiI1MDAwIiwiY3VycmVuY3kiOiJ1c2QiLCJtZXRob2REZXRhaWxzIjp7Im5vbmNlIjoiMHgxMjM0NTY3ODkwIn0sInJlY2lwaWVudCI6IjB4NzQyZDM1Q2M2NjM0QzA1MzI5MjVhM2I4NDRCYzllNzU5NWY4ZkUwMCJ9"
~~~

Decoded `request`:

~~~json
{
  "amount": "5000",
  "currency": "usd",
  "recipient": "0x742d35Cc6634C0532925a3b844Bc9e7595f8fE00",
  "methodDetails": {
    "nonce": "0x1234567890"
  }
}
~~~

**Credential:**

~~~json
{
  "challenge": {
    "id": "zL4xCvBnM6kJhGfD8sAaWe",
    "realm": "api.example.com",
    "method": "signed",
    "intent": "charge",
    "request": "eyJhbW91bnQiOiI1MDAwIiwiY3VycmVuY3kiOiJ1c2QiLCJtZXRob2REZXRhaWxzIjp7Im5vbmNlIjoiMHgxMjM0NTY3ODkwIn0sInJlY2lwaWVudCI6IjB4NzQyZDM1Q2M2NjM0QzA1MzI5MjVhM2I4NDRCYzllNzU5NWY4ZkUwMCJ9",
    "expires": "2025-01-15T12:05:00Z"
  },
  "source": "did:key:z6MkhaXgBZDvotDkL5257faiztiGiC2QtKLGpbnnEGta2doK",
  "payload": {
    "signature": "0x1b2c3d4e5f..."
  }
}
~~~

## Multiple Payment Options

Servers MAY return multiple Payment challenges in a single 402 response,
each with a different payment method or configuration:
{: #req-core-097}

~~~http
HTTP/1.1 402 Payment Required
Cache-Control: no-store
WWW-Authenticate: Payment id="pT7yHnKmQ2wErXsZ5vCbNl", realm="api.example.com", method="invoice", intent="charge", request="..."
WWW-Authenticate: Payment id="mF8uJkLpO3qRtYsA6wDcVb", realm="api.example.com", method="signed", intent="charge", request="..."
~~~

When a server returns multiple challenges, clients SHOULD select one
based on their capabilities and user preferences. Clients MUST send only
one Payment credential in the subsequent request, in the field selected
by that challenge ({{credential-header}}). A selected challenge that
omits `header` uses `Authorization`; a selected challenge that includes
`header` requires the credential in `Payment-Authorization`.
{: #req-core-098}

Servers receiving multiple Payment credentials in a single request
SHOULD reject with 400 (Bad Request).
{: #req-core-099}

## Failed Payment Verification

~~~http
HTTP/1.1 402 Payment Required
Cache-Control: no-store
Content-Type: application/problem+json
WWW-Authenticate: Payment id="aB1cDeF2gHiJ3kLmN4oPqR", realm="api.example.com", method="invoice", intent="charge", request="..."

{
  "type": "https://paymentauth.org/problems/verification-failed",
  "title": "Payment Verification Failed",
  "status": 402,
  "detail": "Invalid payment proof."
}
~~~

The server returns 402 with a fresh challenge, allowing the client to
retry with a new payment credential.

# Acknowledgements

TBD
