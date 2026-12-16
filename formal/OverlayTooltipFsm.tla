---- MODULE OverlayTooltipFsm ----
EXTENDS Naturals, FiniteSets
CONSTANT Mutation
VARIABLE s

EmptyTip == [party |-> 0, pinned |-> 0, roster |-> 0, member |-> 0]
Idle == [drag |-> FALSE, changed |-> FALSE, sandbox |-> FALSE]
Init ==
    s = [window |-> "closed", blocker |-> FALSE, entered |-> FALSE, reclick |-> FALSE,
         dock |-> FALSE, modals |-> {}, menu |-> FALSE, escape |-> "none", top |-> "none",
         resize |-> Idle, saved |-> FALSE, expectedSave |-> FALSE, tip |-> EmptyTip]

Open(params) ==
    LET reclick == s.window = "open" /\ ~params
        enter == ~reclick \/ Mutation = "reenter-active-tab"
    IN s' = [s EXCEPT !.window = "open",
                      !.blocker = s.blocker /\ Mutation = "keep-blocker-on-reopen",
                      !.entered = enter, !.reclick = reclick]

Stop(state, save) ==
    LET changed == state.resize.drag /\ state.resize.changed /\ ~state.resize.sandbox
    IN [state EXCEPT !.resize = Idle,
                     !.saved = changed /\ (save \/ Mutation = "save-cancelled-size"),
                     !.expectedSave = changed /\ save]

Hide(state) ==
    [Stop(state, TRUE) EXCEPT !.window = "fading", !.blocker = TRUE,
                              !.dock = FALSE, !.modals = {}, !.menu = FALSE, !.tip = EmptyTip]

FinishHide ==
    /\ s.window = "fading"
    /\ s' = [s EXCEPT !.window = "closed", !.blocker = FALSE]

ShowModal(m) ==
    s' = [s EXCEPT !.modals = IF Mutation = "stack-modals" THEN @ \cup {m} ELSE {m}]

Escape ==
    LET top == IF s.modals # {} THEN "modal"
               ELSE IF s.menu THEN "menu"
               ELSE IF s.dock THEN "dock"
               ELSE IF s.tip.party # 0 THEN "tooltip" ELSE "host"
        target == IF Mutation = "tooltip-before-modal" /\ s.modals # {} /\ s.tip.party # 0
                  THEN "tooltip" ELSE IF Mutation = "host-before-dock" /\ top = "dock" THEN "host" ELSE top
        after == CASE target = "modal" -> [s EXCEPT !.modals = {}]
                   [] target = "dock" -> [s EXCEPT !.dock = FALSE]
                   [] target = "menu" -> [s EXCEPT !.menu = FALSE]
                   [] target = "tooltip" -> [s EXCEPT !.tip = EmptyTip]
                   [] OTHER -> Hide(s)
    IN s' = [after EXCEPT !.escape = target, !.top = top]

StartResize(sandbox) ==
    /\ ~s.resize.drag /\ s.modals = {}
    /\ s' = [s EXCEPT !.resize = [drag |-> TRUE, changed |-> FALSE, sandbox |-> sandbox],
                      !.menu = FALSE, !.tip = EmptyTip]

ShowListing(party) ==
    /\ s.modals = {}
    /\ party # s.tip.party
    /\ s' = [s EXCEPT !.tip = [EmptyTip EXCEPT !.party = party, !.roster = 1,
                    !.pinned = IF Mutation = "retain-pin-on-reuse" THEN s.tip.pinned ELSE 0]]

PinMember ==
    /\ s.tip.roster # 0
    /\ s' = [s EXCEPT !.tip.pinned = s.tip.party, !.tip.member = s.tip.roster]

RefreshListing(revision) ==
    /\ s.tip.party # 0
    /\ s' = [s EXCEPT !.tip.roster = revision,
                      !.tip.member = IF @ = 0 \/ Mutation = "keep-old-member" THEN @ ELSE revision]

Next ==
    \/ \E params \in BOOLEAN : Open(params)
    \/ FinishHide
    \/ /\ s.window = "open"
       /\ \/ s' = Hide(s)
          \/ \E m \in {"filter", "transfer"} : ShowModal(m)
          \/ s' = [s EXCEPT !.menu = TRUE]
          \/ s' = [s EXCEPT !.dock = ~@]
          \/ Escape
          \/ \E g \in BOOLEAN : StartResize(g)
          \/ /\ s.resize.drag
             /\ \/ s' = [s EXCEPT !.resize.changed = ~@]
                \/ \E save \in BOOLEAN : s' = Stop(s, save)
          \/ \E p \in 1..2 : ShowListing(p)
          \/ PinMember
          \/ \E rev \in 0..2 : RefreshListing(rev)

HostLifecycle ==
    /\ s.blocker = (s.window = "fading")
    /\ s.window # "open" => (~s.dock /\ s.modals = {} /\ ~s.menu /\ s.tip = EmptyTip /\ ~s.resize.drag)
ActiveTabStable == s.reclick => ~s.entered
ModalExclusive == Cardinality(s.modals) <= 1
EscapePrecedence == s.escape = s.top
ResizeSavePolicy == s.saved = s.expectedSave
MemberCurrent == s.tip.member # 0 => (s.tip.member = s.tip.roster /\ s.tip.pinned # 0)
PinBoundToParty == s.tip.pinned = 0 \/ s.tip.pinned = s.tip.party
====
