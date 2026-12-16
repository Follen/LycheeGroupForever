---- MODULE FloatingApiFsm ----
EXTENDS Naturals, FiniteSets
CONSTANT Mutation
VARIABLES floating, external, mounted, detachedBy,
          owner, phase, driver, hideBy, mouse, suppress, clicked

Available == floating /\ external
Mounts == {"barA", "barB"}
Owners == {"broker", "barA", "barB"}
MountState == <<mounted, detachedBy>>
Panel == <<owner, phase, driver, hideBy>>
Minimap == <<mouse, suppress, clicked>>
Settings == <<floating, external>>

Init ==
    /\ floating = TRUE /\ external = TRUE
    /\ mounted = "" /\ detachedBy = ""
    /\ owner = "" /\ phase = "hidden" /\ driver = "off" /\ hideBy = ""
    /\ mouse = "idle" /\ suppress = FALSE /\ clicked = FALSE

Dismiss ==
    /\ owner' = "" /\ hideBy' = "" /\ phase' = "hidden"
    /\ driver' = IF Mutation = "leak-fade-driver" /\ driver = "fade" THEN driver ELSE "off"

Configure ==
    /\ floating' \in BOOLEAN /\ external' \in BOOLEAN
    /\ IF floating' /\ external' THEN UNCHANGED <<MountState, Panel>>
       ELSE /\ mounted' = "" /\ detachedBy' = "" /\ Dismiss
    /\ UNCHANGED Minimap

Attach(m) ==
    /\ Available
    /\ (mounted = "" \/ mounted = m \/ Mutation = "steal-active-mount")
    /\ mounted' = m /\ detachedBy' = ""
    /\ UNCHANGED <<Settings, Panel, Minimap>>

Detach(m) ==
    /\ mounted # ""
    /\ (mounted = m \/ Mutation = "detach-foreign-mount")
    /\ mounted' = "" /\ detachedBy' = IF m = mounted THEN "" ELSE m
    /\ IF owner = mounted THEN Dismiss ELSE UNCHANGED Panel
    /\ UNCHANGED <<Settings, Minimap>>

Show(o) ==
    /\ IF o = "broker" THEN Available \/ Mutation = "bypass-explicit-anchor"
       ELSE Available /\ mounted = o
    /\ owner' = o /\ phase' = "enter" /\ driver' = "fade" /\ hideBy' = ""
    /\ UNCHANGED <<Settings, MountState, Minimap>>

Hide(o) ==
    /\ phase # "hidden" /\ (o = owner \/ Mutation = "hide-foreign-popup")
    /\ hideBy' = o /\ phase' = "delay" /\ driver' = "timer"
    /\ UNCHANGED <<owner, Settings, MountState, Minimap>>

Animate ==
    /\ UNCHANGED <<Settings, MountState, Minimap>>
    /\ \/ phase = "enter" /\ phase' = "open" /\ driver' = "off" /\ UNCHANGED <<owner, hideBy>>
       \/ phase = "delay" /\ phase' = "leave" /\ driver' = "fade" /\ UNCHANGED <<owner, hideBy>>
       \/ phase # "hidden" /\ Dismiss

Mouse ==
    /\ UNCHANGED <<Settings, MountState, Panel>>
    /\ \/ mouse' = "down" /\ suppress' = FALSE /\ clicked' = FALSE
       \/ mouse = "down" /\ mouse' = "drag" /\ suppress' = TRUE /\ clicked' = FALSE
       \/ mouse = "drag" /\ mouse' = "released" /\ suppress' = (Mutation # "click-after-drag") /\ clicked' = FALSE
       \/ mouse \in {"down", "released"} /\ clicked' = ~suppress /\ UNCHANGED <<mouse, suppress>>

Count(pending, unread) ==
    Cardinality(pending) + Cardinality(IF Mutation = "double-count-followup" THEN unread ELSE unread \ pending)

Next ==
    \/ Configure \/ Mouse \/ Animate
    \/ \E m \in Mounts : Attach(m) \/ Detach(m)
    \/ \E o \in Owners : Show(o) \/ Hide(o)

ExternalPopupAvailable == (mounted # "" \/ owner # "") => Available
MountOwnerExclusive == detachedBy = "" /\ (owner \in Mounts => mounted = owner)
PopupOwnerExclusive == (hideBy = "" \/ hideBy = owner) /\ (owner \in Mounts => mounted = owner)
HiddenPanelClean == phase = "hidden" => owner = "" /\ driver = "off" /\ hideBy = ""
DragSuppressesClick == mouse = "released" => ~clicked
IncomingCountExact == phase = "open" => \A a, b \in SUBSET Mounts : Count(a, b) = Cardinality(a \cup b)
====
