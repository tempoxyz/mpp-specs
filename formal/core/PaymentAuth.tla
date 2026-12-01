----------------------------- MODULE PaymentAuth -----------------------------
(***************************************************************************)
(* The Payment HTTP authentication scheme (draft-httpauth-payment-01) and  *)
(* the charge intent (draft-payment-intent-charge-00), as one server that   *)
(* issues Challenges and answers any request a client can build, honest or *)
(* not. Payment methods are abstract: a proof either pays a Challenge's    *)
(* terms or it doesn't (Pays). Each invariant names the requirement IDs it *)
(* checks; specs/requirements.lock lists them.                             *)
(***************************************************************************)
EXTENDS Naturals, FiniteSets

CONSTANTS
    Ids,      \* Challenge ids the server can issue
    Terms,    \* terms a Challenge binds: realm, method, intent, request, digest, opaque
    Proofs,   \* payment proofs a client can present
    Pays,     \* <<p, t>> \in Pays when proof p pays terms t
    MaxTime,  \* the clock runs from 0 to MaxTime
    Variant   \* "spec", or a server that breaks one rule (see Handle)

ASSUME Pays \subseteq Proofs \X Terms
ASSUME MaxTime \in Nat
ASSUME Variant \in {"spec", "split-verify", "late-auth"}

\* The two fields a Credential can arrive in (req-core-036, req-core-037).
Fields == {"Authorization", "Payment-Authorization"}

\* Any request a client can send: the Challenge it answers and the
\* parameters it echoes, the field it uses, its proof, whether its other
\* authentication is valid, whether the resource still exists, and whether
\* it carries the Idempotency-Key of an earlier request.
Requests == [id: Ids, terms: Terms, field: Fields, proof: Proofs,
             auth: BOOLEAN, exists: BOOLEAN, key: BOOLEAN]

VARIABLES
    issued,      \* [Ids -> BOOLEAN]: the server issued this Challenge
    bTerms,      \* [Ids -> Terms]: the terms the id is bound to
    bField,      \* [Ids -> Fields]: the field the Challenge selects
    bExpires,    \* [Ids -> 0..MaxTime]: the Challenge's expires
    now,         \* the clock
    usedIds,     \* Challenge ids consumed by a settlement
    usedProofs,  \* proofs consumed by a settlement
    settled,     \* the settlements, as records of what the server accepted
    idCount,     \* [Ids -> Nat]: settlements per Challenge
    proofCount,  \* [Proofs -> Nat]: settlements per proof
    deliveries,  \* [Ids -> Nat]: times the paid operation ran
    succeeded,   \* <<id, proof>> of Credentials answered 200 after settling
    refused,     \* <<id, proof>> of Credentials answered 401
    recovered,   \* <<id, proof>> that settled after a 401
    verified,    \* requests that passed verification ("split-verify" only)
    last         \* the last response: status, receipt, consumed

vars == <<issued, bTerms, bField, bExpires, now, usedIds, usedProofs, settled,
          idCount, proofCount, deliveries, succeeded, refused, recovered, verified, last>>
payment == <<usedIds, usedProofs, settled, idCount, proofCount, deliveries,
             succeeded, recovered>>
challenges == <<issued, bTerms, bField, bExpires>>

Init ==
    /\ issued = [i \in Ids |-> FALSE]
    /\ bTerms = [i \in Ids |-> CHOOSE t \in Terms : TRUE]
    /\ bField = [i \in Ids |-> "Authorization"]
    /\ bExpires = [i \in Ids |-> 0]
    /\ now = 0
    /\ usedIds = {}
    /\ usedProofs = {}
    /\ settled = {}
    /\ idCount = [i \in Ids |-> 0]
    /\ proofCount = [p \in Proofs |-> 0]
    /\ deliveries = [i \in Ids |-> 0]
    /\ succeeded = {}
    /\ refused = {}
    /\ recovered = {}
    /\ verified = {}
    /\ last = [status |-> 0, receipt |-> FALSE, consumed |-> FALSE]

\* The echoed parameters match the binding and arrive in the selected field
\* (req-core-018, req-core-029, req-core-030, req-core-038).
Bound(r) == issued[r.id] /\ r.terms = bTerms[r.id] /\ r.field = bField[r.id]
\* Not expired (req-core-024).
Live(r) == Bound(r) /\ now <= bExpires[r.id]
\* Neither the Challenge nor the proof was used (req-core-074,
\* req-intent-charge-009, req-intent-charge-013).
Fresh(r) == r.id \notin usedIds /\ r.proof \notin usedProofs
\* The proof pays the bound terms (req-intent-charge-010).
Paid(r) == <<r.proof, r.terms>> \in Pays
\* A retry of a request that already succeeded (req-core-076).
Replay(r) == r.key /\ <<r.id, r.proof>> \in succeeded

Answer(status, receipt, consumed) ==
    last' = [status |-> status, receipt |-> receipt, consumed |-> consumed]

\* Consume the Challenge and the proof, settle, and run the operation.
Settle(r, deliver) ==
    /\ usedIds' = usedIds \cup {r.id}
    /\ usedProofs' = usedProofs \cup {r.proof}
    /\ settled' = settled \cup {[id |-> r.id, proof |-> r.proof,
                                 terms |-> r.terms, field |-> r.field,
                                 auth |-> r.auth, at |-> now]}
    /\ idCount' = [idCount EXCEPT ![r.id] = @ + 1]
    /\ proofCount' = [proofCount EXCEPT ![r.proof] = @ + 1]
    /\ deliveries' = [deliveries EXCEPT ![r.id] = @ + (IF deliver THEN 1 ELSE 0)]
    /\ succeeded' = IF deliver THEN succeeded \cup {<<r.id, r.proof>>}
                    ELSE succeeded
    /\ recovered' = IF <<r.id, r.proof>> \in refused
                    THEN recovered \cup {<<r.id, r.proof>>} ELSE recovered

\* Issuing a Challenge records it and changes nothing else (req-core-075).
Issue(i) ==
    /\ ~issued[i]
    /\ \E t \in Terms, f \in Fields, e \in now..MaxTime :
         /\ issued' = [issued EXCEPT ![i] = TRUE]
         /\ bTerms' = [bTerms EXCEPT ![i] = t]
         /\ bField' = [bField EXCEPT ![i] = f]
         /\ bExpires' = [bExpires EXCEPT ![i] = e]
    /\ UNCHANGED <<now, refused, verified, last>>
    /\ UNCHANGED payment

Tick ==
    /\ now < MaxTime
    /\ now' = now + 1
    /\ UNCHANGED <<challenges, payment, refused, verified, last>>

\* The server's answer to one request, checked in the order the drafts
\* give: other authentication first (req-core-012), then the Challenge and
\* its binding, then the proof, then the resource (req-core-101).
HandleSpec(r) ==
    IF ~r.auth
    THEN /\ refused' = refused \cup {<<r.id, r.proof>>}
         /\ Answer(401, FALSE, FALSE)
         /\ UNCHANGED payment
    ELSE IF ~Live(r)
    THEN Answer(402, FALSE, FALSE) /\ UNCHANGED <<payment, refused>>
    ELSE IF Replay(r)
    THEN Answer(200, TRUE, FALSE) /\ UNCHANGED <<payment, refused>>
    ELSE IF ~Fresh(r) \/ ~Paid(r)
    THEN Answer(402, FALSE, FALSE) /\ UNCHANGED <<payment, refused>>
    ELSE IF ~r.exists
    THEN Answer(404, FALSE, FALSE) /\ UNCHANGED <<payment, refused>>
    ELSE Settle(r, TRUE) /\ Answer(200, TRUE, TRUE) /\ UNCHANGED refused

\* A server that checks other authentication only after it settled,
\* breaking req-core-012.
HandleLateAuth(r) ==
    IF Live(r) /\ ~Replay(r) /\ Fresh(r) /\ Paid(r) /\ r.exists
    THEN IF r.auth
         THEN Settle(r, TRUE) /\ Answer(200, TRUE, TRUE) /\ UNCHANGED refused
         ELSE /\ Settle(r, FALSE)
              /\ refused' = refused \cup {<<r.id, r.proof>>}
              /\ Answer(401, FALSE, TRUE)
    ELSE HandleSpec(r)

Handle(r) ==
    /\ Variant \in {"spec", "late-auth"}
    /\ IF Variant = "spec" THEN HandleSpec(r) ELSE HandleLateAuth(r)
    /\ UNCHANGED <<challenges, now, verified>>

\* A server that verifies and settles in two steps without holding the
\* Credential in between, breaking req-core-077 and req-core-078.
Verify(r) ==
    /\ Variant = "split-verify"
    /\ r.auth /\ Live(r) /\ ~Replay(r) /\ Fresh(r) /\ Paid(r) /\ r.exists
    /\ verified' = verified \cup {r}
    /\ UNCHANGED <<challenges, now, payment, refused, last>>

Commit(r) ==
    /\ r \in verified
    /\ verified' = verified \ {r}
    /\ Settle(r, TRUE)
    /\ Answer(200, TRUE, TRUE)
    /\ UNCHANGED <<challenges, now, refused>>

Next ==
    \/ \E i \in Ids : Issue(i)
    \/ Tick
    \/ \E r \in Requests : Handle(r) \/ Verify(r)
    \/ \E r \in verified : Commit(r)

Spec == Init /\ [][Next]_vars

TypeOK ==
    /\ issued \in [Ids -> BOOLEAN]
    /\ bTerms \in [Ids -> Terms]
    /\ bField \in [Ids -> Fields]
    /\ bExpires \in [Ids -> 0..MaxTime]
    /\ now \in 0..MaxTime
    /\ usedIds \subseteq Ids
    /\ usedProofs \subseteq Proofs
    /\ succeeded \subseteq Ids \X Proofs
    /\ refused \subseteq Ids \X Proofs
    /\ verified \subseteq Requests

(***************************************************************************)
(* Invariants                                                              *)
(***************************************************************************)

\* A Challenge and a proof each settle at most once, even under concurrent
\* requests (req-core-074, req-core-077, req-intent-charge-009,
\* req-intent-charge-013).
SingleUse ==
    /\ \A i \in Ids : idCount[i] <= 1
    /\ \A p \in Proofs : proofCount[p] <= 1

\* Every settlement pays the terms its id is bound to, arrived in the field
\* its Challenge selected, before the Challenge expired (req-core-024,
\* req-core-029, req-core-030, req-core-038, req-intent-charge-010).
SettledAsBound ==
    \A s \in settled :
        /\ <<s.proof, s.terms>> \in Pays
        /\ s.terms = bTerms[s.id]
        /\ s.field = bField[s.id]
        /\ s.at <= bExpires[s.id]

\* No payment settles for a request whose other authentication failed
\* (req-core-012).
SettledAuthenticated == \A s \in settled : s.auth

\* The operation runs once for each settlement and never without one
\* (req-core-075, req-core-077, req-intent-charge-001, req-intent-charge-002).
NoUnpaidEffects == \A i \in Ids : deliveries[i] = idCount[i]

\* A Payment-Receipt only on a 200 (req-core-043, req-core-044).
ReceiptOnlyOnSuccess == last.receipt => last.status = 200

\* A 401 or a 404 consumes nothing, so the client can retry with the same
\* Credential (req-core-012, req-core-015, req-core-101).
RefusalConsumesNothing == last.status \in {401, 404} => ~last.consumed

(***************************************************************************)
(* Witnesses: each must be violated, which shows that the behavior it     *)
(* denies is reachable, so the invariants above don't hold vacuously.     *)
(***************************************************************************)

\* A payment settles.
NeverSettles == \A i \in Ids : idCount[i] = 0

\* A Credential refused with 401 settles on a later retry (req-core-015).
NoRetryAfter401 == recovered = {}

\* A retry answered with the stored 200, without settling again
\* (req-core-076).
NoIdempotentReplay == ~(last.status = 200 /\ ~last.consumed)
=============================================================================
