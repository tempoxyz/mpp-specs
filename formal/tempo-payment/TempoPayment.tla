---------------------------- MODULE TempoPayment ----------------------------
(***************************************************************************)
(* The payment-effect checks of the Tempo charge method                    *)
(* (draft-tempo-charge-00): amounts, splits, currency and memos. Every     *)
(* request a server can issue is paired with every transaction of up to    *)
(* two transfers a client can send, in either order, and each invariant    *)
(* says what the server's acceptance guarantees. Each invariant names the  *)
(* requirement IDs it checks.                                              *)
(***************************************************************************)
EXTENDS Naturals, Sequences, FiniteSets

CONSTANTS
    Amounts,      \* request amounts, in base units
    SplitAmounts, \* split amounts
    Variant       \* "spec", or a server that breaks one rule

ASSUME Variant \in {"spec", "independent", "no-currency-check", "no-split-bound",
                    "no-split-memo-check", "no-primary-memo-check",
                    "prestandard-as-plain", "client-no-memo"}

\* P is the primary recipient and S another. "cur" is the request's
\* currency. Memos: "attr" is the attribution memo for this Challenge,
\* "foreign" one for another Challenge, "prestandard" an obsolete version 1
\* memo whose last segment matches no Challenge, "m" a memo not in
\* attribution format that a request can set, "none" no memo.
Recipients == {"P", "S"}
Currencies == {"cur", "other"}
MemoValues == {"none", "attr", "foreign", "prestandard", "m"}

\* A memo in attribution format that matches another Challenge. A
\* pre-standard memo is one (req-tempo-charge-046); "prestandard-as-plain"
\* treats it as a memo not in attribution format.
OtherAttribution(m) ==
    m = "foreign" \/ (m = "prestandard" /\ Variant # "prestandard-as-plain")

Transfers == [to: Recipients, amt: SplitAmounts, cur: Currencies, memo: MemoValues]
\* Transactions of up to two transfers, in every order.
Txs == {<<>>} \cup {<<t>> : t \in Transfers} \cup {<<t, u>> : t, u \in Transfers}

\* At most one split here: enough to give it the primary recipient's
\* address, the case that matters.
Splits == {<<>>} \cup {<<s>> : s \in [to: Recipients, amt: SplitAmounts,
                                     memo: {"none", "m"}]}
Requests == [amount: Amounts, splits: Splits, memo: {"none", "m"}]

RECURSIVE SumOver(_, _)
\* The total amount of the transfers at indexes I of tx.
SumOver(tx, I) ==
    IF I = {} THEN 0
    ELSE LET i == CHOOSE i \in I : TRUE IN tx[i].amt + SumOver(tx, I \ {i})

SplitTotal(r) == IF r.splits = <<>> THEN 0 ELSE r.splits[1].amt
Remainder(r) == r.amount - SplitTotal(r)

\* A server issues only requests whose splits sum to less than the amount,
\* each split above zero (req-tempo-charge-008, req-tempo-charge-009,
\* req-tempo-charge-010). "no-split-bound" also issues the rest.
Issuable(r) == Variant = "no-split-bound" \/ SplitTotal(r) < r.amount

CurOk(t) == Variant = "no-currency-check" \/ t.cur = "cur"

\* Indexes of transfers that count toward the primary amount: to the
\* primary recipient, in the request's currency (req-tempo-charge-011),
\* with the expected memo: the request's memo exactly, else the
\* attribution memo for hash, or anything but a foreign attribution memo
\* for pull (req-tempo-charge-047, req-tempo-charge-049,
\* req-tempo-charge-050, req-tempo-charge-057).
PrimaryIdx(r, tx, mode) ==
    {i \in DOMAIN tx :
        /\ tx[i].to = "P" /\ CurOk(tx[i])
        /\ IF r.memo # "none"
           THEN Variant = "no-primary-memo-check" \/ tx[i].memo = r.memo
           ELSE IF mode = "hash" THEN tx[i].memo = "attr"
           ELSE ~OtherAttribution(tx[i].memo)}

\* Indexes of transfers that count toward the split: to its recipient, in
\* the currency, with its memo exactly, else anything but a foreign
\* attribution memo (req-tempo-charge-013, req-tempo-charge-014).
SplitIdx(r, tx) ==
    IF r.splits = <<>> THEN {}
    ELSE {i \in DOMAIN tx :
            /\ tx[i].to = r.splits[1].to /\ CurOk(tx[i])
            /\ IF r.splits[1].memo # "none"
               THEN Variant = "no-split-memo-check" \/ tx[i].memo = r.splits[1].memo
               ELSE ~OtherAttribution(tx[i].memo)}

\* Pull rejects a primary-recipient transfer with a foreign attribution
\* memo when the request sets no memo (req-tempo-charge-050).
ForeignPrimary(r, tx, mode) ==
    /\ mode = "transaction" /\ r.memo = "none"
    /\ \E i \in DOMAIN tx : tx[i].to = "P" /\ OtherAttribution(tx[i].memo)

\* The server accepts when the counted transfers pay the remainder and the
\* split, in any order (req-tempo-charge-012, req-tempo-charge-017,
\* req-tempo-charge-035). A transfer counts toward one of them only;
\* "independent" checks each on its own, the draft's literal wording.
Accept(r, tx, mode) ==
    LET Pi == PrimaryIdx(r, tx, mode)
        Si == SplitIdx(r, tx)
    IN
    /\ ~(mode = "hash" /\ r.memo # "none")
    /\ ~ForeignPrimary(r, tx, mode)
    /\ IF Variant = "independent"
       THEN SumOver(tx, Pi) >= Remainder(r)
            /\ (r.splits = <<>> \/ SumOver(tx, Si) >= SplitTotal(r))
       ELSE \E A \in SUBSET Pi, B \in SUBSET Si :
              /\ A \cap B = {}
              /\ SumOver(tx, A) >= Remainder(r)
              /\ (r.splits = <<>> \/ SumOver(tx, B) >= SplitTotal(r))

VARIABLES req, tx, mode
vars == <<req, tx, mode>>

Init ==
    /\ req \in {r \in Requests : Issuable(r)}
    /\ tx \in Txs
    /\ mode \in {"hash", "transaction"}

Spec == Init /\ [][UNCHANGED vars]_vars

\* What recipient p receives in the request's currency.
Received(p) == SumOver(tx, {i \in DOMAIN tx : tx[i].to = p /\ tx[i].cur = "cur"})
\* What the request owes p.
Owed(p) ==
    (IF p = "P" THEN Remainder(req) ELSE 0)
    + (IF req.splits # <<>> /\ req.splits[1].to = p THEN SplitTotal(req) ELSE 0)

Reverse(s) == [i \in DOMAIN s |-> s[Len(s) + 1 - i]]

\* The transaction an honest client builds: the remainder to the primary
\* recipient with methodDetails.memo, else the Challenge's attribution memo
\* (req-tempo-charge-003, req-tempo-charge-048, req-tempo-charge-052), and
\* each split with its memo (req-tempo-charge-014). "client-no-memo" sends
\* the primary transfer without one.
ClientTx(r) ==
    LET primary == [to |-> "P", amt |-> Remainder(r), cur |-> "cur",
                    memo |-> IF r.memo # "none" THEN r.memo
                             ELSE IF Variant = "client-no-memo" THEN "none"
                             ELSE "attr"]
    IN IF r.splits = <<>> THEN <<primary>>
       ELSE <<primary, [to |-> r.splits[1].to, amt |-> r.splits[1].amt,
                        cur |-> "cur", memo |-> r.splits[1].memo]>>

(***************************************************************************)
(* Invariants                                                              *)
(***************************************************************************)

\* Every recipient gets at least what it's owed, in the request's currency
\* (req-tempo-charge-011, req-tempo-charge-013, req-tempo-charge-014,
\* req-tempo-charge-017, req-tempo-charge-035).
PaidInFull == Accept(req, tx, mode) => \A p \in Recipients : Received(p) >= Owed(p)

\* The primary recipient always receives something (req-tempo-charge-009).
PrimaryPaid == Accept(req, tx, mode) => Received("P") > 0

\* The order of transfers doesn't change the verdict (req-tempo-charge-012).
OrderIrrelevant == Accept(req, tx, mode) = Accept(req, Reverse(tx), mode)

\* A hash Credential pays the primary amount with transfers that carry the
\* Challenge's attribution memo (req-tempo-charge-049, req-tempo-charge-057).
HashCarriesAttribution ==
    (Accept(req, tx, mode) /\ mode = "hash")
        => SumOver(tx, {i \in DOMAIN tx : tx[i].to = "P" /\ tx[i].cur = "cur"
                                          /\ tx[i].memo = "attr"}) >= Remainder(req)

\* Memos the request sets are paid exactly: the primary amount by transfers
\* carrying methodDetails.memo, and the split by transfers carrying its
\* memo (req-tempo-charge-003, req-tempo-charge-014, req-tempo-charge-047,
\* req-tempo-charge-050).
MemosPaid ==
    LET Paid(p, m) == SumOver(tx, {i \in DOMAIN tx : tx[i].to = p /\ tx[i].cur = "cur"
                                                   /\ tx[i].memo = m})
    IN Accept(req, tx, mode) =>
        /\ req.memo # "none" => Paid("P", req.memo) >= Remainder(req)
        /\ (req.splits # <<>> /\ req.splits[1].memo # "none")
               => Paid(req.splits[1].to, req.splits[1].memo) >= SplitTotal(req)

\* A primary-recipient transfer with a pre-standard memo never pays a pull
\* Credential when the request sets no memo (req-tempo-charge-046,
\* req-tempo-charge-050).
NoPrestandardPull ==
    (Accept(req, tx, mode) /\ mode = "transaction" /\ req.memo = "none")
        => \A i \in DOMAIN tx : ~(tx[i].to = "P" /\ tx[i].memo = "prestandard")

\* What an honest client builds is accepted, in every mode the request
\* allows (req-tempo-charge-003, req-tempo-charge-014,
\* req-tempo-charge-048, req-tempo-charge-052).
HonestPaymentAccepted ==
    (mode = "transaction" \/ req.memo = "none") => Accept(req, ClientTx(req), mode)

(***************************************************************************)
(* Witnesses: each must be violated.                                       *)
(***************************************************************************)

\* A split payment is accepted.
NoSplitAccepted == ~(Accept(req, tx, mode) /\ req.splits # <<>>)

\* A split to the primary recipient is accepted.
NoSplitToPrimary ==
    ~(Accept(req, tx, mode) /\ req.splits # <<>> /\ req.splits[1].to = "P")
=============================================================================
