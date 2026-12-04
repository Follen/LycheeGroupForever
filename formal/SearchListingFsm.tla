---- MODULE SearchListingFsm ----
EXTENDS Naturals, FiniteSets

CONSTANTS Mutation, ResetBrowseBackoff
VARIABLES search, listing

SearchRequests == {1, 2, 3}
ListingRequests == {1, 2}
Categories == {2, 114}
Providers == {"Legacy", "Discord"}

Init ==
    /\ search = [category |-> 0, phase |-> "idle", inFlight |-> {}, pending |-> {},
                 drain |-> FALSE, retry |-> FALSE, failures |-> 0, afterExit |-> FALSE]
    /\ \E provider \in Providers:
        listing = [pending |-> 0, phase |-> "idle", status |-> "none", timer |-> {},
                   provider |-> provider, previous |-> provider]

EndBrowse(category) ==
    /\ LET resetsBackoff == ResetBrowseBackoff /\ Mutation # "keep-backoff-on-exit"
       IN search' = [search EXCEPT !.category = category, !.phase = "idle", !.inFlight = {},
                     !.drain = @ \/ search.inFlight # {},
                     !.pending = IF Mutation = "keep-pending-on-exit" THEN @ ELSE {},
                     !.failures = IF resetsBackoff THEN 0 ELSE @,
                     !.retry = IF resetsBackoff THEN FALSE ELSE @,
                     !.afterExit = TRUE]
    /\ UNCHANGED listing

LeaveSearchPage == search.category # 0 /\ EndBrowse(0)
SelectCategory == \E category \in Categories \ {search.category}: EndBrowse(category)

StartFromClick ==
    /\ search.category \in Categories
    /\ \E request \in SearchRequests \ search.inFlight:
        LET blocked == search.drain \/ (search.inFlight # {} /\ Mutation # "skip-search-inflight-guard")
        IN IF blocked \/ search.retry
           THEN search' = [search EXCEPT !.pending = IF Mutation = "append-pending-search"
                                                      THEN @ \cup {request} ELSE {request},
                                         !.phase = IF blocked THEN @ ELSE "throttled",
                                         !.afterExit = FALSE]
           ELSE search' = [search EXCEPT !.inFlight = @ \cup {request}, !.pending = {},
                                         !.phase = "searching", !.afterExit = FALSE]
    /\ UNCHANGED listing

SearchCompletes ==
    /\ search.inFlight # {}
    /\ search' = [search EXCEPT !.inFlight = {}, !.phase = "done",
                 !.retry = FALSE, !.failures = 0, !.afterExit = FALSE]
    /\ UNCHANGED listing

SearchFails ==
    /\ search.inFlight # {}
    /\ search' = [search EXCEPT !.inFlight = {}, !.phase = "failed", !.afterExit = FALSE]
    /\ UNCHANGED listing

SearchThrottled ==
    /\ search.inFlight # {}
    /\ search' = [search EXCEPT !.inFlight = {}, !.phase = "throttled", !.retry = TRUE,
                  !.failures = IF @ < 5 THEN @ + 1 ELSE @,
                  !.pending = IF @ = {} THEN search.inFlight ELSE @, !.afterExit = FALSE]
    /\ UNCHANGED listing

DrainEnds ==
    /\ search.drain
    /\ search' = [search EXCEPT !.drain = FALSE]
    /\ UNCHANGED listing

RetryDelayElapses ==
    /\ search.retry
    /\ search' = [search EXCEPT !.retry = FALSE]
    /\ UNCHANGED listing

SubmitListing ==
    /\ listing.pending = 0
    /\ \E request \in ListingRequests, provider \in Providers:
        listing' = [listing EXCEPT !.pending = request, !.phase = "calling", !.status = "none",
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
    \/ LeaveSearchPage
    \/ SelectCategory
    \/ StartFromClick
    \/ SearchCompletes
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

SearchQueueBound == Cardinality(search.inFlight) <= 1 /\ Cardinality(search.pending) <= 1
BrowseExitDropsPending == search.afterExit =>
    search.pending = {} /\ search.inFlight = {} /\ search.phase = "idle"
BrowseExitClearsBackoff == search.afterExit => ~search.retry /\ search.failures = 0
VoiceRolledBackOnRejection == listing.phase = "rejected" => listing.provider = listing.previous
ListingTimeoutCleared == listing.timer = (IF listing.phase = "waiting" THEN {listing.pending} ELSE {})

====
