-------------------------------- MODULE MC ----------------------------------
(* Realm A has c1 (attribution memos, push) and cf (route memo, so no push, *)
(* though it advertises push). Realm B has c3 (push) and c2 (feePayer, so  *)
(* no push, though it advertises push). c1 and c3 share recipient R, as    *)
(* two realms or two instances of one merchant can. In "evict", realm B    *)
(* also has c4, pull only, paying RB like c2.                              *)
(*                                                                         *)
(* tx1: c3's attribution memo to R, and c2's to RB.                        *)
(* tx2: a plain transfer, to RB, or to R in "shared-plain".                *)
(* tx3: c1's and c3's attribution memos to R, batched.                     *)
(* tx4: cf's route memo to RF, or, in "memo-collision", cf's               *)
(*      methodDetails.memo equals c3's attribution memo and pays R.        *)
EXTENDS TempoCharge, TLC

CONSTANTS A, B, R, RB, RF, c1, c2, c3, c4, cf, tx1, tx2, tx3, tx4,
          l1, l2, l3, l4, l5, l6, Case

ASSUME Case \in {"base", "shared-plain", "memo-collision", "evict"}

MCRealms == {A, B}
MCChallenges == IF Case = "evict" THEN {c1, cf, c2, c3, c4} ELSE {c1, cf, c2, c3}
MCRealm == (c1 :> A @@ cf :> A @@ c2 :> B @@ c3 :> B @@ c4 :> B)
MCRecipients == {R, RB, RF}
MCRecipient == (c1 :> R @@ c3 :> R @@ c2 :> RB @@ c4 :> RB
                @@ cf :> (IF Case = "memo-collision" THEN R ELSE RF))
MCFixedMemo == (c1 :> "none" @@ c2 :> "none" @@ c3 :> "none" @@ c4 :> "none"
                @@ cf :> (IF Case = "memo-collision" THEN c3 ELSE "route"))
MCPush == [c \in MCChallenges |-> c # c4]
MCFeePayer == [c \in MCChallenges |-> c = c2]
MCTxs == {tx1, tx2, tx3, tx4}
MCLogsOf == (tx1 :> {l1, l5} @@ tx2 :> {l2} @@ tx3 :> {l3, l4} @@ tx4 :> {l6})
MCPaysTo == (l1 :> R @@ l5 :> RB @@ l3 :> R @@ l4 :> R
             @@ l2 :> (IF Case = "shared-plain" THEN R ELSE RB)
             @@ l6 :> (IF Case = "memo-collision" THEN R ELSE RF))
MCMemo == (l1 :> c3 @@ l5 :> c2 @@ l2 :> "none" @@ l3 :> c1 @@ l4 :> c3
           @@ l6 :> (IF Case = "memo-collision" THEN c3 ELSE "route"))
=============================================================================
