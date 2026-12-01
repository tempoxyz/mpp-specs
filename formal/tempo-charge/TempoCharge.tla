----------------------------- MODULE TempoCharge -----------------------------
(***************************************************************************)
(* Settlement of the Tempo charge method (draft-tempo-charge-00): servers  *)
(* in several realms, each with its own accepted-transfer record, settling *)
(* pull (type="transaction") and push (type="hash") Credentials against    *)
(* one chain that anyone can broadcast to. A transfer is a log; every log  *)
(* pays the full amount to the primary recipient, the worst case for      *)
(* double counting, so amounts and splits are not modelled. Each invariant *)
(* names the requirement IDs it checks.                                    *)
(***************************************************************************)
EXTENDS Naturals, FiniteSets

CONSTANTS
    Realms,      \* servers, one accepted-transfer record each
    Challenges,  \* Challenge ids, across all realms
    Realm,       \* [Challenges -> Realms]
    FixedMemo,   \* [Challenges -> BOOLEAN]: methodDetails.memo is set, to one
                 \* value the server reuses across Challenges
    Push,        \* [Challenges -> BOOLEAN]: supportedModes includes push
    FeePayer,    \* [Challenges -> BOOLEAN]: methodDetails.feePayer is true
    Txs,         \* signed transactions
    LogsOf,      \* [Txs -> SUBSET Logs]: the transfers each transaction emits
    Memo,        \* [Logs -> Challenges \cup {"none", "fixed"}]: a log's memo,
                 \* an attribution memo for a Challenge, none, or the fixed memo
    Variant      \* "spec", or a server that breaks one rule

Logs == UNION {LogsOf[tx] : tx \in Txs}

ASSUME \A c \in Challenges : Realm[c] \in Realms
ASSUME \A l \in Logs : Memo[l] \in Challenges \cup {"none", "fixed"}
ASSUME \A t1, t2 \in Txs : t1 # t2 => LogsOf[t1] \cap LogsOf[t2] = {}
ASSUME Variant \in {"spec", "lax-pull-memo", "no-onchain-check"}

VARIABLES
    onchain,       \* transactions included onchain
    pending,       \* [Realms -> SUBSET (Challenges \X Txs)]: broadcast-pending records
    ownBroadcast,  \* <<c, tx>>: the server's own broadcast for c included tx
    record,        \* [Realms -> SUBSET Logs]: accepted-transfer records
    used,          \* settled Challenges
    expired,       \* expired Challenges
    countedFor,    \* [Logs -> SUBSET Challenges]: what each transfer paid
    settles,       \* [Challenges -> Nat]: settlements per Challenge
    mode           \* [Challenges -> {"none", "hash", "transaction"}]

vars == <<onchain, pending, ownBroadcast, record, used, expired, countedFor,
          settles, mode>>

Init ==
    /\ onchain = {}
    /\ pending = [r \in Realms |-> {}]
    /\ ownBroadcast = {}
    /\ record = [r \in Realms |-> {}]
    /\ used = {}
    /\ expired = {}
    /\ countedFor = [l \in Logs |-> {}]
    /\ settles = [c \in Challenges |-> 0]
    /\ mode = [c \in Challenges |-> "none"]

Accepting(c) == c \notin used /\ c \notin expired

\* The transfers a hash Credential for c counts: those carrying its
\* attribution memo; other transfers in the transaction are ignored
\* (req-tempo-charge-047, req-tempo-charge-049, req-tempo-charge-057).
HashCounts(c, tx) == {l \in LogsOf[tx] : Memo[l] = c}

\* The transfers a transaction Credential for c counts: exactly the fixed
\* memo when the request sets one, else a plain transfer or c's own
\* attribution memo (req-tempo-charge-047, req-tempo-charge-050).
PullCounts(c, tx) ==
    {l \in LogsOf[tx] :
        IF FixedMemo[c] THEN Memo[l] = "fixed"
        ELSE Variant = "lax-pull-memo" \/ Memo[l] \in {"none", c}}

\* A pull transfer carrying an attribution memo for another Challenge is
\* rejected (req-tempo-charge-050).
ForeignMemo(c, tx) ==
    /\ Variant # "lax-pull-memo"
    /\ ~FixedMemo[c]
    /\ \E l \in LogsOf[tx] : Memo[l] \in Challenges \ {c}

\* Whoever holds a signed transaction can broadcast it: the payer, or
\* anyone who saw it pending.
Broadcast(tx) ==
    /\ tx \notin onchain
    /\ onchain' = onchain \cup {tx}
    /\ UNCHANGED <<pending, ownBroadcast, record, used, expired, countedFor,
                   settles, mode>>

\* Before broadcasting, the server checks the transaction isn't onchain and
\* writes its broadcast-pending record (req-tempo-charge-033,
\* req-tempo-charge-054, req-tempo-charge-055).
PullCheck(c, tx) ==
    /\ Accepting(c)
    /\ Variant = "no-onchain-check" \/ tx \notin onchain
    /\ ~ForeignMemo(c, tx)
    /\ PullCounts(c, tx) # {}
    /\ pending' = [pending EXCEPT ![Realm[c]] = @ \cup {<<c, tx>>}]
    /\ UNCHANGED <<onchain, ownBroadcast, record, used, expired, countedFor,
                   settles, mode>>

PullBroadcast(c, tx) ==
    /\ <<c, tx>> \in pending[Realm[c]]
    /\ tx \notin onchain
    /\ onchain' = onchain \cup {tx}
    /\ ownBroadcast' = ownBroadcast \cup {<<c, tx>>}
    /\ UNCHANGED <<pending, record, used, expired, countedFor, settles, mode>>

Count(c, L, m) ==
    /\ record' = [record EXCEPT ![Realm[c]] = @ \cup L]
    /\ countedFor' = [l \in Logs |->
                        IF l \in L THEN countedFor[l] \cup {c} ELSE countedFor[l]]
    /\ used' = used \cup {c}
    /\ settles' = [settles EXCEPT ![c] = @ + 1]
    /\ mode' = [mode EXCEPT ![c] = m]

\* Settle a transaction Credential once its transaction is onchain. The
\* server's own broadcast included it, or its broadcast found the node
\* already knew it and a counted transfer carries c's attribution memo
\* (req-tempo-charge-054, req-tempo-charge-055). Its transfers must not be
\* in the record, and go into it before the Receipt (req-tempo-charge-055,
\* req-tempo-charge-056, req-tempo-charge-059, req-tempo-charge-060).
PullSettle(c, tx) ==
    LET L == PullCounts(c, tx) IN
    /\ <<c, tx>> \in pending[Realm[c]]
    /\ tx \in onchain
    /\ c \notin used
    /\ \/ Variant = "no-onchain-check"
       \/ <<c, tx>> \in ownBroadcast
       \/ \E l \in L : Memo[l] = c
    /\ L \cap record[Realm[c]] = {}
    /\ Count(c, L, "transaction")
    /\ pending' = [pending EXCEPT ![Realm[c]] = @ \ {<<c, tx>>}]
    /\ UNCHANGED <<onchain, ownBroadcast, expired>>

\* Settle a hash Credential: allowed only with push, without feePayer and
\* without a fixed memo (req-tempo-charge-031, req-tempo-charge-032,
\* req-tempo-charge-036, req-tempo-charge-051, req-tempo-charge-053), and
\* only for transfers not already counted (req-tempo-charge-058).
Hash(c, tx) ==
    LET L == HashCounts(c, tx) IN
    /\ Accepting(c)
    /\ Push[c] /\ ~FeePayer[c] /\ ~FixedMemo[c]
    /\ tx \in onchain
    /\ L # {}
    /\ L \cap record[Realm[c]] = {}
    /\ Count(c, L, "hash")
    /\ UNCHANGED <<onchain, pending, ownBroadcast, expired>>

Expire(c) ==
    /\ c \notin expired
    /\ expired' = expired \cup {c}
    /\ UNCHANGED <<onchain, pending, ownBroadcast, record, used, countedFor,
                   settles, mode>>

\* Challenges at realm r that transfer l could still pay.
Payable(r, l) ==
    {c \in Challenges :
        /\ Realm[c] = r
        /\ Accepting(c)
        /\ Memo[l] \in {"none", c} \/ (FixedMemo[c] /\ Memo[l] = "fixed")}

\* A record entry may go once no Challenge it could pay is still accepted
\* (req-tempo-charge-061).
Evict(r, l) ==
    /\ l \in record[r]
    /\ Payable(r, l) = {}
    /\ record' = [record EXCEPT ![r] = @ \ {l}]
    /\ UNCHANGED <<onchain, pending, ownBroadcast, used, expired, countedFor,
                   settles, mode>>

Next ==
    \/ \E tx \in Txs : Broadcast(tx)
    \/ \E c \in Challenges, tx \in Txs :
         PullCheck(c, tx) \/ PullBroadcast(c, tx) \/ PullSettle(c, tx) \/ Hash(c, tx)
    \/ \E c \in Challenges : Expire(c)
    \/ \E r \in Realms, l \in Logs : Evict(r, l)

Spec == Init /\ [][Next]_vars

TypeOK ==
    /\ onchain \subseteq Txs
    /\ \A r \in Realms : pending[r] \subseteq Challenges \X Txs
    /\ \A r \in Realms : record[r] \subseteq Logs
    /\ used \subseteq Challenges
    /\ \A l \in Logs : countedFor[l] \subseteq Challenges

(***************************************************************************)
(* Invariants                                                              *)
(***************************************************************************)

\* No transfer pays twice, in either mode or across realms
\* (req-tempo-charge-050, req-tempo-charge-054, req-tempo-charge-058,
\* req-tempo-charge-059, req-tempo-charge-060).
NoTransferPaysTwice == \A l \in Logs : Cardinality(countedFor[l]) <= 1

\* Each Challenge settles once (req-intent-charge-013).
OneSettlementPerChallenge == \A c \in Challenges : settles[c] <= 1

\* Hash Credentials settle only Challenges that allow push
\* (req-tempo-charge-031, req-tempo-charge-032, req-tempo-charge-036,
\* req-tempo-charge-051, req-tempo-charge-053).
HashOnlyWhenAllowed ==
    \A c \in Challenges :
        mode[c] = "hash" => Push[c] /\ ~FeePayer[c] /\ ~FixedMemo[c]

\* A counted transfer carries the memo its mode requires
\* (req-tempo-charge-047, req-tempo-charge-049, req-tempo-charge-050,
\* req-tempo-charge-057).
CountedCarriesExpectedMemo ==
    \A l \in Logs : \A c \in countedFor[l] :
        IF FixedMemo[c] THEN Memo[l] = "fixed"
        ELSE IF mode[c] = "hash" THEN Memo[l] = c
        ELSE Memo[l] \in {"none", c}

\* A counted transfer stays in its realm's record while a Challenge it
\* could pay is accepted (req-tempo-charge-056, req-tempo-charge-061).
RecordedWhilePayable ==
    \A l \in Logs : \A c \in countedFor[l] :
        Payable(Realm[c], l) # {} => l \in record[Realm[c]]

(***************************************************************************)
(* Witnesses: each must be violated.                                       *)
(***************************************************************************)

\* A hash Credential settles.
NoHashSettles == \A c \in Challenges : mode[c] # "hash"

\* One batched transaction pays two Challenges (req-tempo-charge-060).
NoBatchPaysTwo ==
    \A tx \in Txs :
        Cardinality(UNION {countedFor[l] : l \in LogsOf[tx]}) <= 1

\* A retry settles a transaction the server's own broadcast already put
\* onchain (req-tempo-charge-055): PullSettle runs with tx onchain, which a
\* pending record written before the broadcast allows.
NoSettleAfterOwnBroadcast ==
    \A c \in Challenges : \A tx \in Txs :
        ~(<<c, tx>> \in ownBroadcast /\ mode[c] = "transaction")
=============================================================================
