-------------------------------- MODULE MC ----------------------------------
(* Two realms. At A: c1 takes attribution memos and allows push; cf sets a *)
(* fixed memo and wrongly advertises push anyway. At B: c3 allows push; c2 *)
(* sponsors fees (feePayer) and also advertises push.                      *)
(* tx1 pays c3 and c2 by attribution memo; tx2 is a plain transfer; tx3    *)
(* batches c1's and c3's transfers; tx4 carries the fixed memo.            *)
EXTENDS TempoCharge, TLC

CONSTANTS A, B, c1, c2, c3, cf, tx1, tx2, tx3, tx4, l1, l2, l3, l4, l5, l6

MCRealms == {A, B}
MCChallenges == {c1, cf, c2, c3}
MCRealm == (c1 :> A @@ cf :> A @@ c2 :> B @@ c3 :> B)
MCFixedMemo == [c \in MCChallenges |-> c = cf]
MCPush == [c \in MCChallenges |-> TRUE]
MCFeePayer == [c \in MCChallenges |-> c = c2]
MCTxs == {tx1, tx2, tx3, tx4}
MCLogsOf == (tx1 :> {l1, l5} @@ tx2 :> {l2} @@ tx3 :> {l3, l4} @@ tx4 :> {l6})
MCMemo == (l1 :> c3 @@ l5 :> c2 @@ l2 :> "none" @@ l3 :> c1 @@ l4 :> c3
           @@ l6 :> "fixed")
=============================================================================
