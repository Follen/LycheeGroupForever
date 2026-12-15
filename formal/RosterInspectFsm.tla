---- MODULE RosterInspectFsm ----
EXTENDS Naturals, Sequences
CONSTANT Mutation
VARIABLES slots, specs, pending, origin, last, cooldown, blocked, skipped, due, late

Guids == {1, 2}
Rosters == {<<0,0>>, <<1,0>>, <<2,0>>, <<1,2>>, <<2,1>>}
Present(r) == {r[1], r[2]} \ {0}
Slot(r, g) == IF r[1] = g THEN 1 ELSE 2
Unknown == {g \in Present(slots) : specs[g] = 0}
Waiting == Unknown \ blocked
Candidate ==
    IF slots[1] \notin Waiting THEN slots[2]
    ELSE IF slots[2] \notin Waiting THEN slots[1]
    ELSE IF last = slots[1] /\ Mutation # "retry-first-slot" THEN slots[2] ELSE slots[1]

Init ==
    /\ slots \in Rosters /\ specs = [g \in Guids |-> 0]
    /\ pending = 0 /\ origin = 0 /\ last = 0 /\ cooldown = FALSE
    /\ blocked = {} /\ skipped = {} /\ due = 0 /\ late = 0

RosterUpdate ==
    \E r \in Rosters :
        LET here == Present(r)
        IN /\ slots' = r
           /\ specs' = [g \in Guids |-> IF g \in here THEN specs[g] ELSE 0]
           /\ pending' = IF pending \in here THEN pending ELSE 0
           /\ origin' = IF pending' = 0 THEN 0 ELSE origin
           /\ last' = IF last \in here THEN last ELSE 0
           /\ blocked' = blocked \cap here
           /\ skipped' = IF here = Present(slots) THEN skipped ELSE {}
           /\ due' = 0 /\ late' = 0 /\ UNCHANGED cooldown

Pump ==
    /\ pending = 0 /\ ~cooldown /\ Waiting # {}
    /\ pending' = Candidate /\ origin' = Slot(slots, Candidate) /\ last' = Candidate
    /\ skipped' = Waiting \ {Candidate}
    /\ due' = 0 /\ late' = 0
    /\ UNCHANGED <<slots, specs, blocked, cooldown>>

Timer ==
    /\ cooldown /\ cooldown' = FALSE
    /\ UNCHANGED <<slots, specs, pending, origin, last, blocked, skipped, due, late>>

Complete(readable) ==
    /\ pending # 0
    /\ LET current == Slot(slots, pending)
           unit == IF Mutation = "read-original-slot" THEN origin ELSE current
           read == readable /\ (Mutation # "drop-shifted-ready" \/ current = origin)
       IN /\ specs' = IF read THEN [specs EXCEPT ![pending] = slots[unit]] ELSE specs
          /\ due' = IF readable THEN pending ELSE 0
          /\ blocked' = IF ~read /\ Mutation = "keep-attempt-after-drop" THEN blocked \cup {pending} ELSE blocked
    /\ pending' = 0 /\ origin' = 0 /\ cooldown' = TRUE /\ late' = 0
    /\ UNCHANGED <<slots, last, skipped>>

Ready(g) ==
    IF g = pending THEN \E readable \in BOOLEAN : Complete(readable)
    ELSE /\ late' = pending
         /\ pending' = IF Mutation = "consume-unrelated-ready" THEN 0 ELSE pending
         /\ UNCHANGED <<slots, specs, origin, last, cooldown, blocked, skipped, due>>

Next ==
    \/ RosterUpdate \/ Pump \/ Timer
    \/ \E g \in Guids : Ready(g)
    \/ Complete(FALSE)

SpecMatchesGuid == \A g \in Guids : specs[g] = 0 \/ (g \in Present(slots) /\ specs[g] = g)
ReadableReadyApplied == due # 0 => specs[due] = due
LateReadyIgnored == late # 0 => pending = late
RetryRemainsPossible ==
    /\ pending # 0 => pending \in Unknown
    /\ pending = 0 /\ ~cooldown /\ Unknown # {} => Waiting = Unknown /\ ENABLED Pump
NoRetryStarvation ==
    pending = 0 /\ ~cooldown /\ Waiting # {} /\ skipped # {} => Candidate \in skipped
====
