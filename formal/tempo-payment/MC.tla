-------------------------------- MODULE MC ----------------------------------
(* Request amounts 1 to 3 and transfer and split amounts 1 to 2: every     *)
(* split fits under some amount, and two transfers can make up any total.  *)
EXTENDS TempoPayment

MCAmounts == 1..3
MCSplitAmounts == 1..2
=============================================================================
