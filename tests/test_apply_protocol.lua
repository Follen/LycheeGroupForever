return function(eq)
    local group = {}
    setfenv(assert(loadfile("addon/LycheeGroupForever_Group/Domain/ApplyProtocol.lua")), setmetatable({}, { __index = _G }))(
        "LycheeGroupForever_Group", group)
    local P = group.ApplyProtocol

    eq(P.IsLycheeBeacon(2, true, 4), true)
    eq(P.IsLycheeBeacon(0, true, 4), false)
    eq(P.IsLycheeBeacon(2, false, 4), false)
    eq(P.IsLycheeBeacon(2, true, 3), false)
    eq(P.IsLycheeBeacon(nil, true, 4), false)

    local encoded = P.EncodeApply("Party-1-0001", "MAGE", 63, { tank = false, healer = false, dps = true }, 60, 62,
        "60法|带水\n100%")
    eq(type(encoded), "string")
    eq(#encoded <= 255, true)
    local decoded = P.Decode(encoded)
    eq(decoded.kind, "APPLY")
    eq(decoded.partyGUID, "Party-1-0001")
    eq(decoded.classFile, "MAGE")
    eq(decoded.specID, 63)
    eq(decoded.roles.dps, true)
    eq(decoded.roles.tank, false)
    eq(decoded.level, 60)
    eq(decoded.ilvl, 62)
    eq(decoded.note, "60法|带水\n100%")

    local longNote = string.rep("黑上全通", 80)
    local truncated = P.EncodeApply("Party-1-0002", "WARRIOR", 73, { tank = true }, 60, 64, longNote)
    eq(#truncated <= 255, true)
    eq(P.Decode(truncated).kind, "APPLY")
    eq(P.Decode(truncated).roles.tank, true)

    local cancel = P.EncodeCancel("Party-1-0001")
    eq(P.Decode(cancel).kind, "CANCEL")
    eq(P.Decode(cancel).partyGUID, "Party-1-0001")
    eq(P.Decode("C|1"), nil, "truncated cancel cannot inherit the previous GUID")

    local decline = P.EncodeDecline("Party-1-0001")
    eq(P.Decode(decline).kind, "DECLINED")
    eq(P.Decode(decline).partyGUID, "Party-1-0001")

    eq(P.Decode("X|1|Party-1"), nil)
    eq(P.Decode("A|2|Party-1|MAGE|63|4|60|62|hi"), nil)
    eq(P.Decode(""), nil)

    local bucket = P.NewBucket(3, 2)
    eq(P.TakeToken(bucket, 10), true)
    eq(P.TakeToken(bucket, 10), true)
    eq(P.TakeToken(bucket, 10), true)
    local allowed, wait = P.TakeToken(bucket, 10)
    eq(allowed, false)
    eq(wait > 0, true)
    eq(P.TakeToken(bucket, 10.6), true)

    local state = P.NewState()
    for index = 1, 5 do
        local ok = P.RecordApply(state, {
            partyGUID = "P" .. index, resultID = index, categoryID = 2,
            activityName = "Stratholme", leaderName = "Leader " .. index, leaderKey = "Leader " .. index,
            roles = { dps = true }, note = "hi",
        }, 100)
        eq(ok, true)
    end
    eq(P.ActiveApplicationCount(state), 5)
    local sixth, reason = P.RecordApply(state, {
        partyGUID = "P6", resultID = 6, categoryID = 2, leaderName = "Leader 6", leaderKey = "Leader 6",
    }, 100)
    eq(sixth, false)
    eq(reason, "applicationLimit")

    local dup = P.RecordApply(state, {
        partyGUID = "P1", resultID = 1, categoryID = 2, leaderName = "Leader 1", leaderKey = "Leader 1",
        activityName = "A +3", fullActivityName = "A / B / C / D", name = "A/B/C",
        roles = { healer = true }, note = "updated",
    }, 101)
    eq(dup, true)
    eq(P.ActiveApplicationCount(state), 5)
    eq(state.applications.P1.note, "updated")
    eq(state.applications.P1.activityName, "A +3")
    eq(state.applications.P1.fullActivityName, "A / B / C / D", "RecordApply full activity name")
    eq(state.applications.P1.name, "A/B/C", "RecordApply listing name")

    eq(P.HandleDeclined(state, "Wrong Leader", "P1"), false)
    eq(P.ActiveApplicationCount(state), 5)
    eq(P.HandleDeclined(state, "Leader 1", "P1"), true)
    eq(state.applications.P1.status, "declined")
    eq(P.ActiveApplicationCount(state), 4)

    local invited = P.HandleInviteReceived(state, "Leader 2")
    eq(invited ~= nil, true)
    eq(state.applications.P2.status, "invited")

    eq(P.HandleTargetOffline(state, "Leader 3", 105), true)
    eq(state.applications.P3.status, "offline")
    eq(P.HandleListingDelisted(state, "P4"), true)
    eq(state.applications.P4.status, "declined_delisted")

    local cancelled = P.RecordCancel(state, "P5")
    eq(cancelled ~= nil, true)
    eq(state.applications.P5.status, "cancelled")

    eq(P.PruneExpired(state, 500), true)
    eq(state.applications.P2.status, "timedout")
    eq(P.ActiveApplicationCount(state), 0)

    local leaderState = P.NewState()
    eq(P.ReceiveApply(leaderState, "Alice Smith", "Alice Smith", decoded, 100), false)
    P.SetListingState(leaderState, true, true, "Party-1-0001")
    for index = 1, 70 do
        local name = "Player" .. index .. " Surname"
        eq(P.ReceiveApply(leaderState, name, name, decoded, 100 + index), true)
    end
    eq(#leaderState.applicantOrder, P.MAX_APPLICANTS)
    eq(leaderState.applicants["Player1 Surname"], nil)
    eq(leaderState.applicants["Player70 Surname"] ~= nil, true)

    eq(P.ReceiveApply(leaderState, "Player70 Surname", "Player70 Surname", decoded, 200), true)
    eq(#leaderState.applicantOrder, P.MAX_APPLICANTS)
    eq(P.MarkApplicantInvited(leaderState, "Player70 Surname").status, "invited")
    eq(P.PruneJoinedRoster(leaderState, { ["Player70 Surname"] = true }), true)
    eq(leaderState.applicants["Player70 Surname"], nil)
    eq(P.ReceiveCancel(leaderState, "Player69 Surname", "Party-1-0002"), false)
    eq(P.ReceiveCancel(leaderState, "Player69 Surname", "Party-1-0001"), true)
    eq(leaderState.applicants["Player69 Surname"], nil)

    eq(P.SetListingState(leaderState, true, true, "Party-1-0002"), true)
    eq(#leaderState.applicantOrder, 0, "replacement listing drops old applicants")
    eq(P.ReceiveApply(leaderState, "Alice Smith", "Alice Smith", decoded, 201), false)
    P.SetListingState(leaderState, true, true, nil)
    eq(P.ReceiveApply(leaderState, "Alice Smith", "Alice Smith", decoded, 202), true)
    eq(P.ReceiveCancel(leaderState, "Alice Smith", "Party-1-0002"), false)
    eq(P.SetListingState(leaderState, true, false, "Party-1-0001"), true)
    eq(#leaderState.applicantOrder, 0)
end
