-------------------------------- MODULE MC ----------------------------------
(* Two Challenges for two merchants, ok1 and ok2, whose connected accounts *)
(* the server may use, and an account it may not use (other).              *)
EXTENDS StripeCharge, TLC

CONSTANTS c1, c2, s1, s2, ok1, ok2, other

MCChallenges == {c1, c2}
MCSpts == {s1, s2}
MCAccounts == {ok1, ok2, other}
MCAuthorized == {ok1, ok2}
MCConfigDest == (c1 :> ok1 @@ c2 :> ok2)
=============================================================================
