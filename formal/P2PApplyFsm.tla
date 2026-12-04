---- MODULE P2PApplyFsm ----
EXTENDS Naturals, FiniteSets

CONSTANTS Mutation
VARIABLES apps, leaderListing, leaderCanManage, applicants, leaderOutboundOnApply,
          netApply, netCancel, netDecline, netNativeInvite, netOffline, netDelist,
          appliedOnPartialBeacon

Leaders == {"L1", "L2", "L3"}
Applicants == {"B1", "B2", "B3"}
Beacons == {"full", "partial"}
MaxApps == 2
MaxApplicants == 2

ActiveAppSet == {l \in Leaders : apps[l] \in {"applied", "invited"}}

Init ==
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

SubmitApply ==
    \E l \in Leaders, b \in Beacons:
        LET isBeacon == (b = "full") \/ (Mutation = "accept-partial-beacon")
            alreadyActive == apps[l] \in {"applied", "invited"}
            hasRoom == Cardinality(ActiveAppSet) < MaxApps \/ Mutation = "skip-app-limit"
        IN /\ isBeacon
           /\ (alreadyActive \/ hasRoom)
           /\ apps' = [apps EXCEPT ![l] = "applied"]
           /\ appliedOnPartialBeacon' = (appliedOnPartialBeacon \/ (b # "full"))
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

LeaderReceiveApply ==
    \E a \in netApply:
        /\ netApply' = netApply \ {a}
        /\ IF leaderListing /\ leaderCanManage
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
    \E a \in netCancel:
        /\ netCancel' = netCancel \ {a}
        /\ applicants' = applicants \ {a}
        /\ UNCHANGED <<apps, leaderListing, leaderCanManage, leaderOutboundOnApply, netApply,
                       netDecline, netNativeInvite, netOffline, netDelist, appliedOnPartialBeacon>>

LeaderInvite ==
    \E a \in applicants:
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
    \E l \in netDelist:
        /\ netDelist' = netDelist \ {l}
        /\ apps' = IF apps[l] \in {"applied", "invited"} THEN [apps EXCEPT ![l] = "delisted"] ELSE apps
        /\ UNCHANGED <<leaderListing, leaderCanManage, applicants, leaderOutboundOnApply,
                       netApply, netCancel, netDecline, netNativeInvite, netOffline, appliedOnPartialBeacon>>

ApplicantObserveOffline ==
    \E l \in Leaders:
        /\ apps[l] \in {"applied", "invited"}
        /\ apps' = [apps EXCEPT ![l] = "offline"]
        /\ UNCHANGED <<leaderListing, leaderCanManage, applicants, leaderOutboundOnApply,
                       netApply, netCancel, netDecline, netNativeInvite, netOffline, netDelist, appliedOnPartialBeacon>>

Next ==
    \/ SubmitApply
    \/ CancelApply
    \/ ExternalApplyArrives
    \/ LeaderStartListing
    \/ LeaderEndListing
    \/ LeaderTransfer
    \/ LeaderReceiveApply
    \/ LeaderReceiveCancel
    \/ LeaderInvite
    \/ LeaderDecline
    \/ SpoofDeclineInjected
    \/ ApplicantReceiveDecline
    \/ ApplicantReceiveNativeInvite
    \/ ApplicantReceiveDelist
    \/ ApplicantObserveOffline

Spec == Init /\ [][Next]_<<apps, leaderListing, leaderCanManage, applicants, leaderOutboundOnApply,
                            netApply, netCancel, netDecline, netNativeInvite, netOffline, netDelist,
                            appliedOnPartialBeacon>>

AppSlotBound == Cardinality(ActiveAppSet) <= MaxApps
LeaderZeroAckOnApply == leaderOutboundOnApply = 0
LeaderQueueRequiresActiveManagedListing == (~leaderListing \/ ~leaderCanManage) => applicants = {}
BeaconExactMatch == ~appliedOnPartialBeacon
DeclineOnlyMatchingLeader == \A l \in Leaders : apps[l] # "spoofed"
ApplicantCapBound == Cardinality(applicants) <= MaxApplicants

====
