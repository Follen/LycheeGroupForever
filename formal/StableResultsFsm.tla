---- MODULE StableResultsFsm ----
EXTENDS Naturals, FiniteSets, Sequences

CONSTANTS Mutation
VARIABLES visibleOrder, delisted, partyFactsHeld, nativeLive, notifiedDelist, rowAlphaDimmed, badInteraction, orderShiftedOnLiveUpdate, resurrectedDelisted

Listings == {1, 2, 3}

InSeq(s, x) == \E i \in 1..Len(s) : s[i] = x

RemoveFromSeq(s, x) ==
    SelectSeq(s, LAMBDA e : e # x)

ReverseSeq(s) ==
    [i \in 1..Len(s) |-> s[Len(s) - i + 1]]

Init ==
    /\ visibleOrder = <<>>
    /\ delisted = [id \in Listings |-> FALSE]
    /\ partyFactsHeld = [id \in Listings |-> FALSE]
    /\ nativeLive \in [Listings -> BOOLEAN]
    /\ notifiedDelist = {}
    /\ rowAlphaDimmed = [id \in Listings |-> FALSE]
    /\ badInteraction = FALSE
    /\ orderShiftedOnLiveUpdate = FALSE
    /\ resurrectedDelisted = FALSE

ExplicitSearchRefresh ==
    \E nextOrder \in {<<>>, <<1>>, <<2>>, <<1, 2>>, <<2, 1>>, <<1, 2, 3>>, <<3, 2, 1>>} :
        /\ \A i \in 1..Len(nextOrder) : nativeLive[nextOrder[i]]
        /\ visibleOrder' = nextOrder
        /\ delisted' = [id \in Listings |-> FALSE]
        /\ partyFactsHeld' = [id \in Listings |-> InSeq(nextOrder, id)]
        /\ notifiedDelist' = {}
        /\ rowAlphaDimmed' = IF Mutation = "skip-dim-reset-on-refresh"
                             THEN rowAlphaDimmed
                             ELSE [id \in Listings |-> FALSE]
        /\ UNCHANGED <<nativeLive, badInteraction, orderShiftedOnLiveUpdate, resurrectedDelisted>>

ExplicitFilterRedraw ==
    /\ \E id \in Listings : delisted[id]
    /\ LET nextOrder == SelectSeq(visibleOrder, LAMBDA id : ~delisted[id] /\ nativeLive[id])
       IN /\ visibleOrder' = nextOrder
          /\ delisted' = IF Mutation = "leave-orphan-delisted-on-redraw"
                         THEN delisted
                         ELSE [id \in Listings |-> FALSE]
          /\ partyFactsHeld' = [id \in Listings |-> IF InSeq(nextOrder, id) THEN partyFactsHeld[id] ELSE FALSE]
          /\ rowAlphaDimmed' = [id \in Listings |-> FALSE]
          /\ UNCHANGED <<nativeLive, notifiedDelist, badInteraction, orderShiftedOnLiveUpdate, resurrectedDelisted>>

NativeDelist ==
    \E id \in Listings :
        /\ nativeLive[id]
        /\ nativeLive' = [nativeLive EXCEPT ![id] = FALSE]
        /\ UNCHANGED <<visibleOrder, delisted, partyFactsHeld, notifiedDelist, rowAlphaDimmed, badInteraction, orderShiftedOnLiveUpdate, resurrectedDelisted>>

NativeRelist ==
    \E id \in Listings :
        /\ ~nativeLive[id]
        /\ nativeLive' = [nativeLive EXCEPT ![id] = TRUE]
        /\ UNCHANGED <<visibleOrder, delisted, partyFactsHeld, notifiedDelist, rowAlphaDimmed, badInteraction, orderShiftedOnLiveUpdate, resurrectedDelisted>>

LivePendingUpdate ==
    \E id \in Listings :
        /\ InSeq(visibleOrder, id)
        /\ IF delisted[id] THEN
               IF Mutation = "resurrect-delisted-row" /\ nativeLive[id] THEN
                   /\ delisted' = [delisted EXCEPT ![id] = FALSE]
                   /\ rowAlphaDimmed' = [rowAlphaDimmed EXCEPT ![id] = FALSE]
                   /\ resurrectedDelisted' = TRUE
                   /\ UNCHANGED <<visibleOrder, partyFactsHeld, nativeLive, notifiedDelist, badInteraction, orderShiftedOnLiveUpdate>>
               ELSE
                   UNCHANGED <<visibleOrder, delisted, partyFactsHeld, nativeLive, notifiedDelist, rowAlphaDimmed, badInteraction, orderShiftedOnLiveUpdate, resurrectedDelisted>>
           ELSE IF ~nativeLive[id] THEN
               IF Mutation = "remove-delisted-on-pending" THEN
                   /\ visibleOrder' = RemoveFromSeq(visibleOrder, id)
                   /\ partyFactsHeld' = [partyFactsHeld EXCEPT ![id] = FALSE]
                   /\ notifiedDelist' = notifiedDelist \cup {id}
                   /\ orderShiftedOnLiveUpdate' = TRUE
                   /\ UNCHANGED <<delisted, nativeLive, rowAlphaDimmed, badInteraction, resurrectedDelisted>>
               ELSE
                   /\ delisted' = [delisted EXCEPT ![id] = TRUE]
                   /\ partyFactsHeld' = IF Mutation = "leak-party-facts-on-delist"
                                        THEN partyFactsHeld
                                        ELSE [partyFactsHeld EXCEPT ![id] = FALSE]
                   /\ notifiedDelist' = notifiedDelist \cup {id}
                   /\ rowAlphaDimmed' = [rowAlphaDimmed EXCEPT ![id] = TRUE]
                   /\ UNCHANGED <<visibleOrder, nativeLive, badInteraction, orderShiftedOnLiveUpdate, resurrectedDelisted>>
           ELSE
               IF Mutation = "reorder-on-pending-update" /\ Len(visibleOrder) > 1 THEN
                   /\ visibleOrder' = ReverseSeq(visibleOrder)
                   /\ orderShiftedOnLiveUpdate' = TRUE
                   /\ UNCHANGED <<delisted, partyFactsHeld, nativeLive, notifiedDelist, rowAlphaDimmed, badInteraction, resurrectedDelisted>>
               ELSE
                   UNCHANGED <<visibleOrder, delisted, partyFactsHeld, nativeLive, notifiedDelist, rowAlphaDimmed, badInteraction, orderShiftedOnLiveUpdate, resurrectedDelisted>>

LiveBackgroundRefresh ==
    IF visibleOrder = <<>> THEN
        ExplicitSearchRefresh
    ELSE IF Mutation = "full-refresh-on-background-event" /\ \E i \in 1..Len(visibleOrder) : ~nativeLive[visibleOrder[i]] THEN
        LET nextOrder == SelectSeq(visibleOrder, LAMBDA id : nativeLive[id])
        IN /\ visibleOrder' = nextOrder
           /\ delisted' = [id \in Listings |-> FALSE]
           /\ partyFactsHeld' = [id \in Listings |-> IF InSeq(nextOrder, id) THEN partyFactsHeld[id] ELSE FALSE]
           /\ rowAlphaDimmed' = [id \in Listings |-> FALSE]
           /\ orderShiftedOnLiveUpdate' = TRUE
           /\ UNCHANGED <<nativeLive, notifiedDelist, badInteraction, resurrectedDelisted>>
    ELSE
        LET newlyDelisted == {id \in Listings : InSeq(visibleOrder, id) /\ ~delisted[id] /\ ~nativeLive[id]}
        IN /\ delisted' = [id \in Listings |-> delisted[id] \/ (id \in newlyDelisted)]
           /\ partyFactsHeld' = [id \in Listings |-> IF id \in newlyDelisted /\ Mutation # "leak-party-facts-on-delist"
                                                     THEN FALSE ELSE partyFactsHeld[id]]
           /\ notifiedDelist' = notifiedDelist \cup newlyDelisted
           /\ rowAlphaDimmed' = [id \in Listings |-> rowAlphaDimmed[id] \/ (id \in newlyDelisted)]
           /\ UNCHANGED <<visibleOrder, nativeLive, badInteraction, orderShiftedOnLiveUpdate, resurrectedDelisted>>

UserInteract ==
    \E id \in Listings :
        /\ InSeq(visibleOrder, id)
        /\ IF delisted[id] THEN
               /\ Mutation = "allow-click-delisted-row"
               /\ badInteraction' = TRUE
               /\ UNCHANGED <<visibleOrder, delisted, partyFactsHeld, nativeLive, notifiedDelist, rowAlphaDimmed, orderShiftedOnLiveUpdate, resurrectedDelisted>>
           ELSE
               UNCHANGED <<visibleOrder, delisted, partyFactsHeld, nativeLive, notifiedDelist, rowAlphaDimmed, badInteraction, orderShiftedOnLiveUpdate, resurrectedDelisted>>

Next ==
    \/ ExplicitSearchRefresh
    \/ ExplicitFilterRedraw
    \/ NativeDelist
    \/ NativeRelist
    \/ LivePendingUpdate
    \/ LiveBackgroundRefresh
    \/ UserInteract

StableOrderOnLiveUpdates == ~orderShiftedOnLiveUpdate

DelistedReleasesPartyFacts ==
    \A id \in Listings : delisted[id] => ~partyFactsHeld[id]

DelistedMonotonicUntilRefresh == ~resurrectedDelisted

NoDelistedInteraction == ~badInteraction

VisibleMatchesDimmedState ==
    \A i \in 1..Len(visibleOrder) : rowAlphaDimmed[visibleOrder[i]] = delisted[visibleOrder[i]]

NoOrphanOrDuplicateVisible ==
    /\ \A i, j \in 1..Len(visibleOrder) : i # j => visibleOrder[i] # visibleOrder[j]
    /\ \A id \in Listings : delisted[id] => InSeq(visibleOrder, id)

====
