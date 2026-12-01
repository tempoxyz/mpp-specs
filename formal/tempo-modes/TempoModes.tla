----------------------------- MODULE TempoModes -----------------------------
(***************************************************************************)
(* Submission modes and fee sponsorship of the Tempo charge method         *)
(* (draft-tempo-charge-00): what a server advertises in supportedModes,    *)
(* which mode an honest client picks from it, and whether the server then *)
(* accepts that mode. Every server configuration is paired with every      *)
(* choice the client may make. Each invariant names the requirement IDs it *)
(* checks.                                                                 *)
(***************************************************************************)
EXTENDS FiniteSets

CONSTANT Variant  \* "spec", or a server that breaks one rule

ASSUME Variant \in {"spec", "omit-when-partial", "advertise-empty",
                    "ignore-fee-balance"}

Modes == {"pull", "push"}
\* The advertisement: whether supportedModes is present, and its modes.
Absent == [present |-> FALSE, modes |-> {}]
Listed(ms) == [present |-> TRUE, modes |-> ms]

\* What the server advertises in methodDetails.supportedModes, from the
\* modes it supports and whether the request sets methodDetails.memo. It
\* omits the field only when it supports both modes for the Challenge, and
\* otherwise lists the modes it supports, never push with a memo
\* (req-tempo-charge-001, req-tempo-charge-004, req-tempo-charge-005,
\* req-tempo-charge-051).
Advertise(sup, memo) ==
    LET usable == IF memo THEN sup \ {"push"} ELSE sup IN
    IF Variant = "advertise-empty" THEN Listed({})
    ELSE IF usable = Modes THEN Absent
    ELSE IF Variant = "omit-when-partial" THEN Absent
    ELSE Listed(usable)

\* The modes an honest client may use: one advertised, or either when the
\* field is absent (req-tempo-charge-004, req-tempo-charge-005). Hash needs
\* push and is off with feePayer or a memo (req-tempo-charge-031,
\* req-tempo-charge-053).
ClientModes(adv, feePayer, memo) ==
    {m \in (IF adv.present THEN adv.modes ELSE Modes) :
        m = "push" => ~feePayer /\ ~memo}

\* The server accepts a mode it supports, push only without feePayer or a
\* memo (req-tempo-charge-032, req-tempo-charge-036).
ServerAccepts(m, sup, feePayer, memo) ==
    /\ m \in sup
    /\ m = "push" => ~feePayer /\ ~memo

\* A server issues a Challenge only with a mode left to advertise: a memo
\* rules out push, and supportedModes can't be empty (req-tempo-charge-004,
\* req-tempo-charge-051). A sponsoring server issues one only while its
\* fee-token balance covers the fees (req-tempo-charge-044).
Issues(sup, memo, feePayer, balanceOk) ==
    /\ Variant = "advertise-empty" \/ (IF memo THEN sup \ {"push"} ELSE sup) # {}
    /\ Variant = "ignore-fee-balance" \/ ~feePayer \/ balanceOk

VARIABLES sup, memo, feePayer, balanceOk
vars == <<sup, memo, feePayer, balanceOk>>

Init ==
    /\ sup \in (SUBSET Modes) \ {{}}
    /\ memo \in BOOLEAN
    /\ feePayer \in BOOLEAN
    /\ balanceOk \in BOOLEAN

Spec == Init /\ [][UNCHANGED vars]_vars

Adv == Advertise(sup, memo)
Issued == Issues(sup, memo, feePayer, balanceOk)

(***************************************************************************)
(* Invariants                                                              *)
(***************************************************************************)

\* An advertised supportedModes is never empty (req-tempo-charge-004).
NeverEmpty == (Issued /\ Adv.present) => Adv.modes # {}

\* Every mode an honest client may pick from the advertisement is one the
\* server accepts (req-tempo-charge-001, req-tempo-charge-004,
\* req-tempo-charge-005).
ClientModeAccepted ==
    Issued => \A m \in ClientModes(Adv, feePayer, memo) :
                  ServerAccepts(m, sup, feePayer, memo)

\* Unless every mode is unusable for the Challenge, the client has one to
\* use (req-tempo-charge-004).
ClientCanPay ==
    (Issued /\ \E m \in sup : ServerAccepts(m, sup, feePayer, memo))
        => ClientModes(Adv, feePayer, memo) # {}

\* A sponsoring server never issues a Challenge it can't pay fees for
\* (req-tempo-charge-044).
SponsorsOnlyWithBalance == (Issued /\ feePayer) => balanceOk
=============================================================================
