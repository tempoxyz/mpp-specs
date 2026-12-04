----------------------------- MODULE TempoClient -----------------------------
(***************************************************************************)
(* The client's checks before it signs a Tempo charge                      *)
(* (draft-tempo-charge-00), against a server that can put anything in a    *)
(* request. The payer expects to pay recipient P in currency cur, up to a  *)
(* budget, with splits only to recipients it expects. Each invariant names *)
(* the requirement IDs it checks.                                          *)
(***************************************************************************)
EXTENDS Naturals

CONSTANTS
    Budget,   \* the most the payer means to pay
    Variant   \* "spec", or a client that breaks one rule

ASSUME Budget \in Nat
ASSUME Variant \in {"spec", "no-currency-check", "no-recipient-check",
                    "no-split-sum-check", "hide-splits"}

\* P is the payee the payer expects, S a split recipient it expects, and X
\* an attacker's address.
Recipients == {"P", "S", "X"}
Expected == {"P"}
ExpectedSplits == {"S"}

Splits == {<<>>} \cup {<<s>> : s \in [to: Recipients, amt: 1..3]}
\* Every request a malicious server can send.
Requests == [amount: 1..4, currency: {"cur", "other"}, recipient: Recipients,
             splits: Splits]

SplitTotal(r) == IF r.splits = <<>> THEN 0 ELSE r.splits[1].amt

\* What the approval step shows the payer: each split recipient and amount
\* (req-tempo-charge-040). "hide-splits" shows only the payee and total.
Shown(r) ==
    IF Variant = "hide-splits" THEN {r.recipient}
    ELSE {r.recipient} \cup (IF r.splits = <<>> THEN {} ELSE {r.splits[1].to})

\* The client signs only after checking the request: the amount within
\* budget, the expected currency and recipient, splits summing to less than
\* the amount, and every split recipient expected (req-tempo-charge-009,
\* req-tempo-charge-039, req-tempo-charge-040).
Signs(r) ==
    /\ r.amount <= Budget
    /\ Variant = "no-currency-check" \/ r.currency = "cur"
    /\ Variant = "no-recipient-check" \/ r.recipient \in Expected
    /\ Variant = "no-split-sum-check" \/ SplitTotal(r) < r.amount
    /\ \A p \in Shown(r) \ {r.recipient} : p \in Expected \cup ExpectedSplits

VARIABLE req
Init == req \in Requests
Spec == Init /\ [][UNCHANGED req]_req

(***************************************************************************)
(* Invariants                                                              *)
(***************************************************************************)

\* A signed payment goes only where and in the currency the payer expects,
\* within budget, with the payee left something (req-tempo-charge-009,
\* req-tempo-charge-039, req-tempo-charge-040).
SignsOnlyExpected ==
    Signs(req) =>
        /\ req.amount <= Budget
        /\ req.currency = "cur"
        /\ req.recipient \in Expected
        /\ req.splits # <<>> => req.splits[1].to \in Expected \cup ExpectedSplits
        /\ req.amount - SplitTotal(req) > 0

(***************************************************************************)
(* Witnesses: each must be violated.                                       *)
(***************************************************************************)

\* A payment with a split is signed.
NoSplitSigned == ~(Signs(req) /\ req.splits # <<>>)
=============================================================================
