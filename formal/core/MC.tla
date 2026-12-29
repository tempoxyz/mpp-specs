-------------------------------- MODULE MC ----------------------------------
(* The finite instance TLC checks: two Challenges, two terms, two proofs.   *)
(* Proof p1 pays only t1; p2 pays both.                                     *)
EXTENDS PaymentAuth

CONSTANTS c1, c2, t1, t2, p1, p2

MCIds == {c1, c2}
MCTerms == {t1, t2}
MCProofs == {p1, p2}
MCPays == {<<p1, t1>>, <<p2, t1>>, <<p2, t2>>}
=============================================================================
