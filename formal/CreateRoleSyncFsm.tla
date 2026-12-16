---- MODULE CreateRoleSyncFsm ----
EXTENDS FiniteSets

CONSTANTS Mutation
VARIABLES avail, grouped, nativeSolo, pendingSolo, savedSolo, groupRole, rosterRole, uiShownRoles, lastPublishedSolo, inCombat, combatRoleWriteViolation,
          menuMember, slotMember, wrongMemberWrite

Roles == {"T", "H", "D"}
AvailSets == {{"D"}, {"T", "D"}, {"T", "H", "D"}}

FallbackRole(av) ==
    IF "D" \in av THEN {"D"}
    ELSE IF "H" \in av THEN {"H"}
    ELSE {"T"}

PickSingle(s, av) ==
    LET f == s \cap av
    IN IF "T" \in f THEN {"T"}
       ELSE IF "H" \in f THEN {"H"}
       ELSE IF "D" \in f THEN {"D"}
       ELSE FallbackRole(av)

EffectiveNative(nat, pend) ==
    IF pend # {} /\ Mutation # "read-stale-native-after-toggle" THEN pend ELSE nat

ResolvedSolo(av, nat, sav) ==
    LET natFiltered == nat \cap av
        savFiltered == sav \cap av
    IN IF natFiltered # {} THEN PickSingle(natFiltered, av)
       ELSE IF savFiltered # {} THEN PickSingle(savFiltered, av)
       ELSE FallbackRole(av)

Init ==
    /\ avail \in AvailSets
    /\ grouped = FALSE
    /\ nativeSolo \in {s \in SUBSET avail : TRUE}
    /\ pendingSolo = {}
    /\ savedSolo = FallbackRole(avail)
    /\ groupRole = "NONE"
    /\ rosterRole = "NONE"
    /\ uiShownRoles = ResolvedSolo(avail, nativeSolo, savedSolo)
    /\ lastPublishedSolo = "NONE"
    /\ inCombat = FALSE
    /\ combatRoleWriteViolation = FALSE
    /\ menuMember = "none"
    /\ slotMember = "A"
    /\ wrongMemberWrite = FALSE

GroupDisplay(role) ==
    IF role # "NONE" THEN {role}
    ELSE IF Mutation = "highlight-solo-when-unassigned" THEN savedSolo ELSE {}

SelfMenu == IF grouped /\ Mutation = "allow-unavailable-self-menu" THEN Roles ELSE avail

ToggleRole ==
    \E r \in Roles :
        IF ~grouped THEN
            /\ IF r \notin avail THEN
                   /\ Mutation = "allow-unavailable-class-role"
                   /\ uiShownRoles' = uiShownRoles \cup {r}
                   /\ UNCHANGED <<avail, grouped, nativeSolo, pendingSolo, savedSolo, groupRole, rosterRole, lastPublishedSolo, inCombat, combatRoleWriteViolation>>
               ELSE
                   LET current == ResolvedSolo(avail, EffectiveNative(nativeSolo, pendingSolo), savedSolo)
                   IN IF r \in current THEN
                          IF Mutation = "allow-empty-solo-role" THEN
                              /\ nativeSolo' = {}
                              /\ pendingSolo' = {}
                              /\ savedSolo' = {}
                              /\ uiShownRoles' = {}
                              /\ UNCHANGED <<avail, grouped, groupRole, rosterRole, lastPublishedSolo, inCombat, combatRoleWriteViolation>>
                          ELSE
                              UNCHANGED <<avail, grouped, nativeSolo, pendingSolo, savedSolo, groupRole, rosterRole, uiShownRoles, lastPublishedSolo, inCombat, combatRoleWriteViolation>>
                      ELSE IF Mutation = "allow-multi-solo-role" THEN
                          /\ nativeSolo' = current \cup {r}
                          /\ pendingSolo' = {}
                          /\ savedSolo' = current \cup {r}
                          /\ uiShownRoles' = current \cup {r}
                          /\ UNCHANGED <<avail, grouped, groupRole, rosterRole, lastPublishedSolo, inCombat, combatRoleWriteViolation>>
                      ELSE
                          /\ savedSolo' = {r}
                          /\ \/ /\ nativeSolo' = {r}
                                /\ pendingSolo' = {}
                                /\ uiShownRoles' = {r}
                             \/ /\ UNCHANGED nativeSolo
                                /\ pendingSolo' = {r}
                                /\ uiShownRoles' = ResolvedSolo(avail, EffectiveNative(nativeSolo, {r}), {r})
                          /\ UNCHANGED <<avail, grouped, groupRole, rosterRole, lastPublishedSolo, inCombat, combatRoleWriteViolation>>
        ELSE
            /\ r \in avail
            /\ IF inCombat THEN
                   IF Mutation = "allow-combat-set-role" THEN
                       /\ groupRole' = r
                       /\ rosterRole' = r
                       /\ uiShownRoles' = {r}
                       /\ combatRoleWriteViolation' = TRUE
                       /\ UNCHANGED <<avail, grouped, nativeSolo, pendingSolo, savedSolo, lastPublishedSolo, inCombat>>
                   ELSE
                       UNCHANGED <<avail, grouped, nativeSolo, pendingSolo, savedSolo, groupRole, rosterRole, uiShownRoles, lastPublishedSolo, inCombat, combatRoleWriteViolation>>
               ELSE
                   /\ groupRole' = r
                   /\ rosterRole' = IF Mutation = "omit-player-roles-assigned-event" THEN rosterRole ELSE r
                   /\ uiShownRoles' = IF Mutation = "omit-player-roles-assigned-event"
                                      THEN (IF rosterRole = "NONE" THEN {} ELSE {rosterRole})
                                      ELSE {r}
                   /\ UNCHANGED <<avail, grouped, nativeSolo, pendingSolo, savedSolo, lastPublishedSolo, inCombat, combatRoleWriteViolation>>

AsyncSetRolesAck ==
    /\ ~grouped
    /\ pendingSolo # {}
    /\ nativeSolo' = pendingSolo
    /\ pendingSolo' = {}
    /\ uiShownRoles' = ResolvedSolo(avail, pendingSolo, savedSolo)
    /\ UNCHANGED <<avail, grouped, savedSolo, groupRole, rosterRole, lastPublishedSolo, inCombat, combatRoleWriteViolation>>

ExternalNativeSoloChange ==
    \E nextNat \in SUBSET avail :
        /\ ~grouped
        /\ nativeSolo' = nextNat
        /\ pendingSolo' = {}
        /\ uiShownRoles' = IF Mutation = "ignore-native-solo-update"
                           THEN uiShownRoles
                           ELSE ResolvedSolo(avail, nextNat, savedSolo)
        /\ UNCHANGED <<avail, grouped, savedSolo, groupRole, rosterRole, lastPublishedSolo, inCombat, combatRoleWriteViolation>>

ExternalGroupRoleChange ==
    \E nextRole \in (avail \cup {"NONE"}) :
        /\ grouped
        /\ groupRole' = nextRole
        /\ rosterRole' = IF Mutation = "omit-player-roles-assigned-event" THEN rosterRole ELSE nextRole
        /\ uiShownRoles' = IF Mutation = "omit-player-roles-assigned-event"
                           THEN uiShownRoles
                           ELSE GroupDisplay(nextRole)
        /\ UNCHANGED <<avail, grouped, nativeSolo, pendingSolo, savedSolo, lastPublishedSolo, inCombat, combatRoleWriteViolation>>

JoinGroup ==
    \E initialRole \in (avail \cup {"NONE"}) :
        /\ ~grouped
        /\ grouped' = TRUE
        /\ groupRole' = initialRole
        /\ rosterRole' = initialRole
        /\ uiShownRoles' = GroupDisplay(initialRole)
        /\ UNCHANGED <<avail, nativeSolo, pendingSolo, savedSolo, lastPublishedSolo, inCombat, combatRoleWriteViolation>>

LeaveGroup ==
    /\ grouped
    /\ grouped' = FALSE
    /\ groupRole' = "NONE"
    /\ rosterRole' = "NONE"
    /\ uiShownRoles' = ResolvedSolo(avail, EffectiveNative(nativeSolo, pendingSolo), savedSolo)
    /\ UNCHANGED <<avail, nativeSolo, pendingSolo, savedSolo, lastPublishedSolo, inCombat, combatRoleWriteViolation>>

PublishListing ==
    IF grouped /\ Mutation = "group-self" THEN
        /\ lastPublishedSolo' = "SELF"
        /\ UNCHANGED <<avail, grouped, nativeSolo, pendingSolo, savedSolo, groupRole, rosterRole, uiShownRoles, inCombat, combatRoleWriteViolation>>
    ELSE IF ~grouped THEN
        IF Mutation = "omit-payload-roles" /\ nativeSolo = {} /\ pendingSolo = {} THEN
            /\ lastPublishedSolo' = "EMPTY_LEAK"
            /\ UNCHANGED <<avail, grouped, nativeSolo, pendingSolo, savedSolo, groupRole, rosterRole, uiShownRoles, inCombat, combatRoleWriteViolation>>
        ELSE
            LET chosen == ResolvedSolo(avail, EffectiveNative(nativeSolo, pendingSolo), savedSolo)
            IN /\ nativeSolo' = chosen
               /\ pendingSolo' = {}
               /\ uiShownRoles' = chosen
               /\ lastPublishedSolo' = "SYNCED"
               /\ UNCHANGED <<avail, grouped, savedSolo, groupRole, rosterRole, inCombat, combatRoleWriteViolation>>
    ELSE
        IF Mutation = "publish-solo-roles-when-grouped" THEN
            /\ lastPublishedSolo' = "GROUPED_MUTATION"
            /\ UNCHANGED <<avail, grouped, nativeSolo, pendingSolo, savedSolo, groupRole, rosterRole, uiShownRoles, inCombat, combatRoleWriteViolation>>
        ELSE
            /\ lastPublishedSolo' = "SYNCED"
            /\ UNCHANGED <<avail, grouped, nativeSolo, pendingSolo, savedSolo, groupRole, rosterRole, uiShownRoles, inCombat, combatRoleWriteViolation>>

ToggleCombat ==
    /\ inCombat' = ~inCombat
    /\ UNCHANGED <<avail, grouped, nativeSolo, pendingSolo, savedSolo, groupRole, rosterRole, uiShownRoles, lastPublishedSolo, combatRoleWriteViolation>>

MemberMenu ==
    /\ grouped
    /\ \/ /\ menuMember' = slotMember
          /\ UNCHANGED <<slotMember, wrongMemberWrite>>
       \/ /\ slotMember' = IF slotMember = "A" THEN "B" ELSE "A"
          /\ UNCHANGED <<menuMember, wrongMemberWrite>>
       \/ /\ menuMember # "none"
          /\ LET write == ~inCombat /\ (menuMember = slotMember \/ Mutation = "write-shifted-slot")
             IN wrongMemberWrite' = (write /\ menuMember # slotMember)
          /\ menuMember' = "none"
          /\ UNCHANGED slotMember
    /\ UNCHANGED <<avail, grouped, nativeSolo, pendingSolo, savedSolo, groupRole, rosterRole, uiShownRoles,
                   lastPublishedSolo, inCombat, combatRoleWriteViolation>>

Next ==
    \/ MemberMenu
    \/ /\ ToggleRole \/ AsyncSetRolesAck \/ ExternalNativeSoloChange \/ ExternalGroupRoleChange \/ JoinGroup \/ PublishListing \/ ToggleCombat
       /\ UNCHANGED <<slotMember, menuMember, wrongMemberWrite>>
    \/ /\ LeaveGroup
       /\ menuMember' = "none"
       /\ UNCHANGED <<slotMember, wrongMemberWrite>>

SelfMenuWithinClass == SelfMenu = avail
RoleWriteMatchesMember == ~wrongMemberWrite

SoloExactlyOne == ~grouped => Cardinality(uiShownRoles) = 1

RolesWithinClass == uiShownRoles \subseteq avail

GroupFollowsAssignedRole ==
    grouped => (rosterRole = groupRole /\ uiShownRoles = (IF groupRole = "NONE" THEN {} ELSE {groupRole}))

PendingToggleImmediate ==
    (~grouped /\ pendingSolo # {}) => uiShownRoles = pendingSolo

SoloMatchesNativeWhenPresent ==
    (~grouped /\ pendingSolo = {} /\ (nativeSolo \cap avail # {})) => uiShownRoles = PickSingle(nativeSolo, avail)

PublishContractExact == lastPublishedSolo \in {"NONE", "SYNCED"}

NoCombatGroupRoleWrite == ~combatRoleWriteViolation

NoGroupedSelf == lastPublishedSolo # "SELF"
====
