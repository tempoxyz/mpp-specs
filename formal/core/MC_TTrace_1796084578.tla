---- MODULE MC_TTrace_1796084578 ----
EXTENDS Sequences, TLCExt, MC, Toolbox, Naturals, TLC

_expression ==
    LET MC_TEExpression == INSTANCE MC_TEExpression
    IN MC_TEExpression!expression
----

_trace ==
    LET MC_TETrace == INSTANCE MC_TETrace
    IN MC_TETrace!trace
----

_inv ==
    ~(
        TLCGet("level") = Len(_TETrace)
        /\
        idCount = ((c1 :> 2 @@ c2 :> 0))
        /\
        last = ([status |-> 200, receipt |-> TRUE, consumed |-> TRUE])
        /\
        refused = ({})
        /\
        settled = ({[id |-> c1, terms |-> t1, field |-> "Authorization", proof |-> p1, auth |-> TRUE, at |-> 0], [id |-> c1, terms |-> t1, field |-> "Authorization", proof |-> p2, auth |-> TRUE, at |-> 0]})
        /\
        proofCount = ((p1 :> 1 @@ p2 :> 1))
        /\
        verified = ({})
        /\
        usedIds = ({c1})
        /\
        deliveries = ((c1 :> 2 @@ c2 :> 0))
        /\
        bTerms = ((c1 :> t1 @@ c2 :> t1))
        /\
        bExpires = ((c1 :> 0 @@ c2 :> 0))
        /\
        now = (0)
        /\
        issued = ((c1 :> TRUE @@ c2 :> TRUE))
        /\
        bField = ((c1 :> "Authorization" @@ c2 :> "Authorization"))
        /\
        usedProofs = ({p1, p2})
        /\
        succeeded = ({<<c1, p1>>, <<c1, p2>>})
    )
----

_init ==
    /\ succeeded = _TETrace[1].succeeded
    /\ bField = _TETrace[1].bField
    /\ idCount = _TETrace[1].idCount
    /\ proofCount = _TETrace[1].proofCount
    /\ usedProofs = _TETrace[1].usedProofs
    /\ now = _TETrace[1].now
    /\ usedIds = _TETrace[1].usedIds
    /\ deliveries = _TETrace[1].deliveries
    /\ issued = _TETrace[1].issued
    /\ bExpires = _TETrace[1].bExpires
    /\ settled = _TETrace[1].settled
    /\ last = _TETrace[1].last
    /\ bTerms = _TETrace[1].bTerms
    /\ verified = _TETrace[1].verified
    /\ refused = _TETrace[1].refused
----

_next ==
    /\ \E i,j \in DOMAIN _TETrace:
        /\ \/ /\ j = i + 1
              /\ i = TLCGet("level")
        /\ succeeded  = _TETrace[i].succeeded
        /\ succeeded' = _TETrace[j].succeeded
        /\ bField  = _TETrace[i].bField
        /\ bField' = _TETrace[j].bField
        /\ idCount  = _TETrace[i].idCount
        /\ idCount' = _TETrace[j].idCount
        /\ proofCount  = _TETrace[i].proofCount
        /\ proofCount' = _TETrace[j].proofCount
        /\ usedProofs  = _TETrace[i].usedProofs
        /\ usedProofs' = _TETrace[j].usedProofs
        /\ now  = _TETrace[i].now
        /\ now' = _TETrace[j].now
        /\ usedIds  = _TETrace[i].usedIds
        /\ usedIds' = _TETrace[j].usedIds
        /\ deliveries  = _TETrace[i].deliveries
        /\ deliveries' = _TETrace[j].deliveries
        /\ issued  = _TETrace[i].issued
        /\ issued' = _TETrace[j].issued
        /\ bExpires  = _TETrace[i].bExpires
        /\ bExpires' = _TETrace[j].bExpires
        /\ settled  = _TETrace[i].settled
        /\ settled' = _TETrace[j].settled
        /\ last  = _TETrace[i].last
        /\ last' = _TETrace[j].last
        /\ bTerms  = _TETrace[i].bTerms
        /\ bTerms' = _TETrace[j].bTerms
        /\ verified  = _TETrace[i].verified
        /\ verified' = _TETrace[j].verified
        /\ refused  = _TETrace[i].refused
        /\ refused' = _TETrace[j].refused

\* Uncomment the ASSUME below to write the states of the error trace
\* to the given file in Json format. Note that you can pass any tuple
\* to `JsonSerialize`. For example, a sub-sequence of _TETrace.
    \* ASSUME
    \*     LET J == INSTANCE Json
    \*         IN J!JsonSerialize("MC_TTrace_1796084578.json", _TETrace)

=============================================================================

 Note that you can extract this module `MC_TEExpression`
  to a dedicated file to reuse `expression` (the module in the 
  dedicated `MC_TEExpression.tla` file takes precedence 
  over the module `MC_TEExpression` below).

---- MODULE MC_TEExpression ----
EXTENDS Sequences, TLCExt, MC, Toolbox, Naturals, TLC

expression == 
    [
        \* To hide variables of the `MC` spec from the error trace,
        \* remove the variables below.  The trace will be written in the order
        \* of the fields of this record.
        succeeded |-> succeeded
        ,bField |-> bField
        ,idCount |-> idCount
        ,proofCount |-> proofCount
        ,usedProofs |-> usedProofs
        ,now |-> now
        ,usedIds |-> usedIds
        ,deliveries |-> deliveries
        ,issued |-> issued
        ,bExpires |-> bExpires
        ,settled |-> settled
        ,last |-> last
        ,bTerms |-> bTerms
        ,verified |-> verified
        ,refused |-> refused
        
        \* Put additional constant-, state-, and action-level expressions here:
        \* ,_stateNumber |-> _TEPosition
        \* ,_succeededUnchanged |-> succeeded = succeeded'
        
        \* Format the `succeeded` variable as Json value.
        \* ,_succeededJson |->
        \*     LET J == INSTANCE Json
        \*     IN J!ToJson(succeeded)
        
        \* Lastly, you may build expressions over arbitrary sets of states by
        \* leveraging the _TETrace operator.  For example, this is how to
        \* count the number of times a spec variable changed up to the current
        \* state in the trace.
        \* ,_succeededModCount |->
        \*     LET F[s \in DOMAIN _TETrace] ==
        \*         IF s = 1 THEN 0
        \*         ELSE IF _TETrace[s].succeeded # _TETrace[s-1].succeeded
        \*             THEN 1 + F[s-1] ELSE F[s-1]
        \*     IN F[_TEPosition - 1]
    ]

=============================================================================



Parsing and semantic processing can take forever if the trace below is long.
 In this case, it is advised to uncomment the module below to deserialize the
 trace from a generated binary file.

\*
\*---- MODULE MC_TETrace ----
\*EXTENDS IOUtils, MC, TLC
\*
\*trace == IODeserialize("MC_TTrace_1796084578.bin", TRUE)
\*
\*=============================================================================
\*

---- MODULE MC_TETrace ----
EXTENDS MC, TLC

trace == 
    <<
    ([idCount |-> (c1 :> 0 @@ c2 :> 0),last |-> [status |-> 0, receipt |-> FALSE, consumed |-> FALSE],refused |-> {},settled |-> {},proofCount |-> (p1 :> 0 @@ p2 :> 0),verified |-> {},usedIds |-> {},deliveries |-> (c1 :> 0 @@ c2 :> 0),bTerms |-> (c1 :> t1 @@ c2 :> t1),bExpires |-> (c1 :> 0 @@ c2 :> 0),now |-> 0,issued |-> (c1 :> FALSE @@ c2 :> FALSE),bField |-> (c1 :> "Authorization" @@ c2 :> "Authorization"),usedProofs |-> {},succeeded |-> {}]),
    ([idCount |-> (c1 :> 0 @@ c2 :> 0),last |-> [status |-> 0, receipt |-> FALSE, consumed |-> FALSE],refused |-> {},settled |-> {},proofCount |-> (p1 :> 0 @@ p2 :> 0),verified |-> {},usedIds |-> {},deliveries |-> (c1 :> 0 @@ c2 :> 0),bTerms |-> (c1 :> t1 @@ c2 :> t1),bExpires |-> (c1 :> 0 @@ c2 :> 0),now |-> 0,issued |-> (c1 :> TRUE @@ c2 :> FALSE),bField |-> (c1 :> "Authorization" @@ c2 :> "Authorization"),usedProofs |-> {},succeeded |-> {}]),
    ([idCount |-> (c1 :> 0 @@ c2 :> 0),last |-> [status |-> 0, receipt |-> FALSE, consumed |-> FALSE],refused |-> {},settled |-> {},proofCount |-> (p1 :> 0 @@ p2 :> 0),verified |-> {},usedIds |-> {},deliveries |-> (c1 :> 0 @@ c2 :> 0),bTerms |-> (c1 :> t1 @@ c2 :> t1),bExpires |-> (c1 :> 0 @@ c2 :> 0),now |-> 0,issued |-> (c1 :> TRUE @@ c2 :> TRUE),bField |-> (c1 :> "Authorization" @@ c2 :> "Authorization"),usedProofs |-> {},succeeded |-> {}]),
    ([idCount |-> (c1 :> 0 @@ c2 :> 0),last |-> [status |-> 0, receipt |-> FALSE, consumed |-> FALSE],refused |-> {},settled |-> {},proofCount |-> (p1 :> 0 @@ p2 :> 0),verified |-> {[id |-> c1, terms |-> t1, field |-> "Authorization", proof |-> p1, auth |-> TRUE, exists |-> TRUE, key |-> FALSE]},usedIds |-> {},deliveries |-> (c1 :> 0 @@ c2 :> 0),bTerms |-> (c1 :> t1 @@ c2 :> t1),bExpires |-> (c1 :> 0 @@ c2 :> 0),now |-> 0,issued |-> (c1 :> TRUE @@ c2 :> TRUE),bField |-> (c1 :> "Authorization" @@ c2 :> "Authorization"),usedProofs |-> {},succeeded |-> {}]),
    ([idCount |-> (c1 :> 0 @@ c2 :> 0),last |-> [status |-> 0, receipt |-> FALSE, consumed |-> FALSE],refused |-> {},settled |-> {},proofCount |-> (p1 :> 0 @@ p2 :> 0),verified |-> {[id |-> c1, terms |-> t1, field |-> "Authorization", proof |-> p1, auth |-> TRUE, exists |-> TRUE, key |-> FALSE], [id |-> c1, terms |-> t1, field |-> "Authorization", proof |-> p2, auth |-> TRUE, exists |-> TRUE, key |-> FALSE]},usedIds |-> {},deliveries |-> (c1 :> 0 @@ c2 :> 0),bTerms |-> (c1 :> t1 @@ c2 :> t1),bExpires |-> (c1 :> 0 @@ c2 :> 0),now |-> 0,issued |-> (c1 :> TRUE @@ c2 :> TRUE),bField |-> (c1 :> "Authorization" @@ c2 :> "Authorization"),usedProofs |-> {},succeeded |-> {}]),
    ([idCount |-> (c1 :> 1 @@ c2 :> 0),last |-> [status |-> 200, receipt |-> TRUE, consumed |-> TRUE],refused |-> {},settled |-> {[id |-> c1, terms |-> t1, field |-> "Authorization", proof |-> p1, auth |-> TRUE, at |-> 0]},proofCount |-> (p1 :> 1 @@ p2 :> 0),verified |-> {[id |-> c1, terms |-> t1, field |-> "Authorization", proof |-> p2, auth |-> TRUE, exists |-> TRUE, key |-> FALSE]},usedIds |-> {c1},deliveries |-> (c1 :> 1 @@ c2 :> 0),bTerms |-> (c1 :> t1 @@ c2 :> t1),bExpires |-> (c1 :> 0 @@ c2 :> 0),now |-> 0,issued |-> (c1 :> TRUE @@ c2 :> TRUE),bField |-> (c1 :> "Authorization" @@ c2 :> "Authorization"),usedProofs |-> {p1},succeeded |-> {<<c1, p1>>}]),
    ([idCount |-> (c1 :> 2 @@ c2 :> 0),last |-> [status |-> 200, receipt |-> TRUE, consumed |-> TRUE],refused |-> {},settled |-> {[id |-> c1, terms |-> t1, field |-> "Authorization", proof |-> p1, auth |-> TRUE, at |-> 0], [id |-> c1, terms |-> t1, field |-> "Authorization", proof |-> p2, auth |-> TRUE, at |-> 0]},proofCount |-> (p1 :> 1 @@ p2 :> 1),verified |-> {},usedIds |-> {c1},deliveries |-> (c1 :> 2 @@ c2 :> 0),bTerms |-> (c1 :> t1 @@ c2 :> t1),bExpires |-> (c1 :> 0 @@ c2 :> 0),now |-> 0,issued |-> (c1 :> TRUE @@ c2 :> TRUE),bField |-> (c1 :> "Authorization" @@ c2 :> "Authorization"),usedProofs |-> {p1, p2},succeeded |-> {<<c1, p1>>, <<c1, p2>>}])
    >>
----


=============================================================================

---- CONFIG MC_TTrace_1796084578 ----
CONSTANTS
    c1 = c1
    c2 = c2
    t1 = t1
    t2 = t2
    p1 = p1
    p2 = p2
    Ids <- MCIds
    Terms <- MCTerms
    Proofs <- MCProofs
    Pays <- MCPays
    MaxTime = 1
    Variant = "split-verify"
    t1 = t1
    t2 = t2
    c1 = c1
    p2 = p2
    p1 = p1
    c2 = c2

INVARIANT
    _inv

CHECK_DEADLOCK
    \* CHECK_DEADLOCK off because of PROPERTY or INVARIANT above.
    FALSE

INIT
    _init

NEXT
    _next

CONSTANT
    _TETrace <- _trace

ALIAS
    _expression
=============================================================================
\* Generated on Tue Dec 01 00:23:00 UTC 2026