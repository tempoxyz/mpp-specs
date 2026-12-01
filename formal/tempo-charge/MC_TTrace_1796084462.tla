---- MODULE MC_TTrace_1796084462 ----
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
        mode = ((c1 :> "transaction" @@ c2 :> "transaction" @@ c3 :> "none" @@ cf :> "none"))
        /\
        countedFor = ((l1 :> {} @@ l2 :> {c1, c2} @@ l3 :> {} @@ l4 :> {} @@ l5 :> {} @@ l6 :> {}))
        /\
        ownBroadcast = ({})
        /\
        expired = ({})
        /\
        pending = ((A :> {} @@ B :> {}))
        /\
        settles = ((c1 :> 1 @@ c2 :> 1 @@ c3 :> 0 @@ cf :> 0))
        /\
        record = ((A :> {l2} @@ B :> {l2}))
        /\
        used = ({c1, c2})
        /\
        onchain = ({tx1, tx2})
    )
----

_init ==
    /\ countedFor = _TETrace[1].countedFor
    /\ mode = _TETrace[1].mode
    /\ ownBroadcast = _TETrace[1].ownBroadcast
    /\ pending = _TETrace[1].pending
    /\ settles = _TETrace[1].settles
    /\ used = _TETrace[1].used
    /\ record = _TETrace[1].record
    /\ expired = _TETrace[1].expired
    /\ onchain = _TETrace[1].onchain
----

_next ==
    /\ \E i,j \in DOMAIN _TETrace:
        /\ \/ /\ j = i + 1
              /\ i = TLCGet("level")
        /\ countedFor  = _TETrace[i].countedFor
        /\ countedFor' = _TETrace[j].countedFor
        /\ mode  = _TETrace[i].mode
        /\ mode' = _TETrace[j].mode
        /\ ownBroadcast  = _TETrace[i].ownBroadcast
        /\ ownBroadcast' = _TETrace[j].ownBroadcast
        /\ pending  = _TETrace[i].pending
        /\ pending' = _TETrace[j].pending
        /\ settles  = _TETrace[i].settles
        /\ settles' = _TETrace[j].settles
        /\ used  = _TETrace[i].used
        /\ used' = _TETrace[j].used
        /\ record  = _TETrace[i].record
        /\ record' = _TETrace[j].record
        /\ expired  = _TETrace[i].expired
        /\ expired' = _TETrace[j].expired
        /\ onchain  = _TETrace[i].onchain
        /\ onchain' = _TETrace[j].onchain

\* Uncomment the ASSUME below to write the states of the error trace
\* to the given file in Json format. Note that you can pass any tuple
\* to `JsonSerialize`. For example, a sub-sequence of _TETrace.
    \* ASSUME
    \*     LET J == INSTANCE Json
    \*         IN J!JsonSerialize("MC_TTrace_1796084462.json", _TETrace)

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
        countedFor |-> countedFor
        ,mode |-> mode
        ,ownBroadcast |-> ownBroadcast
        ,pending |-> pending
        ,settles |-> settles
        ,used |-> used
        ,record |-> record
        ,expired |-> expired
        ,onchain |-> onchain
        
        \* Put additional constant-, state-, and action-level expressions here:
        \* ,_stateNumber |-> _TEPosition
        \* ,_countedForUnchanged |-> countedFor = countedFor'
        
        \* Format the `countedFor` variable as Json value.
        \* ,_countedForJson |->
        \*     LET J == INSTANCE Json
        \*     IN J!ToJson(countedFor)
        
        \* Lastly, you may build expressions over arbitrary sets of states by
        \* leveraging the _TETrace operator.  For example, this is how to
        \* count the number of times a spec variable changed up to the current
        \* state in the trace.
        \* ,_countedForModCount |->
        \*     LET F[s \in DOMAIN _TETrace] ==
        \*         IF s = 1 THEN 0
        \*         ELSE IF _TETrace[s].countedFor # _TETrace[s-1].countedFor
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
\*trace == IODeserialize("MC_TTrace_1796084462.bin", TRUE)
\*
\*=============================================================================
\*

---- MODULE MC_TETrace ----
EXTENDS MC, TLC

trace == 
    <<
    ([mode |-> (c1 :> "none" @@ c2 :> "none" @@ c3 :> "none" @@ cf :> "none"),countedFor |-> (l1 :> {} @@ l2 :> {} @@ l3 :> {} @@ l4 :> {} @@ l5 :> {} @@ l6 :> {}),ownBroadcast |-> {},expired |-> {},pending |-> (A :> {} @@ B :> {}),settles |-> (c1 :> 0 @@ c2 :> 0 @@ c3 :> 0 @@ cf :> 0),record |-> (A :> {} @@ B :> {}),used |-> {},onchain |-> {}]),
    ([mode |-> (c1 :> "none" @@ c2 :> "none" @@ c3 :> "none" @@ cf :> "none"),countedFor |-> (l1 :> {} @@ l2 :> {} @@ l3 :> {} @@ l4 :> {} @@ l5 :> {} @@ l6 :> {}),ownBroadcast |-> {},expired |-> {},pending |-> (A :> {} @@ B :> {}),settles |-> (c1 :> 0 @@ c2 :> 0 @@ c3 :> 0 @@ cf :> 0),record |-> (A :> {} @@ B :> {}),used |-> {},onchain |-> {tx1}]),
    ([mode |-> (c1 :> "none" @@ c2 :> "none" @@ c3 :> "none" @@ cf :> "none"),countedFor |-> (l1 :> {} @@ l2 :> {} @@ l3 :> {} @@ l4 :> {} @@ l5 :> {} @@ l6 :> {}),ownBroadcast |-> {},expired |-> {},pending |-> (A :> {} @@ B :> {}),settles |-> (c1 :> 0 @@ c2 :> 0 @@ c3 :> 0 @@ cf :> 0),record |-> (A :> {} @@ B :> {}),used |-> {},onchain |-> {tx1, tx2}]),
    ([mode |-> (c1 :> "none" @@ c2 :> "none" @@ c3 :> "none" @@ cf :> "none"),countedFor |-> (l1 :> {} @@ l2 :> {} @@ l3 :> {} @@ l4 :> {} @@ l5 :> {} @@ l6 :> {}),ownBroadcast |-> {},expired |-> {},pending |-> (A :> {} @@ B :> {<<c2, tx2>>}),settles |-> (c1 :> 0 @@ c2 :> 0 @@ c3 :> 0 @@ cf :> 0),record |-> (A :> {} @@ B :> {}),used |-> {},onchain |-> {tx1, tx2}]),
    ([mode |-> (c1 :> "none" @@ c2 :> "transaction" @@ c3 :> "none" @@ cf :> "none"),countedFor |-> (l1 :> {} @@ l2 :> {c2} @@ l3 :> {} @@ l4 :> {} @@ l5 :> {} @@ l6 :> {}),ownBroadcast |-> {},expired |-> {},pending |-> (A :> {} @@ B :> {}),settles |-> (c1 :> 0 @@ c2 :> 1 @@ c3 :> 0 @@ cf :> 0),record |-> (A :> {} @@ B :> {l2}),used |-> {c2},onchain |-> {tx1, tx2}]),
    ([mode |-> (c1 :> "none" @@ c2 :> "transaction" @@ c3 :> "none" @@ cf :> "none"),countedFor |-> (l1 :> {} @@ l2 :> {c2} @@ l3 :> {} @@ l4 :> {} @@ l5 :> {} @@ l6 :> {}),ownBroadcast |-> {},expired |-> {},pending |-> (A :> {<<c1, tx2>>} @@ B :> {}),settles |-> (c1 :> 0 @@ c2 :> 1 @@ c3 :> 0 @@ cf :> 0),record |-> (A :> {} @@ B :> {l2}),used |-> {c2},onchain |-> {tx1, tx2}]),
    ([mode |-> (c1 :> "transaction" @@ c2 :> "transaction" @@ c3 :> "none" @@ cf :> "none"),countedFor |-> (l1 :> {} @@ l2 :> {c1, c2} @@ l3 :> {} @@ l4 :> {} @@ l5 :> {} @@ l6 :> {}),ownBroadcast |-> {},expired |-> {},pending |-> (A :> {} @@ B :> {}),settles |-> (c1 :> 1 @@ c2 :> 1 @@ c3 :> 0 @@ cf :> 0),record |-> (A :> {l2} @@ B :> {l2}),used |-> {c1, c2},onchain |-> {tx1, tx2}])
    >>
----


=============================================================================

---- CONFIG MC_TTrace_1796084462 ----
CONSTANTS
    A = A
    B = B
    c1 = c1
    c2 = c2
    c3 = c3
    cf = cf
    tx1 = tx1
    tx2 = tx2
    tx3 = tx3
    tx4 = tx4
    l1 = l1
    l2 = l2
    l3 = l3
    l4 = l4
    l5 = l5
    l6 = l6
    Realms <- MCRealms
    Challenges <- MCChallenges
    Realm <- MCRealm
    FixedMemo <- MCFixedMemo
    Push <- MCPush
    FeePayer <- MCFeePayer
    Txs <- MCTxs
    LogsOf <- MCLogsOf
    Memo <- MCMemo
    Variant = "no-onchain-check"
    cf = cf
    tx4 = tx4
    tx3 = tx3
    l6 = l6
    c3 = c3
    l3 = l3
    A = A
    B = B
    l4 = l4
    tx1 = tx1
    l1 = l1
    tx2 = tx2
    c2 = c2
    l2 = l2
    c1 = c1
    l5 = l5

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
\* Generated on Tue Dec 01 00:21:03 UTC 2026