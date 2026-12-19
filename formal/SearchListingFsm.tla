---- MODULE SearchListingFsm ----
EXTENDS Naturals, FiniteSets

CONSTANTS Mutation, ResetBrowseBackoff
VARIABLES search, listing

SearchRequests == {1, 2, 3}
ListingRequests == {1, 2}
Categories == {2, 114}
Providers == {"Legacy", "Discord"}

Init ==
    /\ search = [category |-> 0, phase |-> "idle", attached |-> FALSE,
                 resultsRetained |-> FALSE, watchingResults |-> FALSE,
                 flushPending |-> FALSE, stale |-> FALSE, lockedEmpty |-> FALSE, statusNotified |-> FALSE,
                 inFlight |-> {}, pending |-> {},
                 drain |-> FALSE, retry |-> FALSE, failures |-> 0, afterExit |-> FALSE]
    /\ \E provider \in Providers:
        listing = [pending |-> 0, phase |-> "idle", status |-> "none", timer |-> {},
                   self |-> FALSE, beacon |-> TRUE, provider |-> provider, previous |-> provider]

EndBrowse(category, isAttached) ==
    /\ LET resetsBackoff == ResetBrowseBackoff /\ Mutation # "keep-backoff-on-exit"
           retained == Mutation = "keep-results-on-category-switch" /\ isAttached /\ search.resultsRetained
       IN search' = [search EXCEPT !.category = category, !.phase = "idle", !.attached = isAttached, !.lockedEmpty = FALSE, !.statusNotified = FALSE,
                     !.resultsRetained = retained, !.watchingResults = FALSE,
                     !.flushPending = FALSE, !.stale = FALSE, !.inFlight = {},
                     !.drain = @ \/ search.inFlight # {},
                     !.pending = IF Mutation = "keep-pending-on-exit" THEN @ ELSE {},
                     !.failures = IF resetsBackoff THEN 0 ELSE @,
                     !.retry = IF resetsBackoff THEN FALSE ELSE @,
                     !.afterExit = TRUE]
    /\ UNCHANGED listing

EnterSearchPage ==
    /\ ~search.attached
    /\ IF search.phase = "done" /\ search.category \in Categories
       THEN search' = [search EXCEPT !.attached = TRUE, !.watchingResults = TRUE,
                       !.lockedEmpty = FALSE, !.statusNotified = FALSE,
                       !.flushPending = IF search.stale /\ Mutation # "drop-flush-on-suspend-without-resume"
                                        THEN TRUE ELSE search.flushPending,
                       !.stale = FALSE, !.afterExit = FALSE]
       ELSE \E category \in Categories:
                search' = [search EXCEPT !.category = category, !.phase = "idle", !.attached = TRUE,
                           !.resultsRetained = FALSE, !.watchingResults = FALSE,
                           !.flushPending = FALSE, !.stale = FALSE, !.afterExit = FALSE]
    /\ UNCHANGED listing

LeaveSearchPage ==
    /\ search.attached
    /\ IF search.phase = "done" /\ search.inFlight = {}
       THEN /\ LET resetsBackoff == ResetBrowseBackoff /\ Mutation # "keep-backoff-on-exit"
               IN search' = [search EXCEPT !.attached = FALSE,
                             !.watchingResults = (Mutation = "keep-results-watching-on-exit"),
                             !.flushPending = FALSE, !.stale = TRUE,
                             !.pending = IF Mutation = "keep-pending-on-exit" THEN @ ELSE {},
                             !.failures = IF resetsBackoff THEN 0 ELSE @,
                             !.retry = IF resetsBackoff THEN FALSE ELSE @,
                             !.afterExit = TRUE]
            /\ UNCHANGED listing
       ELSE EndBrowse(0, FALSE)

SelectCategory ==
    /\ search.attached
    /\ \E category \in Categories \ {search.category}: EndBrowse(category, TRUE)

StartFromClick ==
    /\ search.attached
    /\ search.category \in Categories
    /\ \E request \in SearchRequests \ search.inFlight:
        LET blocked == search.drain \/ (search.inFlight # {} /\ Mutation # "skip-search-inflight-guard")
        IN IF blocked \/ search.retry
           THEN search' = [search EXCEPT !.pending = IF Mutation = "append-pending-search"
                                                      THEN @ \cup {request} ELSE {request},
                                         !.phase = IF blocked THEN "searching" ELSE "throttled",
                                         !.resultsRetained = IF blocked THEN @ ELSE FALSE,
                                         !.watchingResults = IF blocked THEN @ ELSE FALSE,
                                         !.flushPending = IF blocked THEN @ ELSE FALSE,
                                         !.stale = IF blocked THEN @ ELSE FALSE,
                                         !.afterExit = FALSE]
           ELSE search' = [search EXCEPT !.inFlight = @ \cup {request}, !.pending = {},
                                         !.phase = "searching", !.resultsRetained = FALSE,
                                         !.lockedEmpty = FALSE, !.statusNotified = FALSE,
                                         !.watchingResults = FALSE, !.flushPending = FALSE,
                                         !.stale = FALSE, !.afterExit = FALSE]
    /\ UNCHANGED listing

ContinuePending ==
    /\ search.pending # {}
    /\ search.inFlight # {} \/ search.drain
    /\ search' = [search EXCEPT !.drain = FALSE, !.inFlight = IF Mutation = "strand-pending" THEN {} ELSE search.pending,
                   !.pending = {}, !.phase = "searching", !.afterExit = FALSE]
    /\ UNCHANGED listing

SearchCompletes ==
    /\ search.pending = {}
    /\ search.inFlight # {}
    /\ search' = [search EXCEPT !.inFlight = {}, !.phase = "done", !.lockedEmpty = FALSE,
                 !.resultsRetained = FALSE, !.watchingResults = search.attached,
                 !.flushPending = search.attached, !.stale = ~search.attached,
                 !.retry = FALSE, !.failures = 0, !.afterExit = FALSE]
    /\ UNCHANGED listing

FlushResults ==
    /\ search.attached
    /\ search.phase = "done"
    /\ search.flushPending
    /\ search' = [search EXCEPT !.flushPending = FALSE, !.resultsRetained = TRUE, !.stale = FALSE, !.lockedEmpty = FALSE]
    /\ UNCHANGED listing

LockdownDuringFlush ==
    /\ search.attached /\ search.phase = "done" /\ search.flushPending
    /\ search' = [search EXCEPT !.flushPending = (Mutation = "keep-pending-on-lockdown"), !.stale = FALSE,
                   !.resultsRetained = (Mutation = "keep-rows-on-lockdown" /\ @),
                   !.lockedEmpty = TRUE, !.statusNotified = (Mutation # "omit-lockdown-notify")]
    /\ UNCHANGED listing

SearchFails ==
    /\ search.pending = {}
    /\ search.inFlight # {}
    /\ search' = [search EXCEPT !.inFlight = {}, !.phase = "failed",
                 !.resultsRetained = FALSE, !.watchingResults = FALSE,
                 !.flushPending = FALSE, !.stale = FALSE, !.afterExit = FALSE]
    /\ UNCHANGED listing

SearchThrottled ==
    /\ search.inFlight # {}
    /\ search' = [search EXCEPT !.inFlight = {}, !.phase = "throttled",
                  !.resultsRetained = FALSE, !.watchingResults = FALSE,
                  !.flushPending = FALSE, !.stale = FALSE, !.retry = TRUE,
                  !.failures = IF @ < 5 THEN @ + 1 ELSE @,
                  !.pending = IF @ = {} THEN search.inFlight ELSE @, !.afterExit = FALSE]
    /\ UNCHANGED listing

DrainEnds ==
    /\ search.pending = {}
    /\ search.drain
    /\ search' = [search EXCEPT !.drain = FALSE]
    /\ UNCHANGED listing

RetryDelayElapses ==
    /\ search.retry
    /\ search' = [search EXCEPT !.retry = FALSE]
    /\ UNCHANGED listing

SubmitListing ==
    /\ listing.pending = 0
    /\ \E request \in ListingRequests, provider \in Providers, solo \in BOOLEAN:
        listing' = [listing EXCEPT !.pending = request, !.phase = "calling", !.status = "none",
                    !.self = solo, !.beacon = ~solo \/ Mutation = "self-beacon",
                    !.previous = listing.provider, !.provider = provider]
    /\ UNCHANGED search

RecordSynchronousListingEvent ==
    /\ listing.phase = "calling"
    /\ \E status \in {"confirmed", "failed"}:
        listing' = [listing EXCEPT !.status = status]
    /\ UNCHANGED search

RejectListingSynchronously ==
    /\ listing.phase = "calling"
    /\ listing' = [listing EXCEPT !.pending = 0, !.phase = "rejected",
                   !.provider = IF Mutation = "skip-voice-rollback" THEN @ ELSE listing.previous]
    /\ UNCHANGED search

AcceptAndFinishListing ==
    /\ listing.phase = "calling"
    /\ listing.status = "confirmed"
    /\ listing' = [listing EXCEPT !.pending = 0, !.phase = "finished"]
    /\ UNCHANGED search

AcceptAndArmListingTimeout ==
    /\ listing.phase = "calling"
    /\ listing.status = "none"
    /\ listing' = [listing EXCEPT !.phase = "waiting", !.timer = @ \cup {listing.pending}]
    /\ UNCHANGED search

FinishListing ==
    /\ listing.phase = "waiting"
    /\ listing' = [listing EXCEPT !.pending = 0, !.phase = "finished",
                    !.timer = IF Mutation = "omit-listing-timer-cancel" THEN @ ELSE @ \ {listing.pending}]
    /\ UNCHANGED search

Next ==
    \/ EnterSearchPage
    \/ LeaveSearchPage
    \/ SelectCategory
    \/ StartFromClick
    \/ ContinuePending
    \/ SearchCompletes
    \/ FlushResults
    \/ LockdownDuringFlush
    \/ SearchFails
    \/ SearchThrottled
    \/ DrainEnds
    \/ RetryDelayElapses
    \/ SubmitListing
    \/ RecordSynchronousListingEvent
    \/ RejectListingSynchronously
    \/ AcceptAndFinishListing
    \/ AcceptAndArmListingTimeout
    \/ FinishListing

SearchHasWork == search.phase = "searching" => (search.inFlight # {} \/ (search.drain /\ search.pending # {}))
SearchQueueBound == Cardinality(search.inFlight) <= 1 /\ Cardinality(search.pending) <= 1
BrowseExitDropsPending == search.afterExit =>
    search.pending = {} /\ search.inFlight = {} /\ ~search.flushPending /\ (search.phase = "idle" \/ search.phase = "done")
BrowseExitClearsBackoff == search.afterExit => ~search.retry /\ search.failures = 0
DetachedSearchIdle == ~search.attached => ~search.watchingResults /\ ~search.flushPending /\ search.inFlight = {} /\ search.pending = {}
RetainedResultsMatchDone == search.resultsRetained => (search.phase = "done" /\ search.category \in Categories)
DoneAttachedHasResultsOrFlush == (search.attached /\ search.phase = "done") => (search.resultsRetained \/ search.flushPending \/ search.lockedEmpty)
LockdownFlushSettled == search.lockedEmpty => (~search.flushPending /\ ~search.resultsRetained /\ search.statusNotified)
UiStatus ==
    IF search.phase = "searching"
       \/ (search.phase = "done" /\ ~search.resultsRetained /\ search.flushPending /\ Mutation # "flash-empty-before-flush")
    THEN "searching"
    ELSE IF search.phase = "done" /\ ~search.resultsRetained THEN "empty"
    ELSE IF search.phase = "done" THEN "results"
    ELSE search.phase

NoFalseEmptyFlash ==
    (search.attached /\ search.phase = "done" /\ search.flushPending /\ ~search.resultsRetained) => UiStatus = "searching"
VoiceRolledBackOnRejection == listing.phase = "rejected" => listing.provider = listing.previous
ListingTimeoutCleared == listing.timer = (IF listing.phase = "waiting" THEN {listing.pending} ELSE {})

RecruitBeacon == listing.beacon = ~listing.self
====
