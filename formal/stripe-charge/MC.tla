-------------------------------- MODULE MC ----------------------------------
(* Merchants ok1 and ok2, whose connected accounts the server may use, and *)
(* an account it may not use (other). c1 charges 2 for ok1 with a fee of 1 *)
(* and a transfer of 1; c2 charges 2 for ok2 with no Connect parameters.   *)
(* c3's config breaks exactly one bound, chosen by Case: a fee of 3        *)
(* ("fee"), a transfer of 3 ("transfer-amount"), a transfer to other       *)
(* ("destination"), a transfer to the other merchant's account ok2         *)
(* ("other-merchant"), or a transfer with no destination                   *)
(* ("missing-destination"). The server must refuse c3 before creating a    *)
(* PaymentIntent.                                                          *)
EXTENDS StripeCharge, TLC

CONSTANTS c1, c2, c3, s1, s2, ok1, ok2, other, Case

ASSUME Case \in {"fee", "transfer-amount", "destination", "other-merchant",
                 "missing-destination"}

MCChallenges == {c1, c2, c3}
MCSpts == {s1, s2}
MCAccounts == {ok1, ok2, other}
MCAuthorized == {ok1, ok2}
MCConfigDest == (c1 :> ok1 @@ c2 :> ok2 @@ c3 :> ok1)
MCAmount == [c \in MCChallenges |-> 2]
MCConfigFee == (c1 :> 1 @@ c2 :> 0 @@ c3 :> (IF Case = "fee" THEN 3 ELSE 1))
MCConfigTransfer ==
    (c1 :> [present |-> TRUE, amount |-> 1, dest |-> ok1]
     @@ c2 :> [present |-> FALSE, amount |-> 0, dest |-> "none"]
     @@ c3 :> [present |-> TRUE,
               amount |-> IF Case = "transfer-amount" THEN 3 ELSE 1,
               dest |-> CASE Case = "destination" -> other
                          [] Case = "other-merchant" -> ok2
                          [] Case = "missing-destination" -> "none"
                          [] OTHER -> ok1])
=============================================================================
