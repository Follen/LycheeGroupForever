---- MODULE NativeCommentLease ----
CONSTANT Mutation
VARIABLES state, parents, changes, boxFocus, shellFocus, stockFocus, stockEnabled, enabled,
          authorized, currentAuth, lastClick, ignoredReleaseChangedStock

Resources == {"anchors", "font", "scripts", "appearance"}
StockParents == [comment |-> "stock", box |-> "stock"]
LeasedParents == [comment |-> "shell", box |-> "stock"]

Init ==
    /\ state = "idle"
    /\ parents = StockParents
    /\ changes = {}
    /\ stockFocus \in BOOLEAN
    /\ stockEnabled \in BOOLEAN
    /\ stockFocus => stockEnabled
    /\ boxFocus = stockFocus
    /\ shellFocus = FALSE
    /\ enabled = stockEnabled
    /\ authorized = FALSE
    /\ currentAuth = FALSE
    /\ lastClick = "none"
    /\ ignoredReleaseChangedStock = FALSE

AcquireComment ==
    /\ state # "leased"
    /\ state' = "leased"
    /\ parents' = LeasedParents
    /\ changes' = Resources
    /\ boxFocus' = FALSE
    /\ shellFocus' = FALSE
    /\ authorized' = currentAuth
    /\ enabled' = currentAuth
    /\ lastClick' = "none"
    /\ UNCHANGED <<stockFocus, stockEnabled, currentAuth, ignoredReleaseChangedStock>>

AuthChanges ==
    /\ currentAuth' = ~currentAuth
    /\ UNCHANGED <<state, parents, changes, boxFocus, shellFocus, stockFocus, stockEnabled,
                   enabled, authorized, lastClick, ignoredReleaseChangedStock>>

ConfigureSameShell ==
    /\ state = "leased"
    /\ authorized' = currentAuth
    /\ enabled' = currentAuth
    /\ boxFocus' = (boxFocus /\ currentAuth)
    /\ shellFocus' = (boxFocus /\ currentAuth)
    /\ lastClick' = "none"
    /\ UNCHANGED <<state, parents, changes, stockFocus, stockEnabled,
                   currentAuth, ignoredReleaseChangedStock>>

CommentOnMouseDown ==
    /\ state = "leased"
    /\ lastClick' = IF currentAuth THEN "authorized"
                   ELSE IF Mutation = "omit-auth-popup" THEN "ignored" ELSE "popup"
    /\ boxFocus' = (boxFocus \/ (currentAuth /\ authorized))
    /\ shellFocus' = (boxFocus \/ (currentAuth /\ authorized))
    /\ UNCHANGED <<state, parents, changes, stockFocus, stockEnabled, enabled, authorized,
                   currentAuth, ignoredReleaseChangedStock>>

ClearFocus ==
    /\ state = "leased"
    /\ boxFocus' = FALSE
    /\ shellFocus' = FALSE
    /\ UNCHANGED <<state, parents, changes, stockFocus, stockEnabled, enabled, authorized,
                   currentAuth, lastClick, ignoredReleaseChangedStock>>

Restore(exit, previousParents) ==
    /\ state = "leased"
    /\ state' = exit
    /\ parents' = IF Mutation = "omit-parent-restore" THEN previousParents ELSE StockParents
    /\ changes' = CASE Mutation = "omit-anchor-restore" -> {"anchors"}
                    [] Mutation = "omit-font-restore" -> {"font"}
                    [] Mutation = "omit-script-restore" -> {"scripts"}
                    [] Mutation = "omit-appearance-restore" -> {"appearance"}
                    [] OTHER -> {}
    /\ enabled' = stockEnabled
    /\ boxFocus' = (stockFocus /\ Mutation # "omit-focus-restore")
    /\ shellFocus' = (Mutation = "leave-reply-focus" /\ shellFocus)
    /\ lastClick' = "none"
    /\ UNCHANGED <<stockFocus, stockEnabled, authorized, currentAuth, ignoredReleaseChangedStock>>

ReleaseOnClose == Restore("idle", parents)
ReleaseToInbox == Restore("idle", parents)
ReleaseOnPageLeave == Restore("idle", parents)
ReleaseOnNativeShow == Restore("preempted", parents)

WatchParent ==
    /\ state = "leased"
    /\ \E region \in DOMAIN parents:
        LET reparented == [parents EXCEPT ![region] = "external"] IN
        IF Mutation = "skip-parent-watch"
        THEN /\ parents' = reparented
             /\ UNCHANGED <<state, changes, boxFocus, shellFocus, stockFocus, stockEnabled,
                            enabled, authorized, currentAuth, lastClick, ignoredReleaseChangedStock>>
        ELSE Restore("preempted", reparented)

ReleaseWithoutLease ==
    /\ state # "leased"
    /\ state' \in {state, "idle"}
    /\ boxFocus' = (boxFocus /\ Mutation # "clear-focus-on-empty-release")
    /\ ignoredReleaseChangedStock' = (boxFocus /\ Mutation = "clear-focus-on-empty-release")
    /\ UNCHANGED <<parents, changes, shellFocus, stockFocus, stockEnabled, enabled,
                   authorized, currentAuth, lastClick>>

Next ==
    \/ AcquireComment
    \/ AuthChanges
    \/ ConfigureSameShell
    \/ CommentOnMouseDown
    \/ ClearFocus
    \/ ReleaseOnClose
    \/ ReleaseOnPageLeave
    \/ ReleaseToInbox
    \/ ReleaseOnNativeShow
    \/ WatchParent
    \/ ReleaseWithoutLease

ReleasedResources ==
    state # "leased" => parents = StockParents /\ changes = {} /\ enabled = stockEnabled
                          /\ boxFocus = stockFocus /\ ~shellFocus
ReleaseIsIdempotent == ~ignoredReleaseChangedStock
UnauthenticatedClickOpensPopup == lastClick # "ignored"
LeasedParentOwned == state = "leased" => parents = LeasedParents

NoDetachedFocus == state # "leased" => ~shellFocus
====
