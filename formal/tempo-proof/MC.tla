-------------------------------- MODULE MC ----------------------------------
(* Accounts a1 and a2, each with its own key. Access key kx is active for  *)
(* both, as one key authorized for several accounts can be. The attacker   *)
(* holds kevil. Honest server X issues c1, a zero-amount Challenge on      *)
(* Moderato, and c3 on mainnet with c1's id and realm, so only the signed  *)
(* chain tells them apart; malicious server Y issues c2 with c1's id.      *)
(* cn is a non-zero Challenge at X. a1's holder means to prove a1 for c1.  *)
EXTENDS TempoProof, TLC

CONSTANTS a1, a2, k1, k2, kx, kevil, c1, c2, c3, cn

MCAccounts == {a1, a2}
MCKeys == {k1, k2, kx, kevil}
MCOwner == (a1 :> k1 @@ a2 :> k2)
MCAccessKeys == (a1 :> {kx} @@ a2 :> {kx})
MCChallenges == {c1, c2, c3, cn}
MCId == (c1 :> "i1" @@ c2 :> "i1" @@ c3 :> "i1" @@ cn :> "in")
MCRealm == (c1 :> "X" @@ c2 :> "Y" @@ c3 :> "X" @@ cn :> "X")
MCChainOf == (c1 :> 42431 @@ c2 :> 42431 @@ c3 :> 4217 @@ cn :> 42431)
MCAmount == (c1 :> 0 @@ c2 :> 0 @@ c3 :> 0 @@ cn :> 1)
MCIntends == {<<a1, c1>>, <<a1, cn>>}
=============================================================================
