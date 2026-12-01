---- MODULE MC_TTrace_1796084524 ----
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
        sptUsed = ({s1, s2})
        /\
        tried = ({<<c1, s2>>, <<c2, s1>>})
        /\
        expired = ({c1})
        /\
        last = ([c |-> c1, status |-> 402, receipt |-> FALSE, spt |-> s2])
        /\
        stored = ({<<c2, s1>>})
        /\
        crashed = ({<<c1, s2>>})
        /\
        used = ({c2})
        /\
        pis = ({[c |-> c1, status |-> "succeeded", spt |-> s2, dest |-> ok, key |-> <<c1, s2>>], [c |-> c2, status |-> "succeeded", spt |-> s1, dest |-> ok, key |-> <<c2, s1>>]})
    )
----

_init ==
    /\ sptUsed = _TETrace[1].sptUsed
    /\ stored = _TETrace[1].stored
    /\ last = _TETrace[1].last
    /\ used = _TETrace[1].used
    /\ expired = _TETrace[1].expired
    /\ crashed = _TETrace[1].crashed
    /\ pis = _TETrace[1].pis
    /\ tried = _TETrace[1].tried
----

_next ==
    /\ \E i,j \in DOMAIN _TETrace:
        /\ \/ /\ j = i + 1
              /\ i = TLCGet("level")
        /\ sptUsed  = _TETrace[i].sptUsed
        /\ sptUsed' = _TETrace[j].sptUsed
        /\ stored  = _TETrace[i].stored
        /\ stored' = _TETrace[j].stored
        /\ last  = _TETrace[i].last
        /\ last' = _TETrace[j].last
        /\ used  = _TETrace[i].used
        /\ used' = _TETrace[j].used
        /\ expired  = _TETrace[i].expired
        /\ expired' = _TETrace[j].expired
        /\ crashed  = _TETrace[i].crashed
        /\ crashed' = _TETrace[j].crashed
        /\ pis  = _TETrace[i].pis
        /\ pis' = _TETrace[j].pis
        /\ tried  = _TETrace[i].tried
        /\ tried' = _TETrace[j].tried

\* Uncomment the ASSUME below to write the states of the error trace
\* to the given file in Json format. Note that you can pass any tuple
\* to `JsonSerialize`. For example, a sub-sequence of _TETrace.
    \* ASSUME
    \*     LET J == INSTANCE Json
    \*         IN J!JsonSerialize("MC_TTrace_1796084524.json", _TETrace)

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
        sptUsed |-> sptUsed
        ,stored |-> stored
        ,last |-> last
        ,used |-> used
        ,expired |-> expired
        ,crashed |-> crashed
        ,pis |-> pis
        ,tried |-> tried
        
        \* Put additional constant-, state-, and action-level expressions here:
        \* ,_stateNumber |-> _TEPosition
        \* ,_sptUsedUnchanged |-> sptUsed = sptUsed'
        
        \* Format the `sptUsed` variable as Json value.
        \* ,_sptUsedJson |->
        \*     LET J == INSTANCE Json
        \*     IN J!ToJson(sptUsed)
        
        \* Lastly, you may build expressions over arbitrary sets of states by
        \* leveraging the _TETrace operator.  For example, this is how to
        \* count the number of times a spec variable changed up to the current
        \* state in the trace.
        \* ,_sptUsedModCount |->
        \*     LET F[s \in DOMAIN _TETrace] ==
        \*         IF s = 1 THEN 0
        \*         ELSE IF _TETrace[s].sptUsed # _TETrace[s-1].sptUsed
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
\*trace == IODeserialize("MC_TTrace_1796084524.bin", TRUE)
\*
\*=============================================================================
\*

---- MODULE MC_TETrace ----
EXTENDS MC, TLC

trace == 
    <<
    ([sptUsed |-> {},tried |-> {},expired |-> {},last |-> [c |-> "none", status |-> 0, receipt |-> FALSE, spt |-> "none"],stored |-> {},crashed |-> {},used |-> {},pis |-> {}]),
    ([sptUsed |-> {s1},tried |-> {<<c2, s1>>},expired |-> {},last |-> [c |-> c2, status |-> 200, receipt |-> TRUE, spt |-> s1],stored |-> {<<c2, s1>>},crashed |-> {},used |-> {c2},pis |-> {[c |-> c2, status |-> "succeeded", spt |-> s1, dest |-> ok, key |-> <<c2, s1>>]}]),
    ([sptUsed |-> {s1, s2},tried |-> {<<c1, s2>>, <<c2, s1>>},expired |-> {},last |-> [c |-> c2, status |-> 200, receipt |-> TRUE, spt |-> s1],stored |-> {<<c2, s1>>},crashed |-> {<<c1, s2>>},used |-> {c2},pis |-> {[c |-> c1, status |-> "succeeded", spt |-> s2, dest |-> ok, key |-> <<c1, s2>>], [c |-> c2, status |-> "succeeded", spt |-> s1, dest |-> ok, key |-> <<c2, s1>>]}]),
    ([sptUsed |-> {s1, s2},tried |-> {<<c1, s2>>, <<c2, s1>>},expired |-> {c1},last |-> [c |-> c2, status |-> 200, receipt |-> TRUE, spt |-> s1],stored |-> {<<c2, s1>>},crashed |-> {<<c1, s2>>},used |-> {c2},pis |-> {[c |-> c1, status |-> "succeeded", spt |-> s2, dest |-> ok, key |-> <<c1, s2>>], [c |-> c2, status |-> "succeeded", spt |-> s1, dest |-> ok, key |-> <<c2, s1>>]}]),
    ([sptUsed |-> {s1, s2},tried |-> {<<c1, s2>>, <<c2, s1>>},expired |-> {c1},last |-> [c |-> c1, status |-> 402, receipt |-> FALSE, spt |-> s2],stored |-> {<<c2, s1>>},crashed |-> {<<c1, s2>>},used |-> {c2},pis |-> {[c |-> c1, status |-> "succeeded", spt |-> s2, dest |-> ok, key |-> <<c1, s2>>], [c |-> c2, status |-> "succeeded", spt |-> s1, dest |-> ok, key |-> <<c2, s1>>]}])
    >>
----


=============================================================================

---- CONFIG MC_TTrace_1796084524 ----
CONSTANTS
    c1 = c1
    c2 = c2
    s1 = s1
    s2 = s2
    ok = ok
    other = other
    Challenges <- MCChallenges
    Spts <- MCSpts
    Accounts <- MCAccounts
    Authorized <- MCAuthorized
    ConfigDest <- MCConfigDest
    RetryNewSpt = FALSE
    Variant = "spec"
    other = other
    s2 = s2
    ok = ok
    c1 = c1
    c2 = c2
    s1 = s1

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
\* Generated on Tue Dec 01 00:22:05 UTC 2026