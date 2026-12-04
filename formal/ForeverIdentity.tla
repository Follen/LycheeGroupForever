---- MODULE ForeverIdentity ----
EXTENDS Sequences

CONSTANT Mutation
VARIABLES regional, player, nativeAgrees, records

Missing == "missing"
Names == {"Lin", "lin", "Mei"}
Surnames == {"Wu", "wu", "Zhao", "zhao"}
Forms == {"single", "space", "hyphen", "explicit", "table", "conflict"}
Inputs == [form: Forms, first: Names, last: Surnames]
Lower(token) ==
    CASE token = "Lin" -> "lin"
      [] token = "Mei" -> "mei"
      [] token = "Wu" -> "wu"
      [] token = "Zhao" -> "zhao"
      [] OTHER -> token
Join(parts) == IF Len(parts) = 1 THEN parts[1] ELSE parts[1] \o " " \o parts[2]
FullKeys == {Join(<<Lower(first), Lower(last)>>) : first \in Names, last \in Surnames}
Keys == FullKeys \cup {Lower(first) : first \in Names}

SplitParts(input) ==
    CASE input.form = "single" -> <<input.first>>
      [] input.form = "conflict" -> <<>>
      [] input.form = "hyphen" /\ (~regional \/ Mutation = "reject-regional-hyphen") -> <<>>
      [] OTHER -> <<input.first, input.last>>

CanonicalKey(parts) ==
    CASE Len(parts) = 0 -> Missing
      [] Len(parts) = 1 /\ regional /\ Mutation = "alias-incomplete" -> Join(<<parts[1], "Wu">>)
      [] Len(parts) = 1 /\ regional -> Missing
      [] Len(parts) = 2 /\ Mutation = "drop-surname-key" -> parts[1]
      [] OTHER -> Join(parts)

IndexKey(parts) ==
    IF CanonicalKey(parts) = Missing THEN Missing
    ELSE IF Len(parts) = 1 /\ regional /\ Mutation = "alias-incomplete" THEN Join(<<Lower(parts[1]), "wu">>)
    ELSE IF Len(parts) = 1 \/ Mutation = "drop-surname-key" THEN Lower(parts[1])
    ELSE Join(<<Lower(parts[1]), Lower(parts[2])>>)

NameUtilAllows == nativeAgrees \in {"true", "absent"}

IsPlayerMe(parts) ==
    IF Len(parts) = 0 THEN FALSE
    ELSE IF Mutation = "compare-first-only"
         THEN parts[1] = player[1] /\ NameUtilAllows
         ELSE parts = player /\ NameUtilAllows

Find(input) ==
    LET key == IndexKey(SplitParts(input)) IN
    IF key = Missing THEN Missing ELSE records[key]

Init ==
    /\ regional \in BOOLEAN
    /\ player \in {<<first, last>> : first \in Names, last \in Surnames}
    /\ nativeAgrees \in {"true", "false", "absent"}
    /\ records = [key \in Keys |-> Missing]

Save ==
    \E input \in Inputs:
        LET parts == SplitParts(input)
            key == IndexKey(parts)
            content == IF Len(parts) = 1 THEN "single" ELSE "complete"
        IN /\ key # Missing
           /\ records' = [records EXCEPT ![key] = content]
           /\ UNCHANGED <<regional, player, nativeAgrees>>

Remove ==
    \E input \in Inputs:
        LET key == IndexKey(SplitParts(input)) IN
        /\ key # Missing
        /\ records' = [records EXCEPT ![key] = Missing]
        /\ UNCHANGED <<regional, player, nativeAgrees>>

Next == Save \/ Remove

DistinctSurnameKeys ==
    \A first \in Names, a, b \in Surnames:
        Lower(a) # Lower(b) =>
            /\ CanonicalKey(<<first, a>>) # CanonicalKey(<<first, b>>)
            /\ IndexKey(<<first, a>>) # IndexKey(<<first, b>>)

IncompleteDoesNotAlias ==
    /\ \A key \in FullKeys: records[key] # "single"
    /\ \A input \in Inputs:
        input.form = "single" =>
            /\ Find(input) # "complete"
            /\ (~regional \/ CanonicalKey(SplitParts(input)) = Missing)

ExactSelf ==
    \A input \in Inputs:
        IsPlayerMe(SplitParts(input)) = (SplitParts(input) = player /\ NameUtilAllows)

SeparatorAliases ==
    \A first \in Names, last \in Surnames:
        LET input(form) == [form |-> form, first |-> first, last |-> last]
            key(form) == CanonicalKey(SplitParts(input(form)))
        IN /\ key("space") = Join(<<first, last>>)
           /\ key("explicit") = key("space")
           /\ key("table") = key("space")
           /\ key("conflict") = Missing
           /\ key("hyphen") = (IF regional THEN key("space") ELSE Missing)

====
