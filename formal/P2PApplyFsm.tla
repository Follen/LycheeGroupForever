---- MODULE P2PApplyFsm ----
EXTENDS Naturals, FiniteSets

CONSTANTS Mutation
VARIABLES invite, apps, leaderListing, leaderCanManage, applicants, leaderOutboundOnApply,
          netApply, netCancel, netDecline, netNativeInvite, netOffline, netDelist,
          appliedOnPartialBeacon, rejectedSend, missedDelist, wrongParty, invited

Leaders == {"L1", "L2", "L3"}
Applicants == {"B1", "B2", "B3"}
Beacons == {"full", "partial"}
MaxApps == 2
MaxApplicants == 2

ActiveAppSet == {l \in Leaders : apps[l] \in {"applied", "invited"}}

Init ==
    /\ invite \in { [test |-> mode, live |-> "none", pending |-> "none", active |-> {}, wrong |-> FALSE] : mode \in BOOLEAN }
    /\ apps = [l \in Leaders |-> "none"]
    /\ leaderListing = FALSE
    /\ leaderCanManage = FALSE
    /\ applicants = {}
    /\ leaderOutboundOnApply = 0
    /\ netApply = {}
    /\ netCancel = {}
    /\ netDecline = {}
    /\ netNativeInvite = {}
    /\ netOffline = {}
    /\ netDelist = {}
    /\ appliedOnPartialBeacon = FALSE
    /\ rejectedSend = FALSE
    /\ missedDelist = FALSE
    /\ wrongParty = FALSE
    /\ invited = {}

SubmitApply ==
    \E l \in Leaders, cached \in Beacons, native \in Beacons:
        LET marked == (cached = "full" \/ Mutation = "accept-partial-beacon")
                      /\ (native = "full" \/ Mutation = "trust-cached-beacon")
            room == l \in ActiveAppSet \/ Cardinality(ActiveAppSet) < MaxApps
            recorded == room \/ Mutation = "skip-app-limit"
            sent == recorded \/ Mutation = "send-before-app-limit"
        IN /\ marked /\ sent
           /\ apps' = IF recorded THEN [apps EXCEPT ![l] = "applied"] ELSE apps
           /\ rejectedSend' = ~recorded
           /\ appliedOnPartialBeacon' = (cached # "full" \/ native # "full")
           /\ netApply' = IF l = "L1" THEN netApply \cup {"B1"} ELSE netApply
           /\ UNCHANGED <<leaderListing, leaderCanManage, applicants, leaderOutboundOnApply,
                          netCancel, netDecline, netNativeInvite, netOffline, netDelist>>

CancelApply ==
    \E l \in Leaders:
        /\ apps[l] \in {"applied", "invited"}
        /\ apps' = [apps EXCEPT ![l] = "cancelled"]
        /\ netCancel' = IF l = "L1" THEN netCancel \cup {"B1"} ELSE netCancel
        /\ UNCHANGED <<leaderListing, leaderCanManage, applicants, leaderOutboundOnApply,
                       netApply, netDecline, netNativeInvite, netOffline, netDelist, appliedOnPartialBeacon>>

ExternalApplyArrives ==
    \E a \in Applicants:
        /\ netApply' = netApply \cup {a}
        /\ UNCHANGED <<apps, leaderListing, leaderCanManage, applicants, leaderOutboundOnApply,
                       netCancel, netDecline, netNativeInvite, netOffline, netDelist, appliedOnPartialBeacon>>

LeaderStartListing ==
    /\ ~leaderListing
    /\ leaderListing' = TRUE
    /\ leaderCanManage' = TRUE
    /\ applicants' = {}
    /\ UNCHANGED <<apps, leaderOutboundOnApply, netApply, netCancel, netDecline,
                   netNativeInvite, netOffline, netDelist, appliedOnPartialBeacon>>

LeaderEndListing ==
    /\ leaderListing
    /\ leaderListing' = FALSE
    /\ leaderCanManage' = FALSE
    /\ applicants' = IF Mutation = "keep-applicants-on-delist" THEN applicants ELSE {}
    /\ netDelist' = netDelist \cup {"L1"}
    /\ UNCHANGED <<apps, leaderOutboundOnApply, netApply, netCancel, netDecline,
                   netNativeInvite, netOffline, appliedOnPartialBeacon>>

LeaderTransfer ==
    /\ leaderListing /\ leaderCanManage
    /\ leaderCanManage' = FALSE
    /\ applicants' = IF Mutation = "keep-applicants-on-delist" THEN applicants ELSE {}
    /\ UNCHANGED <<apps, leaderListing, leaderOutboundOnApply, netApply, netCancel, netDecline,
                   netNativeInvite, netOffline, netDelist, appliedOnPartialBeacon>>

LeaderReceiveApply(a, guid) ==
    /\ netApply' = netApply \ {a}
    /\ IF leaderListing /\ leaderCanManage /\ (guid = "current" \/ Mutation = "apply-wrong-party")
       THEN /\ IF a \in applicants
               THEN applicants' = applicants
               ELSE IF Cardinality(applicants) < MaxApplicants \/ Mutation = "skip-applicant-cap"
                    THEN applicants' = applicants \cup {a}
                    ELSE \E victim \in applicants:
                            applicants' = (applicants \ {victim}) \cup {a}
            /\ leaderOutboundOnApply' = IF Mutation = "send-ack-on-apply"
                                        THEN leaderOutboundOnApply + 1
                                        ELSE leaderOutboundOnApply
       ELSE UNCHANGED <<applicants, leaderOutboundOnApply>>
    /\ UNCHANGED <<apps, leaderListing, leaderCanManage, netCancel, netDecline,
                   netNativeInvite, netOffline, netDelist, appliedOnPartialBeacon>>

LeaderReceiveCancel ==
    \E a \in netCancel, guid \in {"current", "old"}:
        /\ netCancel' = netCancel \ {a}
        /\ applicants' = IF guid = "current" \/ Mutation = "cancel-wrong-party"
                         THEN applicants \ {a} ELSE applicants
        /\ wrongParty' = (guid # "current" /\ applicants' # applicants)
        /\ UNCHANGED <<apps, leaderListing, leaderCanManage, leaderOutboundOnApply, netApply,
                       netDecline, netNativeInvite, netOffline, netDelist, appliedOnPartialBeacon>>

LeaderInvite ==
    \E a \in applicants:
        /\ invited' = invited \cup {a}
        /\ leaderListing /\ leaderCanManage
        /\ netNativeInvite' = IF a = "B1" THEN netNativeInvite \cup {"L1"} ELSE netNativeInvite
        /\ UNCHANGED <<apps, leaderListing, leaderCanManage, applicants, leaderOutboundOnApply,
                       netApply, netCancel, netDecline, netOffline, netDelist, appliedOnPartialBeacon>>

LeaderDecline ==
    \E a \in applicants:
        /\ leaderListing /\ leaderCanManage
        /\ applicants' = applicants \ {a}
        /\ netDecline' = IF a = "B1" THEN netDecline \cup {<<"L1", "L1">>} ELSE netDecline
        /\ UNCHANGED <<apps, leaderListing, leaderCanManage, leaderOutboundOnApply, netApply,
                       netCancel, netNativeInvite, netOffline, netDelist, appliedOnPartialBeacon>>

SpoofDeclineInjected ==
    /\ netDecline' = netDecline \cup {<<"L2", "L1">>}
    /\ UNCHANGED <<apps, leaderListing, leaderCanManage, applicants, leaderOutboundOnApply,
                   netApply, netCancel, netNativeInvite, netOffline, netDelist, appliedOnPartialBeacon>>

ApplicantReceiveDecline ==
    \E pair \in netDecline:
        LET sender == pair[1]
            target == pair[2]
            authorized == sender = target \/ Mutation = "ignore-decline-sender"
        IN /\ netDecline' = netDecline \ {pair}
           /\ apps' = IF authorized /\ apps[target] \in {"applied", "invited"}
                      THEN [apps EXCEPT ![target] = IF sender = target THEN "declined" ELSE "spoofed"]
                      ELSE apps
           /\ UNCHANGED <<leaderListing, leaderCanManage, applicants, leaderOutboundOnApply,
                          netApply, netCancel, netNativeInvite, netOffline, netDelist, appliedOnPartialBeacon>>

ApplicantReceiveNativeInvite ==
    \E l \in netNativeInvite:
        /\ netNativeInvite' = netNativeInvite \ {l}
        /\ apps' = IF apps[l] = "applied" THEN [apps EXCEPT ![l] = "invited"] ELSE apps
        /\ UNCHANGED <<leaderListing, leaderCanManage, applicants, leaderOutboundOnApply,
                       netApply, netCancel, netDecline, netOffline, netDelist, appliedOnPartialBeacon>>

ApplicantReceiveDelist ==
    \E l \in netDelist, attached \in BOOLEAN:
        /\ netDelist' = netDelist \ {l}
        /\ apps' = IF l \in ActiveAppSet /\ (attached \/ Mutation # "skip-detached-delist")
                   THEN [apps EXCEPT ![l] = "delisted"] ELSE apps
        /\ missedDelist' = (l \in ActiveAppSet')
        /\ UNCHANGED <<leaderListing, leaderCanManage, applicants, leaderOutboundOnApply,
                       netApply, netCancel, netDecline, netNativeInvite, netOffline, appliedOnPartialBeacon>>

ApplicantObserveOffline ==
    \E l \in Leaders:
        /\ apps[l] \in {"applied", "invited"}
        /\ apps' = [apps EXCEPT ![l] = "offline"]
        /\ UNCHANGED <<leaderListing, leaderCanManage, applicants, leaderOutboundOnApply,
                       netApply, netCancel, netDecline, netNativeInvite, netOffline, netDelist, appliedOnPartialBeacon>>

LeaderRosterJoin ==
    /\ \E a \in applicants : applicants' = applicants \ {a}
    /\ UNCHANGED <<apps, leaderListing, leaderCanManage, leaderOutboundOnApply, netApply,
                   netCancel, netDecline, netNativeInvite, netOffline, netDelist, appliedOnPartialBeacon>>

ReplaceListing ==
    /\ leaderListing /\ leaderCanManage
    /\ applicants' = IF Mutation = "keep-previous-party" THEN applicants ELSE {}
    /\ wrongParty' = (applicants' # {})
    /\ UNCHANGED <<apps, leaderListing, leaderCanManage, leaderOutboundOnApply, netApply,
                   netCancel, netDecline, netNativeInvite, netOffline, netDelist, appliedOnPartialBeacon>>

ApplicantStep ==
    \/ SubmitApply /\ UNCHANGED missedDelist
    \/ ApplicantReceiveDelist /\ UNCHANGED rejectedSend
    \/ /\ CancelApply \/ ExternalApplyArrives \/ SpoofDeclineInjected
          \/ ApplicantReceiveDecline \/ ApplicantReceiveNativeInvite \/ ApplicantObserveOffline
       /\ UNCHANGED <<rejectedSend, missedDelist>>

LeaderStep ==
    \/ LeaderInvite /\ UNCHANGED wrongParty
    \/ /\ LeaderReceiveCancel
       /\ invited' = IF Mutation = "keep-role-on-cancel" THEN invited ELSE invited \cap applicants'
    \/ /\ ReplaceListing
       /\ invited' = invited \cap applicants'
    \/ \E a \in netApply, guid \in {"current", "old"} :
           /\ LeaderReceiveApply(a, guid)
           /\ wrongParty' = (guid # "current" /\ applicants' # applicants)
           /\ invited' = IF guid # "current" THEN invited
                         ELSE IF Mutation = "keep-role-on-eviction" THEN invited \ {a}
                         ELSE (invited \ {a}) \cap applicants'
    \/ /\ LeaderDecline
       /\ invited' = IF Mutation = "keep-role-on-decline" THEN invited ELSE invited \cap applicants'
       /\ UNCHANGED wrongParty
    \/ /\ LeaderStartListing \/ LeaderEndListing \/ LeaderTransfer \/ LeaderRosterJoin
       /\ invited' = invited \cap applicants'
       /\ UNCHANGED wrongParty

ProtocolStep ==
    \/ ApplicantStep /\ UNCHANGED <<invited, wrongParty>>
    \/ LeaderStep /\ UNCHANGED <<rejectedSend, missedDelist>>

InvitationStep ==
    \/ \E l \in Leaders :
        \/ invite' = [invite EXCEPT !.active = @ \cup {l}]
        \/ invite' = [invite EXCEPT !.active = @ \ {l},
                      !.pending = IF @ = l THEN "none" ELSE @]
        \/ invite' = [invite EXCEPT !.live = l,
                      !.pending = IF l \in invite.active \/ Mutation = "invite-without-app" THEN l
                                  ELSE IF Mutation = "retain-replaced-invite" THEN @ ELSE "none"]
        \/ /\ invite.pending = l /\ l \in invite.active
           /\ invite' = [invite EXCEPT !.wrong = (l # invite.live), !.pending = "none"]
    \/ invite' = [invite EXCEPT !.live = "none", !.pending = "none"]
    \/ invite' = [invite EXCEPT !.active = {}, !.live = "none", !.pending = "none"]

Next ==
    \/ /\ ~invite.test /\ ProtocolStep /\ UNCHANGED invite
    \/ /\ invite.test /\ InvitationStep
       /\ UNCHANGED <<apps, leaderListing, leaderCanManage, applicants, leaderOutboundOnApply,
                      netApply, netCancel, netDecline, netNativeInvite, netOffline, netDelist,
                      appliedOnPartialBeacon, invited, wrongParty, rejectedSend, missedDelist>>

Spec == Init /\ [][Next]_<<invite, apps, leaderListing, leaderCanManage, applicants, leaderOutboundOnApply,
                            netApply, netCancel, netDecline, netNativeInvite, netOffline, netDelist,
                            appliedOnPartialBeacon, invited, wrongParty, rejectedSend, missedDelist>>

AppSlotBound == Cardinality(ActiveAppSet) <= MaxApps
LeaderZeroAckOnApply == leaderOutboundOnApply = 0
LeaderQueueRequiresActiveManagedListing == (~leaderListing \/ ~leaderCanManage) => applicants = {}
BeaconExactMatch == ~appliedOnPartialBeacon
DeclineOnlyMatchingLeader == \A l \in Leaders : apps[l] # "spoofed"
ApplicantCapBound == Cardinality(applicants) <= MaxApplicants

NoRejectedWhisper == ~rejectedSend
DetachedDelistClosesApplication == ~missedDelist
PartyIdentityExact == ~wrongParty
InvitedRolesOwned == invited \subseteq applicants

NoStaleInvite == invite.pending = "none" \/ invite.pending \in invite.active
AcceptOnlyLatest == ~invite.wrong
====
