---- MODULE AutoWhisperFsm ----
EXTENDS Naturals, FiniteSets
CONSTANT Mutation
VARIABLE s
Players == {"A", "B"}
Init ==
    s = [mode |-> "none", enabled |-> FALSE, locked |-> FALSE, full |-> FALSE,
         pending |-> {}, timer |-> FALSE, cooldown |-> {}, replied |-> {},
         manual |-> {}, unsafe |-> FALSE, duplicate |-> FALSE, wrongKind |-> FALSE]

Arm(p) == p # {} \/ (s.timer /\ Mutation = "leak-timer")
Cancel(p) == [s EXCEPT !.pending = @ \ {p}, !.timer = Arm(s.pending \ {p})]
Send(p, kind) ==
    LET valid == s.enabled /\ ~s.locked /\ s.mode # "none" /\ p \notin s.manual
        allow == (valid \/ Mutation = "send-locked")
                 /\ (p \notin s.cooldown \/ Mutation = "skip-cooldown")
                 /\ (<<p,kind>> \notin s.replied \/ Mutation = "repeat-kind")
    IN IF allow
       THEN s' = [Cancel(p) EXCEPT !.cooldown = @ \cup {p}, !.replied = @ \cup {<<p,kind>>},
                  !.unsafe = ~valid, !.wrongKind = kind = "ask" /\ s.full,
                  !.duplicate = p \in s.cooldown \/ <<p,kind>> \in s.replied]
       ELSE s' = Cancel(p)

Receive(p) ==
    /\ s.mode # "none" /\ s.enabled /\ p \notin s.manual
    /\ IF s.mode = "recruit" /\ ~s.full
       THEN s' = [s EXCEPT !.pending = @ \cup {p}, !.timer = TRUE]
       ELSE Send(p, IF s.mode = "self" THEN "self" ELSE "full")

Next ==
    \/ \E mode \in {"none", "recruit", "self"} :
         s' = [s EXCEPT !.mode = mode, !.pending = {}, !.timer = FALSE, !.manual = {}, !.replied = {}]
    \/ s' = [s EXCEPT !.enabled = ~@, !.timer = FALSE, !.pending = {}]
    \/ s' = [s EXCEPT !.locked = ~@]
    \/ s' = [s EXCEPT !.full = ~@]
    \/ \E p \in Players :
         \/ Receive(p)
         \/ p \in s.pending /\ Send(p, IF s.full /\ Mutation # "ask-when-full" THEN "full" ELSE "ask")
         \/ s' = [s EXCEPT !.cooldown = @ \ {p}]
         \/ s' = [Cancel(p) EXCEPT !.manual = @ \cup {p},
                  !.pending = IF Mutation = "ignore-manual" THEN s.pending ELSE @]
         \/ s' = Cancel(p)

SafeSend == ~s.unsafe
OncePerKindAndCooldown == ~s.duplicate
FullTakesPriority == ~s.wrongKind
SingleDeadline == s.timer <=> s.pending # {}
Cancelled == s.pending \cap s.manual = {} /\ ((~s.enabled \/ s.mode # "recruit") => s.pending = {})
====
