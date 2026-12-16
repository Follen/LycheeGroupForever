---- MODULE StableResultsFsm ----
EXTENDS Naturals, FiniteSets, Sequences

CONSTANT Mutation
VARIABLES visibleOrder, nativeLive, cachedLive, matches, blocked, delisted,
          partyFactsHeld, mismatch, prefixLost, invalidAppend, missedRead

Listings == {1, 2, 3}
IDs(s) == {s[i] : i \in 1..Len(s)}
Ordered(ids) == SelectSeq(<<1, 2, 3>>, LAMBDA id : id \in ids)
Toggle(ids, id) == IF id \in ids THEN ids \ {id} ELSE ids \cup {id}
Eligible(live, accepted) == (live \cap accepted) \ blocked
Prefix(a, b) == Len(a) <= Len(b) /\ SubSeq(b, 1, Len(a)) = a

Init ==
    /\ nativeLive \in SUBSET Listings
    /\ matches \in SUBSET Listings
    /\ blocked \in {{}, {3}}
    /\ visibleOrder = <<>>
    /\ cachedLive = {}
    /\ delisted = {}
    /\ partyFactsHeld = {}
    /\ mismatch = {}
    /\ prefixLost = FALSE
    /\ invalidAppend = FALSE
    /\ missedRead = FALSE

NativeChange ==
    /\ \E id \in Listings : nativeLive' = Toggle(nativeLive, id)
    /\ UNCHANGED <<visibleOrder, cachedLive, matches, blocked, delisted, partyFactsHeld,
                   mismatch, prefixLost, invalidAppend, missedRead>>

Rebuild(live) ==
    /\ cachedLive' = live
    /\ visibleOrder' = Ordered(Eligible(live, matches))
    /\ delisted' = {}
    /\ partyFactsHeld' = live
    /\ mismatch' = {}
    /\ UNCHANGED <<nativeLive, matches, blocked, prefixLost, invalidAppend>>

ExplicitSearchRefresh == Rebuild(nativeLive) /\ UNCHANGED missedRead
ExplicitFilterRedraw == Rebuild(cachedLive) /\ UNCHANGED missedRead

LiveOrder(kind, live, accepted) ==
    LET surviving == SelectSeq(visibleOrder, LAMBDA id : id \in live)
        allowed == IF Mutation = "ignore-blocked-case" THEN live \cap accepted ELSE Eligible(live, accepted)
        additions == Ordered(allowed \ IDs(surviving))
        normal == surviving \o additions
    IN CASE Mutation = "keep-delisted-placeholder" /\ kind = "pending" ->
                visibleOrder \o Ordered(allowed \ IDs(visibleOrder))
         [] Mutation = "reorder-on-pending-update" /\ kind = "pending" ->
                [i \in 1..Len(normal) |-> normal[Len(normal) - i + 1]]
         [] Mutation = "full-refresh-on-background-event" /\ kind = "background" -> Ordered(allowed)
         [] Mutation = "rebuild-on-social-event" /\ kind = "decorate" -> Ordered(allowed)
         [] Mutation = "remove-mismatch-on-role-update" /\ kind = "decorate" ->
                SelectSeq(normal, LAMBDA id : id \notin live \/ id \in accepted)
         [] Mutation = "prepend-append-row" -> additions \o surviving
         [] Mutation = "duplicate-append-row" -> normal \o additions
         [] Mutation = "append-blocked-row" -> normal \o Ordered(live \cap blocked)
         [] Mutation = "append-delisted-row" -> normal \o Ordered((Listings \ live) \ IDs(visibleOrder))
         [] Mutation = "omit-eligible-row" -> surviving
         [] OTHER -> normal

PublishStable(kind, live, accepted) ==
    LET surviving == SelectSeq(visibleOrder, LAMBDA id : id \in live)
        nextOrder == LiveOrder(kind, live, accepted)
        nextLiveOrder == SelectSeq(nextOrder, LAMBDA id : id \in live)
    IN /\ cachedLive' = live
       /\ matches' = accepted
       /\ visibleOrder' = nextOrder
       /\ delisted' = IDs(nextOrder) \ live
       /\ partyFactsHeld' = IF Mutation = "leak-party-facts-on-delist" THEN partyFactsHeld \cup live ELSE live
       /\ mismatch' = IF Mutation = "skip-mismatch-update"
                         \/ (kind = "members" /\ Mutation = "skip-members-mismatch") THEN mismatch
                      ELSE (IDs(nextOrder) \cap live) \ accepted
       /\ prefixLost' = ~Prefix(surviving, nextLiveOrder)
       /\ invalidAppend' = \E i \in (Len(surviving) + 1)..Len(nextOrder) :
              nextOrder[i] \notin Eligible(live, accepted) \ IDs(surviving)
              /\ nextOrder[i] \notin IDs(visibleOrder)
       /\ UNCHANGED <<nativeLive, blocked>>

LivePendingUpdate ==
    /\ \E id \in cachedLive \cup delisted :
        LET live == IF id \in nativeLive THEN cachedLive ELSE cachedLive \ {id}
        IN PublishStable("pending", live, matches)
    /\ UNCHANGED missedRead

LiveMemberCountChange ==
    /\ \E id \in cachedLive \cap nativeLive : PublishStable("members", cachedLive, Toggle(matches, id))
    /\ UNCHANGED missedRead

LiveDecorationRefresh ==
    /\ \E accepted \in {matches} \cup {Toggle(matches, id) : id \in Listings} :
           PublishStable("decorate", cachedLive, accepted)
    /\ UNCHANGED missedRead

BackgroundLive == nativeLive

LiveBackgroundRefresh ==
    /\ IF visibleOrder = <<>> THEN Rebuild(BackgroundLive)
       ELSE PublishStable("background", BackgroundLive, matches)
    /\ UNCHANGED missedRead

CombinedBackgroundDecoration ==
    /\ visibleOrder # <<>>
    /\ LET live == IF Mutation = "drop-bg-read-on-combined-flush" THEN cachedLive ELSE BackgroundLive
       IN \E id \in Listings : PublishStable("decorate", live, Toggle(matches, id))
    /\ missedRead' = (cachedLive' # BackgroundLive)

CombinedBackgroundRebuild ==
    /\ Rebuild(IF Mutation = "drop-bg-read-on-rebuild" THEN cachedLive ELSE BackgroundLive)
    /\ missedRead' = (cachedLive' # BackgroundLive)

Next ==
    \/ NativeChange
    \/ ExplicitSearchRefresh
    \/ ExplicitFilterRedraw
    \/ LivePendingUpdate
    \/ LiveDecorationRefresh
    \/ LiveMemberCountChange
    \/ LiveBackgroundRefresh
    \/ CombinedBackgroundDecoration
    \/ CombinedBackgroundRebuild

Solo(one, beacon) == one /\ (~beacon \/ Mutation = "solo-beacon")
Intent(one, beacon) == IF Solo(one, beacon) THEN {"solo"}
                       ELSE IF beacon THEN {"team", "lychee"} ELSE {"team"}

LevelBefore(a, b, flipped) ==
    IF flipped /\ Mutation # "ignore-level-direction" THEN a < b ELSE a > b

LevelSortReverses ==
    \A a, b \in IDs(visibleOrder) : a # b => (LevelBefore(a, b, FALSE) <=> LevelBefore(b, a, TRUE))

StableOrderOnLiveUpdates == ~prefixLost
OnlyEligibleAppends == ~invalidAppend
EligibleRowsVisible == Eligible(cachedLive, matches) \subseteq IDs(visibleOrder)
CombinedReadsNativeResults == ~missedRead
MismatchExact == mismatch = (IDs(visibleOrder) \cap cachedLive) \ matches
DelistedReleasesPartyFacts == (Listings \ cachedLive) \cap partyFactsHeld = {}
NoDelistedVisible == delisted = {}
NoOrphanOrDuplicateVisible == Cardinality(IDs(visibleOrder)) = Len(visibleOrder)

RecruitIsTeam == \A id \in IDs(visibleOrder) : Intent(id = 1, TRUE) = {"team", "lychee"}
====
