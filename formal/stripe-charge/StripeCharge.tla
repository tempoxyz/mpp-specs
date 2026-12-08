---------------------------- MODULE StripeCharge ----------------------------
(***************************************************************************)
(* Settlement of the Stripe charge method (draft-stripe-charge-00): one    *)
(* server, Stripe's PaymentIntents API with idempotency keys and          *)
(* single-use Shared Payment Tokens (SPTs), and clients that retry after a *)
(* lost response. The server can crash after Stripe charged and before it *)
(* answered. Each invariant names the requirement IDs it checks.          *)
(***************************************************************************)
EXTENDS Naturals, FiniteSets

CONSTANTS
    Challenges,    \* Challenge ids
    Spts,          \* Shared Payment Tokens
    Accounts,      \* Stripe Connect accounts
    Authorized,    \* the connected accounts the server may route to
    ConfigDest,    \* [Challenges -> Authorized]: routing from server config
    Amount,        \* [Challenges -> Nat]: the PaymentIntent amount
    ConfigFee,     \* [Challenges -> Nat]: application_fee_amount from config
    ConfigTransfer, \* [Challenges -> transfer_data from config]:
                   \* [present, amount, dest |-> an account or "none"]
    RetryNewSpt,   \* a client may retry a Challenge with a new SPT
    Variant        \* "spec", or a server that breaks one rule

ASSUME Authorized \subseteq Accounts
ASSUME \A c \in Challenges : ConfigDest[c] \in Authorized
ASSUME RetryNewSpt \in BOOLEAN
ASSUME Variant \in {"spec", "no-idempotency-key", "client-routing",
                    "no-fee-check", "no-transfer-amount-check",
                    "no-destination-check"}

\* The server validates its Connect parameters before it creates the
\* PaymentIntent: application_fee_amount and transfer_data[amount] no more
\* than the amount, and transfer_data[destination] present and an account
\* the server may use for this Challenge's merchant (req-stripe-charge-015, req-stripe-charge-016,
\* req-stripe-charge-017, req-stripe-charge-018, req-stripe-charge-019).
ConnectValid(c) ==
    /\ Variant = "no-fee-check" \/ ConfigFee[c] <= Amount[c]
    /\ \/ ~ConfigTransfer[c].present
       \/ /\ Variant = "no-destination-check"
             \/ /\ ConfigTransfer[c].dest \in Authorized
                /\ ConfigTransfer[c].dest = ConfigDest[c]
          /\ Variant = "no-transfer-amount-check"
             \/ ConfigTransfer[c].amount <= Amount[c]

VARIABLES
    used,      \* Challenges the server settled
    expired,   \* expired Challenges
    tried,     \* <<c, spt>> the client has sent
    pis,       \* PaymentIntents Stripe created
    sptUsed,   \* SPTs Stripe consumed
    stored,    \* <<c, spt>> answered 200, for a retry's stored response
    crashed,   \* <<c, spt>> whose call the server crashed in
    last       \* the last response the client received

vars == <<used, expired, tried, pis, sptUsed, stored, crashed, last>>

None == [status |-> 0, receipt |-> FALSE, c |-> "none", spt |-> "none"]

Init ==
    /\ used = {}
    /\ expired = {}
    /\ tried = {}
    /\ pis = {}
    /\ sptUsed = {}
    /\ stored = {}
    /\ crashed = {}
    /\ last = None

\* The idempotency key: derived from the Challenge id and the SPT
\* (req-stripe-charge-008), or a new one per call.
Key(c, spt) ==
    IF Variant = "no-idempotency-key" THEN <<c, spt, Cardinality(pis)>>
    ELSE <<c, spt>>

Charged(c, spt) ==
    \E pi \in pis : pi.c = c /\ pi.spt = spt /\ pi.status = "succeeded"

Answer(status, receipt, c, spt) ==
    last' = [status |-> status, receipt |-> receipt, c |-> c, spt |-> spt]

\* A client sends a Credential for c. A retry reuses the first SPT unless
\* RetryNewSpt.
Send(c, spt, dest, crash) ==
    /\ RetryNewSpt \/ \A s \in Spts : <<c, s>> \in tried => s = spt
    /\ tried' = tried \cup {<<c, spt>>}
    /\ IF <<c, spt>> \in stored
       \* A retry of a request that succeeded gets the stored response
       \* (req-core-076).
       THEN /\ Answer(200, TRUE, c, spt)
            /\ UNCHANGED <<used, pis, sptUsed, stored, crashed>>
       \* The Challenge's id and expiry are checked before the SPT is used
       \* (req-stripe-charge-003, req-stripe-charge-004, req-stripe-charge-005).
       ELSE IF c \in used \/ c \in expired \/ ~ConnectValid(c)
       THEN /\ Answer(402, FALSE, c, spt)
            /\ UNCHANGED <<used, pis, sptUsed, stored, crashed>>
       ELSE
         LET k == Key(c, spt)
             old == {pi \in pis : pi.key = k}
         IN
         \E outcome \in {"succeeded", "declined"} :
           LET new == [key |-> k, c |-> c, spt |-> spt, status |-> outcome,
                       dest |-> IF Variant = "client-routing" THEN dest
                                ELSE ConfigDest[c],
                       fee |-> ConfigFee[c], transfer |-> ConfigTransfer[c]]
               \* Stripe returns the PaymentIntent an idempotency key already
               \* created, refuses a used SPT, or creates a PaymentIntent with
               \* confirm: true (req-stripe-charge-006, req-stripe-charge-013).
               result == IF old # {} THEN CHOOSE pi \in old : TRUE
                         ELSE IF spt \in sptUsed
                         THEN [new EXCEPT !.status = "refused"]
                         ELSE new
           IN
           /\ pis' = IF old = {} /\ spt \notin sptUsed THEN pis \cup {new} ELSE pis
           /\ sptUsed' = IF old = {} THEN sptUsed \cup {spt} ELSE sptUsed
           /\ IF crash
              \* The server crashed before it answered.
              THEN /\ crashed' = crashed \cup {<<c, spt>>}
                   /\ UNCHANGED <<used, stored, last>>
              \* 200 with a Receipt only for a succeeded PaymentIntent
              \* (req-stripe-charge-007, req-stripe-charge-012).
              ELSE IF result.status = "succeeded"
              THEN /\ used' = used \cup {c}
                   /\ stored' = stored \cup {<<c, spt>>}
                   /\ Answer(200, TRUE, c, spt)
                   /\ UNCHANGED crashed
              ELSE /\ Answer(402, FALSE, c, spt)
                   /\ UNCHANGED <<used, stored, crashed>>
    /\ UNCHANGED expired

Expire(c) ==
    /\ c \notin expired
    /\ expired' = expired \cup {c}
    /\ UNCHANGED <<used, tried, pis, sptUsed, stored, crashed, last>>

Next ==
    \/ \E c \in Challenges, spt \in Spts, dest \in Accounts, crash \in BOOLEAN :
         Send(c, spt, dest, crash)
    \/ \E c \in Challenges : Expire(c)

Spec == Init /\ [][Next]_vars

\* The same model without expiry, for the properties that a crash
\* followed by expiry breaks (see ChargedNotRefused).
NoExpiryNext ==
    \E c \in Challenges, spt \in Spts, dest \in Accounts, crash \in BOOLEAN :
        Send(c, spt, dest, crash)
NoExpirySpec == Init /\ [][NoExpiryNext]_vars

TypeOK ==
    /\ used \subseteq Challenges
    /\ expired \subseteq Challenges
    /\ tried \subseteq Challenges \X Spts
    /\ sptUsed \subseteq Spts
    /\ stored \subseteq Challenges \X Spts

(***************************************************************************)
(* Invariants                                                              *)
(***************************************************************************)

\* A payer is charged at most once per Challenge (req-stripe-charge-008,
\* req-stripe-charge-013, req-intent-charge-013).
OneChargePerChallenge ==
    \A c \in Challenges :
        Cardinality({pi \in pis : pi.c = c /\ pi.status = "succeeded"}) <= 1

\* A Receipt only for a Credential whose PaymentIntent succeeded
\* (req-stripe-charge-007, req-stripe-charge-012).
ReceiptOnlyWhenCharged ==
    last.receipt => last.status = 200 /\ Charged(last.c, last.spt)

\* Each PaymentIntent routes to the account the server configured for its
\* Challenge, never to one the client names (req-stripe-charge-011,
\* req-stripe-charge-016, req-stripe-charge-021).
RoutingFromServer ==
    \A pi \in pis : pi.dest = ConfigDest[pi.c] /\ pi.dest \in Authorized

\* Every PaymentIntent's Connect parameters are within bounds
\* (req-stripe-charge-015, req-stripe-charge-016, req-stripe-charge-017,
\* req-stripe-charge-018, req-stripe-charge-019).
ConnectParamsValid ==
    \A pi \in pis :
        /\ pi.fee <= Amount[pi.c]
        /\ \/ ~pi.transfer.present
           \/ /\ pi.transfer.dest \in Authorized
              /\ pi.transfer.dest = ConfigDest[pi.c]
              /\ pi.transfer.amount <= Amount[pi.c]

\* A payer who was charged is never refused for that Credential
\* (req-stripe-charge-008, req-core-076).
ChargedNotRefused ==
    ~(last.status = 402 /\ Charged(last.c, last.spt))

(***************************************************************************)
(* Witnesses: each must be violated.                                       *)
(***************************************************************************)

\* A Credential settles.
NeverSettles == used = {}

\* A PaymentIntent with a platform fee and a transfer succeeds.
NoConnectCharge ==
    ~\E pi \in pis : pi.status = "succeeded" /\ pi.fee > 0 /\ pi.transfer.present

\* A retry after a crash settles: Stripe returns the PaymentIntent the
\* first call created, and the payer is charged once.
NoRecoveryAfterCrash == crashed \cap stored = {}
=============================================================================
