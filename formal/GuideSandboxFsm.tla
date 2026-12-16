---- MODULE GuideSandboxFsm ----
EXTENDS Naturals
CONSTANT Mutation
VARIABLES active, viewMode, step, sandboxActive, hostProviders, activeGuideBound,
          eventsRegistered, timersArmed, returnPage, savedPage, hostPage, hostOpen,
          inCombat, liveMutated, returnPageCorrupted

Pages == {"find", "create", "notes"}

StepPage(idx) ==
    IF idx >= 5 THEN "create"
    ELSE IF idx = 4 THEN "notes"
    ELSE "find"

Init ==
    /\ active = FALSE
    /\ viewMode = "none"
    /\ step = 0
    /\ sandboxActive = FALSE
    /\ hostProviders = "real"
    /\ activeGuideBound = FALSE
    /\ eventsRegistered = FALSE
    /\ timersArmed = FALSE
    /\ returnPage = "none"
    /\ savedPage = "find"
    /\ hostPage \in Pages
    /\ hostOpen \in BOOLEAN
    /\ inCombat \in BOOLEAN
    /\ liveMutated = FALSE
    /\ returnPageCorrupted = FALSE

StopTransition(nextHostOpen) ==
    /\ active' = FALSE
    /\ viewMode' = "none"
    /\ step' = 0
    /\ sandboxActive' = FALSE
    /\ activeGuideBound' = FALSE
    /\ timersArmed' = IF Mutation = "omit-timer-cancel-on-stop" THEN timersArmed ELSE FALSE
    /\ eventsRegistered' = IF Mutation = "omit-event-cleanup-on-stop" THEN eventsRegistered ELSE FALSE
    /\ hostProviders' = IF Mutation = "omit-provider-restore-on-stop" THEN hostProviders ELSE "real"
    /\ hostPage' = IF sandboxActive /\ nextHostOpen /\ returnPage # "none" THEN returnPage ELSE hostPage
    /\ returnPage' = "none"
    /\ hostOpen' = nextHostOpen
    /\ UNCHANGED <<savedPage, liveMutated, returnPageCorrupted>>

ToggleCombat ==
    /\ inCombat' = ~inCombat
    /\ IF ~inCombat /\ active /\ Mutation # "ignore-combat-stop"
       THEN StopTransition(hostOpen)
       ELSE UNCHANGED <<active, viewMode, step, sandboxActive, hostProviders, activeGuideBound,
                       eventsRegistered, timersArmed, returnPage, savedPage, hostPage, hostOpen,
                       liveMutated, returnPageCorrupted>>

OpenGuide ==
    /\ ~inCombat
    /\ active' = TRUE
    /\ viewMode' = "welcome"
    /\ step' = 0
    /\ sandboxActive' = FALSE
    /\ hostProviders' = IF active /\ Mutation = "omit-provider-restore-on-stop" THEN hostProviders ELSE "real"
    /\ activeGuideBound' = TRUE
    /\ eventsRegistered' = TRUE
    /\ timersArmed' = FALSE
    /\ hostPage' = IF active /\ sandboxActive /\ hostOpen /\ returnPage # "none" THEN returnPage ELSE hostPage
    /\ returnPage' = "none"
    /\ UNCHANGED <<savedPage, hostOpen, inCombat, liveMutated, returnPageCorrupted>>

StartGuide ==
    /\ active
    /\ IF inCombat
       THEN /\ StopTransition(hostOpen)
            /\ UNCHANGED inCombat
       ELSE IF sandboxActive \/ step > 0
            THEN IF Mutation = "skip-start-reentry-guard"
                 THEN /\ returnPage' = IF hostOpen THEN hostPage ELSE "find"
                      /\ returnPageCorrupted' = (returnPage # (IF hostOpen THEN hostPage ELSE "find"))
                      /\ step' = 1
                      /\ viewMode' = "step"
                      /\ hostPage' = "find"
                      /\ hostOpen' = TRUE
                      /\ timersArmed' = TRUE
                      /\ UNCHANGED <<active, sandboxActive, hostProviders, activeGuideBound,
                                     eventsRegistered, savedPage, inCombat, liveMutated>>
                 ELSE UNCHANGED <<active, viewMode, step, sandboxActive, hostProviders, activeGuideBound,
                                  eventsRegistered, timersArmed, returnPage, savedPage, hostPage, hostOpen,
                                  inCombat, liveMutated, returnPageCorrupted>>
            ELSE LET prePage == IF hostOpen THEN hostPage ELSE "find" IN
                 /\ returnPage' = prePage
                 /\ savedPage' = prePage
                 /\ sandboxActive' = TRUE
                 /\ hostProviders' = "sandbox"
                 /\ hostOpen' = TRUE
                 /\ hostPage' = "find"
                 /\ step' = 1
                 /\ viewMode' = "step"
                 /\ timersArmed' = TRUE
                 /\ UNCHANGED <<active, activeGuideBound, eventsRegistered, inCombat,
                                liveMutated, returnPageCorrupted>>

SandboxUserAction ==
    /\ active
    /\ step \in 1..6
    /\ sandboxActive
    /\ ~inCombat
    /\ timersArmed' = TRUE
    /\ liveMutated' = (liveMutated \/ hostProviders # "sandbox" \/ Mutation = "leak-sandbox-write" \/ (step = 3 /\ Mutation = "live-contact-action"))
    /\ UNCHANGED <<active, viewMode, step, sandboxActive, hostProviders, activeGuideBound,
                   eventsRegistered, returnPage, savedPage, hostPage, hostOpen,
                   inCombat, returnPageCorrupted>>

StepForward ==
    /\ active
    /\ step \in 1..6
    /\ ~inCombat
    /\ IF step < 6
       THEN /\ step' = step + 1
            /\ hostPage' = StepPage(step + 1)
            /\ viewMode' = "step"
            /\ timersArmed' = TRUE
            /\ UNCHANGED <<active, sandboxActive, hostProviders, activeGuideBound,
                           eventsRegistered, returnPage, savedPage, hostOpen, inCombat,
                           liveMutated, returnPageCorrupted>>
       ELSE /\ step' = 0
            /\ viewMode' = "complete"
            /\ timersArmed' = FALSE
            /\ sandboxActive' = FALSE
            /\ hostProviders' = IF Mutation = "omit-finish-provider-restore" THEN "sandbox" ELSE "real"
            /\ hostPage' = IF hostOpen /\ returnPage # "none" THEN returnPage ELSE hostPage
            /\ returnPage' = "none"
            /\ UNCHANGED <<active, activeGuideBound, eventsRegistered, savedPage, hostOpen,
                           inCombat, liveMutated, returnPageCorrupted>>

StepBackward ==
    /\ active
    /\ step \in 2..6
    /\ ~inCombat
    /\ step' = step - 1
    /\ hostPage' = StepPage(step - 1)
    /\ viewMode' = "step"
    /\ timersArmed' = TRUE
    /\ UNCHANGED <<active, sandboxActive, hostProviders, activeGuideBound,
                   eventsRegistered, returnPage, savedPage, hostOpen, inCombat,
                   liveMutated, returnPageCorrupted>>

TimerFire ==
    /\ timersArmed
    /\ timersArmed' = FALSE
    /\ UNCHANGED <<active, viewMode, step, sandboxActive, hostProviders, activeGuideBound,
                   eventsRegistered, returnPage, savedPage, hostPage, hostOpen, inCombat,
                   liveMutated, returnPageCorrupted>>

StopGuide ==
    /\ active
    /\ StopTransition(hostOpen)
    /\ UNCHANGED inCombat

HostWindowHide ==
    /\ hostOpen
    /\ IF active /\ Mutation # "skip-host-onhide-stop"
       THEN /\ StopTransition(FALSE)
            /\ UNCHANGED inCombat
       ELSE /\ hostOpen' = FALSE
            /\ UNCHANGED <<active, viewMode, step, sandboxActive, hostProviders, activeGuideBound,
                           eventsRegistered, timersArmed, returnPage, savedPage, hostPage,
                           inCombat, liveMutated, returnPageCorrupted>>

UserNormalOpen ==
    /\ ~active
    /\ hostOpen' = TRUE
    /\ hostPage' \in Pages
    /\ UNCHANGED <<active, viewMode, step, sandboxActive, hostProviders, activeGuideBound,
                   eventsRegistered, timersArmed, returnPage, savedPage, inCombat,
                   liveMutated, returnPageCorrupted>>

Next ==
    \/ ToggleCombat
    \/ OpenGuide
    \/ StartGuide
    \/ SandboxUserAction
    \/ StepForward
    \/ StepBackward
    \/ TimerFire
    \/ StopGuide
    \/ HostWindowHide
    \/ UserNormalOpen

NoSandboxLeakToLive == ~liveMutated
InactiveCleanResources ==
    ~active => (~sandboxActive /\ hostProviders = "real" /\ ~activeGuideBound
                /\ ~eventsRegistered /\ ~timersArmed /\ viewMode = "none" /\ step = 0)
ProvidersMatchSandbox == (hostProviders = "sandbox") <=> sandboxActive
NoDoubleStartCorruption == ~returnPageCorrupted
CombatTerminatesGuide == inCombat => ~active
ClosedHostTerminatesSandbox == ~hostOpen => ~sandboxActive

====
