----------------------------- MODULE TempoCharge -----------------------------
(***************************************************************************)
(* Settlement of the Tempo charge method (draft-tempo-charge-00): servers  *)
(* (realms, or instances of one server) that each keep their own           *)
(* accepted-transfer record, settling pull (type="transaction") and push   *)
(* (type="hash") Credentials against one chain that anyone can broadcast   *)
(* to. A transfer is a log that pays one recipient the full amount, so     *)
(* amounts and splits are not modelled. Each invariant names the           *)
(* requirement IDs it checks.                                              *)
(***************************************************************************)
EXTENDS Naturals, FiniteSets

CONSTANTS
    Realms,      \* servers, one accepted-transfer record each
    Challenges,  \* Challenge ids, across all realms
    Realm,       \* [Challenges -> Realms]
    Recipients,  \* payment recipients
    Recipient,   \* [Challenges -> Recipients]: the request's recipient
    FixedMemo,   \* [Challenges -> Memos]: methodDetails.memo, or "none"
    Push,        \* [Challenges -> BOOLEAN]: supportedModes includes push
    FeePayer,    \* [Challenges -> BOOLEAN]: methodDetails.feePayer is true
    Txs,         \* signed transactions
    LogsOf,      \* [Txs -> SUBSET Logs]: the transfers each transaction emits
    PaysTo,      \* [Logs -> Recipients]
    Memo,        \* [Logs -> Memos]: a transfer's memo
    Variant      \* "spec", or a server that breaks one rule

\* Memo values: c stands for the attribution memo of Challenge c, "none" for
\* no memo, and "route" for a memo not in attribution format that a server
\* reuses across a route's Challenges.
Memos == Challenges \cup {"none", "route"}
Logs == UNION {LogsOf[tx] : tx \in Txs}

ASSUME \A c \in Challenges :
    Realm[c] \in Realms /\ Recipient[c] \in Recipients /\ FixedMemo[c] \in Memos
ASSUME \A l \in Logs : PaysTo[l] \in Recipients /\ Memo[l] \in Memos
ASSUME \A t1, t2 \in Txs : t1 # t2 => LogsOf[t1] \cap LogsOf[t2] = {}
ASSUME Variant \in {"spec", "lax-pull-memo"}

VARIABLES
    onchain,     \* transactions included onchain
    pending,     \* [Realms -> SUBSET (Challenges \X Txs)]: broadcast-pending records
    submitted,   \* <<c, tx>>: the server sent tx to a node for c
    late,        \* <<c, tx>>: that send happened after tx was onchain
    record,      \* [Realms -> SUBSET Logs]: accepted-transfer records
    used,        \* settled Challenges
    expired,     \* expired Challenges
    countedFor,  \* [Logs -> SUBSET Challenges]: what each transfer paid
    settles,     \* [Challenges -> Nat]: settlements per Challenge
    mode         \* [Challenges -> {"none", "hash", "transaction"}]

vars == <<onchain, pending, submitted, late, record, used, expired,
          countedFor, settles, mode>>

Init ==
    /\ onchain = {}
    /\ pending = [r \in Realms |-> {}]
    /\ submitted = {}
    /\ late = {}
    /\ record = [r \in Realms |-> {}]
    /\ used = {}
    /\ expired = {}
    /\ countedFor = [l \in Logs |-> {}]
    /\ settles = [c \in Challenges |-> 0]
    /\ mode = [c \in Challenges |-> "none"]

HasFixedMemo(c) == FixedMemo[c] # "none"
Accepting(c) == c \notin used /\ c \notin expired

\* Transfer l can pay c: it pays c's recipient and carries the memo the
\* request sets exactly, or else no memo or c's attribution memo
\* (req-tempo-charge-047, req-tempo-charge-050).
CouldCount(c, l) ==
    /\ PaysTo[l] = Recipient[c]
    /\ IF HasFixedMemo(c) THEN Memo[l] = FixedMemo[c]
       ELSE Memo[l] \in {"none", c}

\* The transfers a hash Credential for c counts: those to its recipient
\* with its attribution memo; others in the transaction are ignored
\* (req-tempo-charge-049, req-tempo-charge-057).
HashCounts(c, tx) ==
    {l \in LogsOf[tx] : PaysTo[l] = Recipient[c] /\ Memo[l] = c}

\* The transfers a transaction Credential for c counts. "lax-pull-memo"
\* also counts a transfer with another Challenge's attribution memo,
\* breaking req-tempo-charge-050.
PullCounts(c, tx) ==
    {l \in LogsOf[tx] :
        \/ CouldCount(c, l)
        \/ /\ Variant = "lax-pull-memo" /\ ~HasFixedMemo(c)
           /\ PaysTo[l] = Recipient[c]}

\* A pull transfer to c's recipient with another Challenge's attribution
\* memo is rejected (req-tempo-charge-050).
ForeignMemo(c, tx) ==
    /\ Variant = "spec"
    /\ ~HasFixedMemo(c)
    /\ \E l \in LogsOf[tx] :
         PaysTo[l] = Recipient[c] /\ Memo[l] \in Challenges \ {c}

\* Whoever holds a signed transaction can get it included: the payer, a
\* server that submitted it, or anyone who saw it pending.
Include(tx) ==
    /\ tx \notin onchain
    /\ onchain' = onchain \cup {tx}
    /\ UNCHANGED <<pending, submitted, late, record, used, expired,
                   countedFor, settles, mode>>

\* Before broadcasting, the server checks the transaction isn't onchain and
\* writes its broadcast-pending record (req-tempo-charge-033,
\* req-tempo-charge-054, req-tempo-charge-055).
PullCheck(c, tx) ==
    /\ Accepting(c)
    /\ tx \notin onchain
    /\ ~ForeignMemo(c, tx)
    /\ PullCounts(c, tx) # {}
    /\ pending' = [pending EXCEPT ![Realm[c]] = @ \cup {<<c, tx>>}]
    /\ UNCHANGED <<onchain, submitted, late, record, used, expired,
                   countedFor, settles, mode>>

\* The server sends the transaction to a node. Several servers can send one
\* pending transaction, each to its own node. A send after inclusion may
\* come back "already known", or not come back: the server can't tell it
\* from a lost response to its own successful send, so it keeps its
\* pending record (req-tempo-charge-055).
Submit(c, tx) ==
    /\ <<c, tx>> \in pending[Realm[c]]
    /\ <<c, tx>> \notin submitted
    /\ submitted' = submitted \cup {<<c, tx>>}
    /\ late' = IF tx \in onchain THEN late \cup {<<c, tx>>} ELSE late
    /\ UNCHANGED <<onchain, pending, record, used, expired, countedFor,
                   settles, mode>>

Count(c, L, m) ==
    /\ record' = [record EXCEPT ![Realm[c]] = @ \cup L]
    /\ countedFor' = [l \in Logs |->
                        IF l \in L THEN countedFor[l] \cup {c} ELSE countedFor[l]]
    /\ used' = used \cup {c}
    /\ settles' = [settles EXCEPT ![c] = @ + 1]
    /\ mode' = [mode EXCEPT ![c] = m]

\* Settle a transaction Credential whose transaction is onchain, on the
\* server's own pending record for it (req-tempo-charge-055). Its transfers
\* must not be in the record, and go into it before the Receipt, which only
\* a settlement returns (req-tempo-charge-038, req-tempo-charge-056, req-tempo-charge-059, req-tempo-charge-060).
PullSettle(c, tx) ==
    LET L == PullCounts(c, tx) IN
    /\ <<c, tx>> \in pending[Realm[c]]
    /\ <<c, tx>> \in submitted
    /\ tx \in onchain
    /\ c \notin used
    /\ L \cap record[Realm[c]] = {}
    /\ Count(c, L, "transaction")
    /\ pending' = [pending EXCEPT ![Realm[c]] = @ \ {<<c, tx>>}]
    /\ UNCHANGED <<onchain, submitted, late, expired>>

\* Settle a hash Credential: allowed only with push, without feePayer and
\* without methodDetails.memo (req-tempo-charge-031, req-tempo-charge-032,
\* req-tempo-charge-036, req-tempo-charge-051, req-tempo-charge-053), and
\* only for transfers not already counted (req-tempo-charge-058).
Hash(c, tx) ==
    LET L == HashCounts(c, tx) IN
    /\ Accepting(c)
    /\ Push[c] /\ ~FeePayer[c] /\ ~HasFixedMemo(c)
    /\ tx \in onchain
    /\ L # {}
    /\ L \cap record[Realm[c]] = {}
    /\ Count(c, L, "hash")
    /\ UNCHANGED <<onchain, pending, submitted, late, expired>>

Expire(c) ==
    /\ c \notin expired
    /\ expired' = expired \cup {c}
    /\ UNCHANGED <<onchain, pending, submitted, late, record, used,
                   countedFor, settles, mode>>

\* Realm r must keep transfer l's entry until the Challenge it was counted
\* for expires, and, for a methodDetails.memo reused across Challenges, as
\* long as any Challenge with that memo can be accepted
\* (req-tempo-charge-061). Nothing longer: a server may evict after that.
MustKeep(r, l) ==
    \/ \E c \in countedFor[l] : Realm[c] = r /\ c \notin expired
    \/ \E c \in Challenges :
         /\ Realm[c] = r /\ HasFixedMemo(c) /\ Accepting(c)
         /\ CouldCount(c, l)

Evict(r, l) ==
    /\ l \in record[r]
    /\ ~MustKeep(r, l)
    /\ record' = [record EXCEPT ![r] = @ \ {l}]
    /\ UNCHANGED <<onchain, pending, submitted, late, used, expired,
                   countedFor, settles, mode>>

Next ==
    \/ \E tx \in Txs : Include(tx)
    \/ \E c \in Challenges, tx \in Txs :
         PullCheck(c, tx) \/ Submit(c, tx) \/ PullSettle(c, tx) \/ Hash(c, tx)
    \/ \E c \in Challenges : Expire(c)
    \/ \E r \in Realms, l \in Logs : Evict(r, l)

Spec == Init /\ [][Next]_vars

TypeOK ==
    /\ onchain \subseteq Txs
    /\ \A r \in Realms : pending[r] \subseteq Challenges \X Txs
    /\ submitted \subseteq Challenges \X Txs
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
        mode[c] = "hash" => Push[c] /\ ~FeePayer[c] /\ ~HasFixedMemo(c)

\* A counted transfer pays c's recipient with the memo its mode requires
\* (req-tempo-charge-047, req-tempo-charge-049, req-tempo-charge-050,
\* req-tempo-charge-057).
CountedCarriesExpectedMemo ==
    \A l \in Logs : \A c \in countedFor[l] :
        /\ CouldCount(c, l)
        /\ mode[c] = "hash" => Memo[l] = c

\* A counted transfer stays in its realm's record for as long as the draft
\* requires (req-tempo-charge-056, req-tempo-charge-061).
RecordedWhileRequired ==
    \A l \in Logs : \A c \in countedFor[l] :
        MustKeep(Realm[c], l) => l \in record[Realm[c]]

(***************************************************************************)
(* Witnesses: each must be violated.                                       *)
(***************************************************************************)

\* A hash Credential settles.
NoHashSettles == \A c \in Challenges : mode[c] # "hash"

\* One batched transaction pays two Challenges (req-tempo-charge-060).
NoBatchPaysTwo ==
    \A tx \in Txs :
        Cardinality(UNION {countedFor[l] : l \in LogsOf[tx]}) <= 1

\* A server settles on its pending record after a send it could not tell
\* had worked, made once the transaction was already onchain
\* (req-tempo-charge-055).
NoRetrySettles ==
    \A c \in Challenges, tx \in Txs :
        ~(<<c, tx>> \in late /\ mode[c] = "transaction")
=============================================================================
