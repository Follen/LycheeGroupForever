---- MODULE WhisperCatalogFsm ----
EXTENDS Naturals, FiniteSets
CONSTANT Mutation
VARIABLES mode, s

Issues == {"guid", "leader", "self", "invalid", "locked", "cachedDelist", "liveDelist", "noAuthority", "party"}
BadTarget == {"guid", "leader", "self", "invalid"}
Delisted == {"cachedDelist", "liveDelist"}
InviteOnly == {"noAuthority", "party"}
Allowed(issues, action) ==
    /\ (issues \cap BadTarget = {} \/ Mutation = "allow-stale-target")
    /\ ("locked" \notin issues \/ Mutation = "ignore-chat-lockdown")
    /\ ("liveDelist" \notin issues /\ ("cachedDelist" \notin issues \/ Mutation = "ignore-delisted-row"))
    /\ (action # "invite" \/ ("party" \notin issues /\ ("noAuthority" \notin issues \/ Mutation = "invite-without-authority")))

Whisper ==
    \E action \in {"send", "invite", "report"} :
        s' = [s EXCEPT !.sent = IF Allowed(s.issues, action) \/ (action = "report" /\ Mutation = "report-stale") THEN action ELSE ""]

Activities == {1, 2}
Split(ids) == 2 \in ids
GroupKeys(ids) ==
    IF ids = {} THEN {} ELSE {10} \cup (IF Split(ids) THEN {10+i : i \in ids} ELSE {})
Rows(ids) ==
    IF Split(ids) /\ Mutation = "drop-namesake-child" THEN ids \ {1} ELSE ids
Selected(ids, keys) == {i \in ids : i \in keys \/ 10 \in keys \/ (Split(ids) /\ 10+i \in keys)}
Choices == Activities \cup GroupKeys(Activities)

Open ==
    /\ ~s.open
    /\ \E choice \in SUBSET Choices :
        s' = [s EXCEPT !.open = TRUE, !.view = s.ids, !.rows = Rows(s.ids), !.choice = choice, !.sent = FALSE]

Availability ==
    \E ids \in SUBSET Activities :
        LET refresh == s.open /\ Mutation # "skip-picker-refresh"
        IN s' = [s EXCEPT !.ids = ids, !.view = IF refresh THEN ids ELSE @,
                 !.rows = IF refresh THEN Rows(ids) ELSE @, !.sent = FALSE]

Commit ==
    /\ s.open
    /\ \E live \in SUBSET Activities :
        LET keys == IF Mutation = "submit-stale-selection" THEN s.choice ELSE s.choice \cap (live \cup GroupKeys(live))
        IN s' = [s EXCEPT !.open = FALSE, !.ids = live, !.sent = TRUE,
                 !.payload = keys, !.result = Selected(live, keys), !.view = {}, !.rows = {}]

Slots(kind) == CASE kind = "raid" -> {} [] kind = "solo" -> 1..2 [] kind = "party" -> 1..5
Recycle ==
    \E kind \in {"solo", "party", "raid"} :
        s' = [kind |-> kind, slots |-> IF Mutation = "keep-recycled-slot" THEN s.slots \cup Slots(kind) ELSE Slots(kind),
              counts |-> kind = "raid"]

Relations ==
    \E owner \in 1..2, acquire \in BOOLEAN :
        LET owners == IF acquire THEN s.owners \cup {owner} ELSE s.owners \ {owner}
            active == owners # {} \/ (Mutation = "retain-last-subscription" /\ s.subscribed)
        IN s' = [owners |-> owners, count |-> IF acquire /\ owner \notin s.owners THEN s.count+1
                                             ELSE IF ~acquire /\ owner \in s.owners THEN s.count-1 ELSE s.count,
                 subscribed |-> active, cached |-> active]

Init ==
    \/ mode = "whisper" /\ \E issues \in SUBSET Issues : s = [issues |-> issues, sent |-> ""]
    \/ mode = "picker" /\ s = [ids |-> Activities, view |-> {}, rows |-> {}, open |-> FALSE,
                                choice |-> {}, sent |-> FALSE, payload |-> {}, result |-> {}]
    \/ mode = "members" /\ s = [kind |-> "party", slots |-> 1..5, counts |-> FALSE]
    \/ mode = "relations" /\ s = [owners |-> {}, count |-> 0, subscribed |-> FALSE, cached |-> FALSE]

Next ==
    /\ UNCHANGED mode
    /\ CASE mode = "whisper" -> Whisper
         [] mode = "picker" -> Open \/ Availability \/ Commit
         [] mode = "members" -> Recycle
         [] mode = "relations" -> Relations

TargetMatches == mode = "whisper" => (s.sent # "" => s.issues \cap BadTarget = {})
ChatUnlocked == mode = "whisper" => (s.sent # "" => "locked" \notin s.issues)
ListingLive == mode = "whisper" => (s.sent # "" => s.issues \cap Delisted = {})
InviteAuthorized == mode = "whisper" => (s.sent = "invite" => s.issues \cap InviteOnly = {})
OpenCatalogCurrent == mode = "picker" => (s.open => s.view = s.ids)
AllVariantsVisible == mode = "picker" => (s.open => s.rows = s.view)
CommittedSelectionExact ==
    mode = "picker" => (s.sent =>
        s.payload = s.choice \cap (s.ids \cup GroupKeys(s.ids)) /\ s.result = Selected(s.ids, s.choice))
RosterSlotsExact == mode = "members" => (s.slots = Slots(s.kind) /\ s.counts = (s.kind = "raid"))
RelationsReleased ==
    mode = "relations" => (s.count = Cardinality(s.owners) /\ s.subscribed = (s.count > 0) /\ (s.count = 0 => ~s.cached))
ReportLive == mode = "whisper" => (s.sent = "report" => s.issues \cap (BadTarget \cup Delisted) = {})
====
