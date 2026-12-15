---- MODULE NotesReminderFsm ----
EXTENDS Naturals
CONSTANT Mutation
VARIABLE s

Players == {"Alice", "Bob"}
Empty == [p \in Players |-> "absent"]
Modes == {"off", "invite", "party", "both"}
WantsInvites(mode) == mode \in {"invite", "both"}
WantsRoster(mode) == mode \in {"party", "both"}
NewDraft == [name |-> "Alice", picked |-> "auto", text |-> "", dirty |-> FALSE]
Lower == "alice storm"
Spellings == {"Alice Storm", Lower}

Init ==
    s = [records |-> Empty, hasRecords |-> FALSE, draft |-> NewDraft,
         savedName |-> "Alice", cleared |-> FALSE, expectedClass |-> "absent",
         mode |-> "both", listening |-> FALSE, acquired |-> FALSE,
         notified |-> FALSE, active |-> FALSE, messages |-> 0,
         blocked |-> FALSE, keys |-> {}]

Sync(state, mode) ==
    LET has == state.records # Empty
        flag == IF Mutation = "skip-record-flag" THEN state.hasRecords ELSE has
        invite == flag /\ WantsInvites(mode)
        party == flag /\ WantsRoster(mode)
    IN [state EXCEPT !.mode = mode, !.hasRecords = flag,
                     !.listening = invite \/ (party /\ Mutation = "listen-for-party-only"),
                     !.acquired = party \/ (invite /\ Mutation = "acquire-for-invites"),
                     !.notified = @ /\ (invite \/ Mutation = "retain-invite-on-disable"),
                     !.active = @ /\ invite, !.messages = IF invite THEN @ ELSE 0]

TypeNote ==
    s' = [s EXCEPT !.draft.text = "unsaved", !.draft.dirty = TRUE]

Reclick ==
    s' = [s EXCEPT !.draft.text = IF Mutation = "reenter-notes" THEN "" ELSE @]

Rename ==
    /\ s.records["Alice"] = "absent"
    /\ s' = [s EXCEPT !.draft.name = IF @ = "Alice" THEN "Bob" ELSE "Alice"]

Pick(class) == s' = [s EXCEPT !.draft.picked = class]

Save ==
    LET name == s.draft.name
        old == s.records[name]
        pick == s.draft.picked
        prefill == IF name = "Alice" THEN "priest" ELSE "unknown"
        inherited == IF old = "absent" THEN prefill ELSE old
        wanted == IF pick = "auto" THEN inherited ELSE pick
        value == CASE pick = "unknown" /\ old # "absent" /\ Mutation = "ignore-unknown-class" -> old
                   [] pick = "auto" /\ name # "Alice" /\ Mutation = "copy-profile-on-rename" -> "priest"
                   [] OTHER -> wanted
        next == [s EXCEPT !.records[name] = value, !.savedName = name, !.expectedClass = wanted,
                          !.cleared = pick = "unknown", !.draft = NewDraft]
    IN s' = Sync(next, s.mode)

Remove(name) ==
    /\ s.records[name] # "absent"
    /\ s' = Sync([s EXCEPT !.records[name] = "absent", !.draft = NewDraft,
                           !.cleared = FALSE, !.expectedClass = "absent"], s.mode)

Invite ==
    /\ s.listening
    /\ s.records["Alice"] # "absent"
    /\ s' = [s EXCEPT !.active = TRUE, !.notified = TRUE,
                      !.messages = IF s.notified /\ Mutation # "repeat-active-invite" THEN @ ELSE @ + 1]

EndInvite ==
    /\ s.active
    /\ s' = [s EXCEPT !.active = FALSE, !.notified = FALSE, !.messages = 0]

Block(key) ==
    s' = [s EXCEPT !.blocked = TRUE,
                   !.keys = IF Mutation = "omit-lowercase-alias" THEN {key} ELSE {key, Lower}]

Next ==
    \/ TypeNote
    \/ Reclick
    \/ Rename
    \/ \E class \in {"unknown", "mage"} : Pick(class)
    \/ Save
    \/ \E name \in Players : Remove(name)
    \/ \E mode \in Modes : s' = Sync(s, mode)
    \/ Invite
    \/ EndInvite
    \/ \E key \in Spellings : Block(key)
    \/ s' = [s EXCEPT !.blocked = FALSE, !.keys = {}]

RecordsFlagExact == s.hasRecords = (s.records # Empty)
DraftPreserved == s.draft.dirty => s.draft.text = "unsaved"
UnknownClearsClass == s.cleared => s.records[s.savedName] = "unknown"
ClassFollowsIdentity == s.expectedClass # "absent" => s.records[s.savedName] = s.expectedClass
RosterSubscriptionExact == s.acquired = (s.hasRecords /\ WantsRoster(s.mode))
InviteSubscriptionExact == s.listening = (s.hasRecords /\ WantsInvites(s.mode))
InviteOncePerCycle == s.messages = (IF s.active THEN 1 ELSE 0)
InviteReset == s.notified = s.active
BlockedCaseEquivalent == \A key \in Spellings : s.blocked = (key \in s.keys \/ Lower \in s.keys)
====
