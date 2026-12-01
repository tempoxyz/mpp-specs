-------------------------------- MODULE MC ----------------------------------
(* Merchants ok1 and ok2, whose connected accounts the server may use, and *)
(* an account it may not use (other). c1 charges 2 for ok1 with a fee of 1 *)
(* and a transfer of 1; c2 charges 2 for ok2 with no Connect parameters.   *)
(* c3's config is wrong, a fee of 3 on a charge of 2 and a transfer to     *)
(* other, so the server must refuse it before creating a PaymentIntent.    *)
EXTENDS StripeCharge, TLC

CONSTANTS c1, c2, c3, s1, s2, ok1, ok2, other

MCChallenges == {c1, c2, c3}
MCSpts == {s1, s2}
MCAccounts == {ok1, ok2, other}
MCAuthorized == {ok1, ok2}
MCConfigDest == (c1 :> ok1 @@ c2 :> ok2 @@ c3 :> ok1)
MCAmount == [c \in MCChallenges |-> 2]
MCConfigFee == (c1 :> 1 @@ c2 :> 0 @@ c3 :> 3)
MCConfigTransfer ==
    (c1 :> [present |-> TRUE, amount |-> 1, dest |-> ok1]
     @@ c2 :> [present |-> FALSE, amount |-> 0, dest |-> "none"]
     @@ c3 :> [present |-> TRUE, amount |-> 1, dest |-> other])
=============================================================================
