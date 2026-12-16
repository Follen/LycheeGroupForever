---- MODULE ConfigPrefsFsm ----
EXTENDS Naturals, Sequences, FiniteSets
CONSTANT Mutation

VARIABLES mode, s

Init ==
    \/ mode = "whisper" /\ s = [enabled |-> FALSE, text |-> TRUE]
    \/ mode = "batch" /\ s = [store |-> <<0,0>>, expected |-> <<0,0>>]
    \/ mode = "prefs" /\ s = [remember |-> TRUE, saved |-> FALSE, session |-> FALSE,
                              persistent |-> FALSE, defaultSort |-> "default", sort |-> "default", explicit |-> FALSE]
    \/ mode = "favorites" /\ s = <<>>
    \/ mode = "theme" /\ s = [rev |-> 0, prior |-> 0, selected |-> 0, main |-> "lazy",
                             active |-> 0, floating |-> 0, error |-> "", pending |-> FALSE]

Batch ==
    \E a, b \in 0..1, valid \in BOOLEAN :
        LET updated == IF valid THEN <<a,b>>
                       ELSE IF Mutation = "partial-invalid-batch" THEN <<a,s.store[2]>> ELSE s.store
        IN s' = [store |-> updated, expected |-> IF valid THEN <<a,b>> ELSE s.store]

Sorts == {"default", "leader"}
Preferences ==
    \/ s' = [s EXCEPT !.remember = ~@]
    \/ \E value \in BOOLEAN :
        IF s.remember THEN s' = [s EXCEPT !.saved = value, !.persistent = value]
        ELSE s' = [s EXCEPT !.session = value, !.saved = IF Mutation = "persist-session-filter" THEN value ELSE @]
    \/ \E value \in Sorts : s' = [s EXCEPT !.defaultSort = value, !.sort = value, !.explicit = FALSE]
    \/ ~s.remember /\ \E value \in Sorts : s' = [s EXCEPT !.sort = value, !.explicit = TRUE]
    \/ s' = [s EXCEPT !.session = FALSE, !.explicit = FALSE,
             !.sort = IF Mutation = "ignore-reload-sort" THEN "default" ELSE s.defaultSort]

Keys == {s[i] : i \in DOMAIN s}
Toggle ==
    \E k \in 1..3 :
        IF k \in Keys /\ Mutation # "duplicate-favorite"
        THEN s' = SelectSeq(s, LAMBDA v : v # k)
        ELSE s' = Append(IF Len(s) = 2 /\ Mutation # "skip-favorite-eviction" THEN Tail(s) ELSE s, k)

Import ==
    \E revision \in 1..3 :
        /\ revision > s.rev \/ Mutation = "accept-old-revision"
        /\ s' = [s EXCEPT !.prior = s.rev, !.rev = revision, !.pending = TRUE]

Load ==
    /\ s.rev > 0
    /\ s' = [s EXCEPT !.selected = s.rev, !.floating = s.rev, !.active = s.rev,
             !.main = "lazy", !.pending = FALSE, !.error = ""]

CompileMain ==
    /\ s.main = "lazy" /\ s.selected > 0
    /\ \/ s' = [s EXCEPT !.main = "custom"]
       \/ s' = [s EXCEPT !.main = "builtin", !.error = "invalid main token",
                !.active = IF Mutation = "report-failed-main" THEN s.selected ELSE 0,
                !.pending = Mutation # "report-failed-main"]

Next ==
    /\ UNCHANGED mode
    /\ CASE mode = "whisper" -> \E enabled, text \in BOOLEAN :
                IF ~enabled \/ text \/ Mutation = "allow-empty-template"
                THEN s' = [enabled |-> enabled, text |-> text] ELSE s' = s
         [] mode = "prefs" -> Preferences
         [] mode = "batch" -> Batch
         [] mode = "favorites" -> Toggle
         [] mode = "theme" -> Import \/ Load \/ CompileMain

BatchAtomic == mode = "batch" => s.store = s.expected
SessionIsolated == mode = "prefs" => s.saved = s.persistent
SessionDefaultSort == mode = "prefs" => (~s.remember /\ ~s.explicit => s.sort = s.defaultSort)
FavoritesUnique == mode = "favorites" => Cardinality(Keys) = Len(s)
FavoritesBounded == mode = "favorites" => Len(s) <= 2
RevisionIncreases == mode = "theme" => (s.rev = 0 \/ s.rev > s.prior)
MainFallbackReported ==
    mode = "theme" => (s.main = "builtin" =>
        s.active = 0 /\ s.selected > 0 /\ s.floating = s.selected /\ s.pending /\ s.error = "invalid main token")
EnabledHasTemplate == mode = "whisper" => (~s.enabled \/ s.text)
====
