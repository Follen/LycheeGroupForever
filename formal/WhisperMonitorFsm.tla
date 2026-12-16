---- MODULE WhisperMonitorFsm ----
EXTENDS Integers, FiniteSets, Sequences

CONSTANTS Mutation
VARIABLES contacts, listingActive, canManage, whisperSubscribed, authorityWatched,
          status, order, msgCount, unreadCount, roster, applicants,
          chatLocked, replyKey, monotoneBroken, excludedCaptured

Senders == {"S1", "S2", "S3"}
MaxSenders == 2
MaxMessages == 2

vars == <<contacts, listingActive, canManage, whisperSubscribed, authorityWatched,
          status, order, msgCount, unreadCount, roster, applicants,
          chatLocked, replyKey, monotoneBroken, excludedCaptured>>

CanCapture == listingActive /\ canManage
EmptyStatus == [s \in Senders |-> "none"]
EmptyCounts == [s \in Senders |-> 0]

BumpFront(seq, x) == <<x>> \o SelectSeq(seq, LAMBDA y: y # x)
DropOldest(seq) == SubSeq(seq, 1, Len(seq) - 1)
Oldest(seq) == seq[Len(seq)]
UnreadDelta(old, new) == (IF new = "unread" THEN 1 ELSE 0) - (IF old = "unread" THEN 1 ELSE 0)

Init ==
    /\ contacts = "none"
    /\ listingActive = FALSE
    /\ canManage = FALSE
    /\ whisperSubscribed = FALSE
    /\ authorityWatched = FALSE
    /\ status = EmptyStatus
    /\ order = <<>>
    /\ msgCount = EmptyCounts
    /\ unreadCount = 0
    /\ roster = {}
    /\ applicants = {}
    /\ chatLocked = FALSE
    /\ replyKey = "none"
    /\ monotoneBroken = FALSE
    /\ excludedCaptured = FALSE

ApplyListingState(active, manage) ==
    LET managed == active /\ manage
        keepInbox == ~managed /\ Mutation = "keep-inbox-on-delist"
    IN /\ listingActive' = active
       /\ canManage' = managed
       /\ whisperSubscribed' = IF Mutation = "keep-whisper-events-when-inactive"
                               THEN (whisperSubscribed \/ managed)
                               ELSE managed \/ contacts # "none"
       /\ authorityWatched' = IF Mutation = "omit-authority-watch"
                              THEN FALSE
                              ELSE (active /\ ~managed)
       /\ IF managed \/ keepInbox
          THEN UNCHANGED <<status, order, msgCount, unreadCount, replyKey>>
          ELSE /\ status' = EmptyStatus
               /\ order' = <<>>
               /\ msgCount' = EmptyCounts
               /\ unreadCount' = 0
               /\ replyKey' = "none"
       /\ UNCHANGED <<roster, applicants, chatLocked, monotoneBroken, excludedCaptured>>

StartListingManaged ==
    /\ ~listingActive
    /\ ApplyListingState(TRUE, TRUE)

StartListingUnmanaged ==
    /\ ~listingActive
    /\ ApplyListingState(TRUE, FALSE)

GainLeader ==
    /\ listingActive /\ ~canManage /\ authorityWatched
    /\ ApplyListingState(TRUE, TRUE)

LoseLeader ==
    /\ listingActive /\ canManage
    /\ ApplyListingState(TRUE, FALSE)

EndListing ==
    /\ listingActive
    /\ ApplyListingState(FALSE, FALSE)

ToggleChatLock ==
    /\ chatLocked' = ~chatLocked
    /\ UNCHANGED <<listingActive, canManage, whisperSubscribed, authorityWatched,
                   status, order, msgCount, unreadCount, roster, applicants,
                   replyKey, monotoneBroken, excludedCaptured>>

RosterJoin(s) ==
    /\ s \notin roster
    /\ roster' = roster \cup {s}
    /\ IF CanCapture /\ status[s] # "none" /\ status[s] # "joined"
       THEN /\ status' = [status EXCEPT ![s] = "joined"]
            /\ unreadCount' = unreadCount + UnreadDelta(status[s], "joined")
       ELSE UNCHANGED <<status, unreadCount>>
    /\ UNCHANGED <<listingActive, canManage, whisperSubscribed, authorityWatched,
                   order, msgCount, applicants, chatLocked, replyKey, monotoneBroken, excludedCaptured>>

RosterLeave(s) ==
    /\ s \in roster
    /\ roster' = roster \ {s}
    /\ UNCHANGED <<listingActive, canManage, whisperSubscribed, authorityWatched,
                   status, order, msgCount, unreadCount, applicants, chatLocked,
                   replyKey, monotoneBroken, excludedCaptured>>

ToggleApplicant(s) ==
    /\ applicants' = IF s \in applicants THEN applicants \ {s} ELSE applicants \cup {s}
    /\ UNCHANGED <<listingActive, canManage, whisperSubscribed, authorityWatched,
                   status, order, msgCount, unreadCount, roster, chatLocked,
                   replyKey, monotoneBroken, excludedCaptured>>

ReceiveIncoming(s) ==
    /\ whisperSubscribed
    /\ CanCapture /\ ~chatLocked
    /\ s \notin roster
    /\ IF s \in applicants /\ Mutation = "drop-applicant-whisper"
       THEN /\ excludedCaptured' = TRUE
                 /\ UNCHANGED <<listingActive, canManage, whisperSubscribed, authorityWatched,
                                status, order, msgCount, unreadCount, roster, applicants,
                                chatLocked, replyKey, monotoneBroken>>
       ELSE IF status[s] = "none" /\ Len(order) = MaxSenders /\ Mutation # "skip-sender-cap"
            THEN LET victim == Oldest(order)
                     evictDelta == IF status[victim] = "unread" /\ Mutation # "skip-unread-decrement-on-evict"
                                   THEN -1 ELSE 0
                 IN /\ status' = [status EXCEPT ![victim] = "none", ![s] = "unread"]
                    /\ msgCount' = [msgCount EXCEPT ![victim] = 0, ![s] = 1]
                    /\ order' = <<s>> \o DropOldest(order)
                    /\ unreadCount' = unreadCount + evictDelta + 1
                    /\ replyKey' = IF replyKey = victim THEN "none" ELSE replyKey
                    /\ UNCHANGED <<listingActive, canManage, whisperSubscribed, authorityWatched,
                                   roster, applicants, chatLocked, monotoneBroken, excludedCaptured>>
            ELSE LET nextStatus == IF status[s] \in {"invited", "joined"} /\ Mutation # "reunread-invited-on-incoming"
                                   THEN status[s] ELSE "unread"
                 IN /\ status' = [status EXCEPT ![s] = nextStatus]
                    /\ msgCount' = [msgCount EXCEPT ![s] = IF @ < MaxMessages THEN @ + 1 ELSE MaxMessages]
                    /\ order' = BumpFront(order, s)
                    /\ unreadCount' = unreadCount + UnreadDelta(status[s], nextStatus)
                    /\ monotoneBroken' = (monotoneBroken \/ (status[s] \in {"invited", "joined"} /\ nextStatus = "unread"))
                    /\ UNCHANGED <<listingActive, canManage, whisperSubscribed, authorityWatched,
                                   roster, applicants, chatLocked, replyKey, excludedCaptured>>

ReceiveOutgoing(s) ==
    /\ whisperSubscribed
    /\ CanCapture /\ ~chatLocked
    /\ IF status[s] = "none"
       THEN IF Mutation = "create-thread-on-outgoing"
            THEN /\ excludedCaptured' = TRUE
                 /\ UNCHANGED <<listingActive, canManage, whisperSubscribed, authorityWatched,
                                status, order, msgCount, unreadCount, roster, applicants,
                                chatLocked, replyKey, monotoneBroken>>
            ELSE UNCHANGED vars
       ELSE LET nextStatus == IF status[s] = "unread" THEN "read" ELSE status[s]
            IN /\ status' = [status EXCEPT ![s] = nextStatus]
               /\ msgCount' = [msgCount EXCEPT ![s] = IF @ < MaxMessages THEN @ + 1 ELSE MaxMessages]
               /\ order' = BumpFront(order, s)
               /\ unreadCount' = unreadCount + UnreadDelta(status[s], nextStatus)
               /\ UNCHANGED <<listingActive, canManage, whisperSubscribed, authorityWatched,
                              roster, applicants, chatLocked, replyKey, monotoneBroken, excludedCaptured>>

OpenReply(s) ==
    /\ CanCapture
    /\ status[s] # "none"
    /\ replyKey' = s
    /\ IF status[s] = "unread"
       THEN /\ status' = [status EXCEPT ![s] = "read"]
            /\ unreadCount' = unreadCount - 1
       ELSE UNCHANGED <<status, unreadCount>>
    /\ UNCHANGED <<listingActive, canManage, whisperSubscribed, authorityWatched,
                   order, msgCount, roster, applicants, chatLocked, monotoneBroken, excludedCaptured>>

SendReply ==
    /\ CanCapture /\ ~chatLocked
    /\ replyKey # "none"
    /\ status[replyKey] # "none"
    /\ LET s == replyKey
           nextStatus == IF status[s] = "unread" THEN "read" ELSE status[s]
       IN /\ status' = [status EXCEPT ![s] = nextStatus]
          /\ unreadCount' = unreadCount + UnreadDelta(status[s], nextStatus)
          /\ replyKey' = "none"
          /\ UNCHANGED <<listingActive, canManage, whisperSubscribed, authorityWatched,
                         order, msgCount, roster, applicants, chatLocked, monotoneBroken, excludedCaptured>>

CloseReply ==
    /\ replyKey # "none"
    /\ replyKey' = "none"
    /\ UNCHANGED <<listingActive, canManage, whisperSubscribed, authorityWatched,
                   status, order, msgCount, unreadCount, roster, applicants,
                   chatLocked, monotoneBroken, excludedCaptured>>

MarkAllRead ==
    /\ unreadCount > 0
    /\ status' = [s \in Senders |-> IF status[s] = "unread" THEN "read" ELSE status[s]]
    /\ unreadCount' = 0
    /\ UNCHANGED <<listingActive, canManage, whisperSubscribed, authorityWatched,
                   order, msgCount, roster, applicants, chatLocked, replyKey, monotoneBroken, excludedCaptured>>

InviteSender(s) ==
    /\ CanCapture
    /\ status[s] \in {"unread", "read"}
    /\ status' = [status EXCEPT ![s] = "invited"]
    /\ unreadCount' = unreadCount + UnreadDelta(status[s], "invited")
    /\ UNCHANGED <<listingActive, canManage, whisperSubscribed, authorityWatched,
                   order, msgCount, roster, applicants, chatLocked, replyKey, monotoneBroken, excludedCaptured>>

DismissSender(s) ==
    /\ status[s] # "none"
    /\ status' = [status EXCEPT ![s] = "none"]
    /\ msgCount' = [msgCount EXCEPT ![s] = 0]
    /\ order' = SelectSeq(order, LAMBDA y: y # s)
    /\ unreadCount' = unreadCount + (IF status[s] = "unread" THEN -1 ELSE 0)
    /\ replyKey' = IF replyKey = s THEN "none" ELSE replyKey
    /\ UNCHANGED <<listingActive, canManage, whisperSubscribed, authorityWatched,
                   roster, applicants, chatLocked, monotoneBroken, excludedCaptured>>

ClearInbox ==
    /\ Len(order) > 0
    /\ status' = EmptyStatus
    /\ msgCount' = EmptyCounts
    /\ order' = <<>>
    /\ unreadCount' = 0
    /\ replyKey' = "none"
    /\ UNCHANGED <<listingActive, canManage, whisperSubscribed, authorityWatched,
                   roster, applicants, chatLocked, monotoneBroken, excludedCaptured>>

CreateStep ==
    \/ StartListingManaged
    \/ StartListingUnmanaged
    \/ GainLeader
    \/ LoseLeader
    \/ EndListing
    \/ ToggleChatLock
    \/ MarkAllRead
    \/ SendReply
    \/ CloseReply
    \/ ClearInbox
    \/ \E s \in Senders:
        \/ RosterJoin(s)
        \/ RosterLeave(s)
        \/ ToggleApplicant(s)
        \/ ReceiveIncoming(s)
        \/ ReceiveOutgoing(s)
        \/ OpenReply(s)
        \/ InviteSender(s)
        \/ DismissSender(s)

Next ==
    \/ CreateStep /\ UNCHANGED contacts
    \/ /\ contacts' \in {"none", "dock", "tracked"}
       /\ whisperSubscribed' = (CanCapture \/ contacts' # "none")
       /\ UNCHANGED <<listingActive, canManage, authorityWatched, status, order, msgCount, unreadCount,
                      roster, applicants, chatLocked, replyKey, monotoneBroken, excludedCaptured>>

Spec == Init /\ [][Next]_vars

WhisperSubscriptionsExact == whisperSubscribed <=> (CanCapture \/ contacts # "none")
AuthorityWatchedWhenUnmanagedActive == (listingActive /\ ~canManage) => authorityWatched
InactiveClearsCreateOnly ==
    ~CanCapture => (order = <<>> /\ unreadCount = 0 /\ status = EmptyStatus /\ replyKey = "none")
UnreadCountExact ==
    unreadCount = Cardinality({s \in Senders : status[s] = "unread"})
OrderAndCapsValid ==
    /\ Len(order) <= MaxSenders
    /\ \A s \in Senders : msgCount[s] <= MaxMessages
    /\ {order[i] : i \in 1..Len(order)} = {s \in Senders : status[s] # "none"}
    /\ \A i, j \in 1..Len(order) : i # j => order[i] # order[j]
    /\ replyKey = "none" \/ status[replyKey] # "none"
JoinedAndInvitedMonotonic == ~monotoneBroken
ExcludedSendersNeverCaptured == ~excludedCaptured

====
