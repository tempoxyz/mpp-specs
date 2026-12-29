----------------------------- MODULE TempoProof -----------------------------
(***************************************************************************)
(* Zero-amount proof Credentials of the Tempo charge method                *)
(* (draft-tempo-charge-00): an EIP-712 signature over the payer's account, *)
(* the Challenge id and realm, under domain version "3". Honest signers    *)
(* sign only the proofs they mean to give, under every version shipped; an *)
(* attacker replays any of them with any source and Challenge, and signs   *)
(* anything with its own key. A malicious server reuses an honest          *)
(* Challenge's id. Each invariant names the requirement IDs it checks.     *)
(***************************************************************************)
EXTENDS Naturals, FiniteSets

CONSTANTS
    Accounts,    \* payer accounts
    Keys,        \* signing keys
    Owner,       \* [Accounts -> Keys]: the account's own key
    AccessKeys,  \* [Accounts -> SUBSET Keys]: active access keys
    AttackerKey, \* the key the attacker holds
    Challenges,  \* Challenges, from honest and malicious servers
    Id,          \* [Challenges -> ids]
    Realm,       \* [Challenges -> realms]
    ChainOf,     \* [Challenges -> chain ids]: methodDetails.chainId
    Amount,      \* [Challenges -> Nat]
    Intends,     \* set of <<a, c>>: a's holder means to prove a for c
    Variant      \* "spec", or a server that breaks one rule

Chains == {ChainOf[c] : c \in Challenges}
Versions == {"1", "2", "3"}

ASSUME AttackerKey \in Keys
ASSUME \A a \in Accounts : Owner[a] # AttackerKey /\ AttackerKey \notin AccessKeys[a]
ASSUME Variant \in {"spec", "legacy-versions", "any-signer", "nonzero-proof",
                    "no-domain-chain-check", "no-source-chain-check"}

\* The typed data a proof signs under version v, with the fields that
\* version has (req-tempo-charge-020, req-tempo-charge-021).
Msg(v, a, c, ch) ==
    [version |-> v, chain |-> ch,
     account |-> IF v = "3" THEN a ELSE "-",
     realm |-> IF v = "1" THEN "-" ELSE Realm[c],
     challengeId |-> Id[c]]

\* The signatures that exist: an honest holder's key (the owner's or an
\* access key) over each proof it means to give, under each version
\* (clients that predate version 3 too), and the attacker's over anything.
HonestSigs ==
    UNION {{[key |-> k, msg |-> Msg(v, p[1], p[2], ChainOf[p[2]])] :
               k \in {Owner[p[1]]} \cup AccessKeys[p[1]], v \in Versions} :
           p \in Intends}
AttackerSigs ==
    {[key |-> AttackerKey, msg |-> Msg(v, a, c, ch)] :
        v \in Versions, a \in Accounts, c \in Challenges, ch \in Chains}
Sigs == HonestSigs \cup AttackerSigs

\* A credential: a signature, the source DID's chain and account, and the
\* Challenge it answers.
Credentials == [sig: Sigs, chain: Chains, account: Accounts, c: Challenges]

\* The server's check (req-tempo-charge-022, req-tempo-charge-023,
\* req-tempo-charge-024): proofs only for zero amounts
\* (req-tempo-charge-018), the source's chain matches the Challenge, the
\* signature is over the version "3" typed data for the source account,
\* the Challenge id and realm, and the signer is the account or one of its
\* active access keys.
Accept(cr) ==
    LET ch == IF Variant = "no-domain-chain-check" THEN cr.sig.msg.chain
              ELSE ChainOf[cr.c]
        okVersions == IF Variant = "legacy-versions" THEN Versions ELSE {"3"}
    IN
    /\ Variant = "nonzero-proof" \/ Amount[cr.c] = 0
    /\ Variant = "no-source-chain-check" \/ cr.chain = ChainOf[cr.c]
    /\ \E v \in okVersions : cr.sig.msg = Msg(v, cr.account, cr.c, ch)
    /\ \/ Variant = "any-signer"
       \/ cr.sig.key \in {Owner[cr.account]} \cup AccessKeys[cr.account]

VARIABLE cred
Init == cred \in Credentials
Spec == Init /\ [][UNCHANGED cred]_cred

(***************************************************************************)
(* Invariants                                                              *)
(***************************************************************************)

\* An accepted proof for account a and Challenge c was meant by a's holder
\* for that Challenge, at that realm and on that chain: no replay across
\* Challenges, realms, accounts or versions, and no forgery
\* (req-tempo-charge-019, req-tempo-charge-020, req-tempo-charge-021,
\* req-tempo-charge-023, req-tempo-charge-024).
ProofMeant ==
    Accept(cred) => <<cred.account, cred.c>> \in Intends
                    /\ cred.chain = ChainOf[cred.c]

\* Proofs settle only zero-amount Challenges (req-tempo-charge-018).
ProofOnlyForZero == Accept(cred) => Amount[cred.c] = 0

(***************************************************************************)
(* Witnesses: each must be violated.                                       *)
(***************************************************************************)

\* A proof signed by an access key is accepted (req-tempo-charge-024).
NoAccessKeyProof ==
    ~(Accept(cred) /\ cred.sig.key \in AccessKeys[cred.account])
=============================================================================
