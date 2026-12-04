---- MODULE LoaderLifecycle ----
EXTENDS Naturals, FiniteSets

CONSTANT Mutation
VARIABLES module, phase, loads, candidate, waiters, queued, delivered,
          wake, registered, dispatch, pruned

Active == "LFG_LIST_ACTIVE_ENTRY_UPDATE"
Descriptors(m) == IF m = "group" THEN {Active}
                 ELSE {"PARTY_INVITE_REQUEST", "GROUP_ROSTER_UPDATE"}
Terminal == phase \in {"ready", "failed"}

Init ==
    /\ module \in {"group", "notes"}
    /\ phase = "unloaded"
    /\ loads = 0
    /\ candidate = FALSE
    /\ waiters = {}
    /\ queued = {}
    /\ delivered = {}
    /\ wake = Descriptors(module)
    /\ registered = wake \cup {Active}
    /\ dispatch = "none"
    /\ pruned = FALSE

OnModuleReady ==
    \E w \in {1, 2} \ waiters:
        /\ phase # "failed"
        /\ waiters' = waiters \cup {w}
        /\ queued' = IF phase = "ready" THEN queued ELSE queued \cup {w}
        /\ delivered' = IF phase = "ready" THEN delivered \cup {w} ELSE delivered
        /\ UNCHANGED <<module, phase, loads, candidate, wake, registered, dispatch, pruned>>

BeginLoad ==
    /\ phase = "unloaded"
    /\ phase' = "loading"
    /\ candidate' = FALSE

EnsureModule ==
    /\ dispatch = "none"
    /\ BeginLoad
    /\ loads' = loads + 1
    /\ UNCHANGED <<module, waiters, queued, delivered, wake, registered, dispatch, pruned>>

LoadDefersWhileAlreadyLoading ==
    /\ dispatch = "none"
    /\ phase = "unloaded"
    /\ UNCHANGED <<module, phase, loads, candidate, waiters, queued, delivered,
                   wake, registered, dispatch, pruned>>

ReentrantEnsureModule ==
    /\ phase = "loading"
    /\ loads < 2
    /\ loads' = IF Mutation = "skip-loading-guard" THEN loads + 1 ELSE loads
    /\ UNCHANGED <<module, phase, candidate, waiters, queued, delivered,
                   wake, registered, dispatch, pruned>>

MarkReadyDuringLoad ==
    /\ phase = "loading"
    /\ candidate' = TRUE
    /\ UNCHANGED <<module, phase, loads, waiters, queued, delivered, wake, registered, dispatch, pruned>>

Ready ==
    /\ phase' = "ready"
    /\ delivered' = IF Mutation = "skip-ready-emit" THEN delivered ELSE delivered \cup queued
    /\ queued' = IF Mutation = "skip-ready-owner-cleanup" THEN queued ELSE {}
    /\ candidate' = FALSE

MarkReadyBeforeLoad ==
    /\ phase = "unloaded"
    /\ dispatch = "none"
    /\ Ready
    /\ UNCHANGED <<module, loads, waiters, wake, registered, dispatch, pruned>>

LoadReturnsReady ==
    /\ phase = "loading"
    /\ loads > 0
    /\ Ready
    /\ UNCHANGED <<module, loads, waiters, wake, registered, dispatch, pruned>>

LoadReturnsFailed ==
    /\ phase = "loading"
    /\ loads > 0
    /\ phase' = "failed"
    /\ queued' = IF Mutation = "skip-failed-owner-cleanup" THEN queued ELSE {}
    /\ candidate' = FALSE
    /\ UNCHANGED <<module, loads, waiters, delivered, wake, registered, dispatch, pruned>>

WakeModulesStartsLoad ==
    /\ dispatch = "none"
    /\ wake # {}
    /\ BeginLoad
    /\ \E event \in wake: dispatch' = event
    /\ loads' = loads + 1
    /\ UNCHANGED <<module, waiters, queued, delivered, wake, registered, pruned>>

WakeModulesJustDispatches ==
    /\ dispatch = "none"
    /\ \E event \in wake: dispatch' = event
    /\ UNCHANGED <<module, phase, loads, candidate, waiters, queued, delivered,
                   wake, registered, pruned>>

PruneWake ==
    /\ dispatch # "none"
    /\ phase # "loading"
    /\ pruned' = Terminal
    /\ wake' = IF Terminal /\ Mutation # "skip-wake-prune" THEN {} ELSE wake
    /\ registered' = wake' \cup (IF Terminal /\ Mutation = "unregister-active-event"
                                THEN {} ELSE {Active})
    /\ dispatch' = "none"
    /\ UNCHANGED <<module, phase, loads, candidate, waiters, queued, delivered>>

Next ==
    \/ OnModuleReady
    \/ EnsureModule
    \/ LoadDefersWhileAlreadyLoading
    \/ ReentrantEnsureModule
    \/ MarkReadyDuringLoad
    \/ MarkReadyBeforeLoad
    \/ LoadReturnsReady
    \/ LoadReturnsFailed
    \/ WakeModulesStartsLoad
    \/ WakeModulesJustDispatches
    \/ PruneWake

NoDuplicateLoad == loads <= 1
NoStrandedWaiters ==
    /\ Terminal => queued = {}
    /\ phase = "ready" => delivered = waiters
    /\ phase = "failed" => delivered = {}
WakePrunedAfterDispatch ==
    /\ pruned => wake = {}
    /\ registered = wake \cup {Active}

====
