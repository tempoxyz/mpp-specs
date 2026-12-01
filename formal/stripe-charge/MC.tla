-------------------------------- MODULE MC ----------------------------------
(* Two Challenges, two SPTs, and two Connect accounts, one the server may  *)
(* route to (ok) and one it may not (other).                               *)
EXTENDS StripeCharge, TLC

CONSTANTS c1, c2, s1, s2, ok, other

MCChallenges == {c1, c2}
MCSpts == {s1, s2}
MCAccounts == {ok, other}
MCAuthorized == {ok}
MCConfigDest == [c \in MCChallenges |-> ok]
=============================================================================
