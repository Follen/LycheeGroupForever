---- MODULE ResultsPoolFsm ----
EXTENDS Naturals, FiniteSets

CONSTANTS Mutation, RecycleMemberCountsOnReuse, SavePrevLeaderBeforeCapture
VARIABLES records, rowPool, countsPool, memberPool, setPool, leaderSetTok, leaderIndex, leakedCounts, checkPartyFacts

Listings == {1, 2}
Leaders == {1, 2}
Parties == IF checkPartyFacts THEN {1} ELSE {1, 2}
Modes == {"compact", "raid"}

RowTokens == {1, 2}
CountsTokens == {1, 2}
MemberTokens == {1, 2}
SetTokens == IF checkPartyFacts THEN 1..8 ELSE 1..2

MaxRowPool == 1
MaxCountsPool == 2
MaxMemberPool == 1
MaxSetPool == IF checkPartyFacts THEN 3 ELSE 1

FactFields == {"classes", "specs", "facts"}
EmptyFacts == [key \in FactFields |-> 0]

EmptyRow == [live |-> FALSE, rowTok |-> 0, mode |-> "compact", memberTok |-> 0,
             rosterCounts |-> 0, memberCounts |-> 0, party |-> 1, leader |-> 1,
             rosterParty |-> 1, rosterMode |-> "compact", partySets |-> EmptyFacts]

PoolSum(pool, dom) ==
    LET RECURSIVE Sum(_)
        Sum(S) == IF S = {} THEN 0
                  ELSE LET x == CHOOSE y \in S : TRUE
                       IN pool[x] + Sum(S \ {x})
    IN Sum(dom)

PushPool(pool, dom, tok, cap) ==
    IF tok = 0 THEN pool
    ELSE IF Mutation = "ignore-pool-cap" \/ PoolSum(pool, dom) < cap
         THEN [pool EXCEPT ![tok] = IF @ < 2 THEN @ + 1 ELSE 2]
         ELSE pool

LiveRowTokens == {records[id].rowTok : id \in {i \in Listings : records[i].live}} \ {0}
LiveMemberTokens == {records[id].memberTok : id \in {i \in Listings : records[i].live}} \ {0}
LiveCountsTokens ==
    ({records[id].rosterCounts : id \in {i \in Listings : records[i].live}}
     \cup {records[id].memberCounts : id \in {i \in Listings : records[i].live}}) \ {0}
PartyTokens(rs) == UNION {{rs[id].partySets[k] : k \in FactFields} : id \in Listings} \ {0}
LiveSetTokens == ({leaderSetTok[l] : l \in Leaders} \ {0}) \cup PartyTokens(records)

PickToken(pool, dom, liveSet) ==
    IF \E t \in dom : pool[t] > 0
    THEN CHOOSE t \in dom : pool[t] > 0
    ELSE CHOOSE t \in dom : t \notin liveSet

PopPool(pool, tok) ==
    IF tok = 0 \/ pool[tok] = 0 THEN pool
    ELSE [pool EXCEPT ![tok] = @ - 1]

Init ==
    /\ checkPartyFacts \in BOOLEAN
    /\ records = [id \in Listings |-> EmptyRow]
    /\ rowPool = [t \in RowTokens |-> 0]
    /\ countsPool = [t \in CountsTokens |-> 0]
    /\ memberPool = [t \in MemberTokens |-> 0]
    /\ setPool = [t \in SetTokens |-> 0]
    /\ leaderSetTok = [l \in Leaders |-> 0]
    /\ leaderIndex = [l \in Leaders |-> {}]
    /\ leakedCounts = FALSE

RecycleRowCounts(pool, row) ==
    LET p1 == PushPool(pool, CountsTokens, row.rosterCounts, MaxCountsPool)
    IN IF row.memberCounts # 0 /\ (row.memberCounts # row.rosterCounts \/ Mutation = "double-free-aliased-counts")
       THEN PushPool(p1, CountsTokens, row.memberCounts, MaxCountsPool)
       ELSE p1

ReleasePartySets(pool, row) ==
    LET p1 == PushPool(pool, SetTokens, row.partySets.classes, MaxSetPool)
        p2 == IF Mutation = "skip-party-spec-release" THEN p1
              ELSE PushPool(p1, SetTokens, row.partySets.specs, MaxSetPool)
        p3 == PushPool(p2, SetTokens, row.partySets.facts, MaxSetPool)
    IN IF Mutation = "double-free-party-classes"
       THEN PushPool(p3, SetTokens, row.partySets.classes, MaxSetPool) ELSE p3

ClearParty(row) ==
    IF Mutation = "keep-released-party-facts" THEN row ELSE [row EXCEPT !.partySets = EmptyFacts]

ReleaseLeaderSets(pool) ==
    LET p1 == PushPool(pool, SetTokens, leaderSetTok[1], MaxSetPool)
    IN PushPool(p1, SetTokens, leaderSetTok[2], MaxSetPool)

RebuildLeaderIndex(nextRecords, releasedPool) ==
    LET idx == [l \in Leaders |-> {id \in Listings : nextRecords[id].live /\ nextRecords[id].leader = l}]
        liveFacts == PartyTokens(nextRecords)
        t1 == IF idx[1] # {} THEN PickToken(releasedPool, SetTokens, liveFacts) ELSE 0
        pAfter1 == PopPool(releasedPool, t1)
        t2 == IF idx[2] # {} THEN PickToken(pAfter1, SetTokens, liveFacts \cup {t1}) ELSE 0
        pAfter2 == PopPool(pAfter1, t2)
    IN [idx |-> idx, tok |-> [l \in Leaders |-> IF l = 1 THEN t1 ELSE t2], pool |-> pAfter2]

TrackLeaderRemove(id, oldLeader, curIdx, curTok, curPool) ==
    LET nextSet == curIdx[oldLeader] \ {id}
        emptied == curIdx[oldLeader] # {} /\ nextSet = {}
        nextPool == IF emptied THEN PushPool(curPool, SetTokens, curTok[oldLeader], MaxSetPool) ELSE curPool
        nextTok == IF emptied THEN [curTok EXCEPT ![oldLeader] = 0] ELSE curTok
        nextIdx == [curIdx EXCEPT ![oldLeader] = nextSet]
    IN [idx |-> nextIdx, tok |-> nextTok, pool |-> nextPool]

TrackLeaderAdd(id, newLeader, curIdx, curTok, curPool, nextRecs) ==
    LET needTok == curTok[newLeader] = 0
        liveSets == ({curTok[l] : l \in Leaders} \ {0}) \cup PartyTokens(nextRecs)
        chosen == IF needTok THEN PickToken(curPool, SetTokens, liveSets) ELSE curTok[newLeader]
        nextPool == IF needTok THEN PopPool(curPool, chosen) ELSE curPool
        nextTok == [curTok EXCEPT ![newLeader] = chosen]
        nextIdx == [curIdx EXCEPT ![newLeader] = @ \cup {id}]
    IN [idx |-> nextIdx, tok |-> nextTok, pool |-> nextPool]

FullRefreshAdd ==
    \E id \in Listings, party \in Parties, leader \in Leaders, mode \in Modes :
        /\ ~records[id].live
        /\ LET rTok == PickToken(rowPool, RowTokens, LiveRowTokens)
               rPool1 == PopPool(rowPool, rTok)
               mTok == IF mode = "compact" THEN PickToken(memberPool, MemberTokens, LiveMemberTokens) ELSE 0
               mPool1 == IF mode = "compact" THEN PopPool(memberPool, mTok) ELSE memberPool
               cTok == IF mode = "raid" THEN PickToken(countsPool, CountsTokens, LiveCountsTokens) ELSE 0
               cPool1 == IF mode = "raid" THEN PopPool(countsPool, cTok) ELSE countsPool
               newRow == [live |-> TRUE, rowTok |-> rTok, mode |-> mode, memberTok |-> mTok,
                          rosterCounts |-> cTok, memberCounts |-> 0, party |-> party, leader |-> leader,
                          rosterParty |-> party, rosterMode |-> mode, partySets |-> EmptyFacts]
               nextRecs == [records EXCEPT ![id] = newRow]
               rebuilt == RebuildLeaderIndex(nextRecs, ReleaseLeaderSets(setPool))
           IN /\ records' = nextRecs
              /\ rowPool' = rPool1
              /\ memberPool' = mPool1
              /\ countsPool' = cPool1
              /\ leaderIndex' = rebuilt.idx
              /\ leaderSetTok' = rebuilt.tok
              /\ setPool' = rebuilt.pool
              /\ UNCHANGED leakedCounts

FullRefreshReuse ==
    \E id \in Listings, party \in Parties, leader \in Leaders, mode \in Modes :
        /\ records[id].live
        /\ LET prev == records[id]
               canReuse == (prev.party = party /\ prev.leader = leader /\ prev.mode = mode)
                           \/ Mutation = "reuse-stale-roster"
               hasSeparateMC == prev.memberCounts # 0 /\ prev.memberCounts # prev.rosterCounts
               cPoolReuse ==
                   IF hasSeparateMC /\ RecycleMemberCountsOnReuse /\ Mutation # "leak-counts-on-reuse"
                   THEN PushPool(countsPool, CountsTokens, prev.memberCounts, MaxCountsPool)
                   ELSE countsPool
               nextLeakedReuse ==
                   leakedCounts \/ (hasSeparateMC /\ ~(RecycleMemberCountsOnReuse /\ Mutation # "leak-counts-on-reuse"))
               cPoolPre ==
                   IF prev.memberCounts # 0 /\ (prev.memberCounts # prev.rosterCounts \/ Mutation = "double-free-aliased-counts")
                   THEN PushPool(countsPool, CountsTokens, prev.memberCounts, MaxCountsPool)
                   ELSE countsPool
               cPoolAfterMode ==
                   IF mode = "compact"
                   THEN PushPool(cPoolPre, CountsTokens, prev.rosterCounts, MaxCountsPool)
                   ELSE IF prev.rosterCounts # 0
                        THEN cPoolPre
                        ELSE PopPool(cPoolPre, PickToken(cPoolPre, CountsTokens, LiveCountsTokens \ {prev.memberCounts}))
               nextRosterCounts ==
                   IF mode = "compact" THEN 0
                   ELSE IF prev.rosterCounts # 0 THEN prev.rosterCounts
                   ELSE PickToken(cPoolPre, CountsTokens, LiveCountsTokens \ {prev.memberCounts})
               mPoolAfterMode ==
                   IF mode = "raid"
                   THEN PushPool(memberPool, MemberTokens, prev.memberTok, MaxMemberPool)
                   ELSE IF prev.memberTok # 0 THEN memberPool
                   ELSE PopPool(memberPool, PickToken(memberPool, MemberTokens, LiveMemberTokens))
               nextMemberTok ==
                   IF mode = "raid" THEN 0
                   ELSE IF prev.memberTok # 0 THEN prev.memberTok
                   ELSE PickToken(memberPool, MemberTokens, LiveMemberTokens)
               newRow ==
                   IF canReuse
                   THEN [prev EXCEPT !.party = party, !.leader = leader, !.mode = mode, !.memberCounts = 0]
                   ELSE [prev EXCEPT !.party = party, !.leader = leader, !.mode = mode,
                                     !.rosterParty = party, !.rosterMode = mode,
                                     !.memberTok = nextMemberTok, !.rosterCounts = nextRosterCounts,
                                     !.memberCounts = 0]
               invalidate == ~canReuse \/ mode = "raid"
               nextRecs == [records EXCEPT ![id] = IF invalidate THEN ClearParty(newRow) ELSE newRow]
               leaderPool == ReleaseLeaderSets(setPool)
               factPool == IF invalidate THEN ReleasePartySets(leaderPool, prev) ELSE leaderPool
               rebuilt == RebuildLeaderIndex(nextRecs, factPool)
           IN /\ records' = nextRecs
              /\ rowPool' = rowPool
              /\ countsPool' = IF canReuse THEN cPoolReuse ELSE cPoolAfterMode
              /\ memberPool' = IF canReuse THEN memberPool ELSE mPoolAfterMode
              /\ leakedCounts' = IF canReuse THEN nextLeakedReuse ELSE leakedCounts
              /\ leaderIndex' = rebuilt.idx
              /\ leaderSetTok' = rebuilt.tok
              /\ setPool' = rebuilt.pool

FullRefreshDrop ==
    \E id \in Listings :
        /\ records[id].live
        /\ LET prev == records[id]
               nextRecs == IF Mutation = "recycle-without-clear"
                           THEN records
                           ELSE [records EXCEPT ![id] = EmptyRow]
               rebuilt == RebuildLeaderIndex(nextRecs, ReleasePartySets(ReleaseLeaderSets(setPool), prev))
           IN /\ records' = nextRecs
              /\ rowPool' = PushPool(rowPool, RowTokens, prev.rowTok, MaxRowPool)
              /\ memberPool' = PushPool(memberPool, MemberTokens, prev.memberTok, MaxMemberPool)
              /\ countsPool' = RecycleRowCounts(countsPool, prev)
              /\ leaderIndex' = rebuilt.idx
              /\ leaderSetTok' = rebuilt.tok
              /\ setPool' = rebuilt.pool
              /\ UNCHANGED leakedCounts

PendingUpdate ==
    \E id \in Listings, party \in Parties, leader \in Leaders, mode \in Modes :
        /\ records[id].live
        /\ LET prev == records[id]
               canReuse == Mutation = "reuse-stale-roster"
               cPoolPre ==
                   IF prev.memberCounts # 0 /\ (prev.memberCounts # prev.rosterCounts \/ Mutation = "double-free-aliased-counts")
                   THEN PushPool(countsPool, CountsTokens, prev.memberCounts, MaxCountsPool)
                   ELSE countsPool
               nextRosterCounts ==
                   IF mode = "compact" THEN 0
                   ELSE IF prev.rosterCounts # 0 THEN prev.rosterCounts
                   ELSE PickToken(cPoolPre, CountsTokens, LiveCountsTokens \ {prev.memberCounts})
               cPoolAfterMode ==
                   IF mode = "compact"
                   THEN PushPool(cPoolPre, CountsTokens, prev.rosterCounts, MaxCountsPool)
                   ELSE IF prev.rosterCounts # 0 THEN cPoolPre
                   ELSE PopPool(cPoolPre, nextRosterCounts)
               nextMemberTok ==
                   IF mode = "raid" THEN 0
                   ELSE IF prev.memberTok # 0 THEN prev.memberTok
                   ELSE PickToken(memberPool, MemberTokens, LiveMemberTokens)
               mPoolAfterMode ==
                   IF mode = "raid"
                   THEN PushPool(memberPool, MemberTokens, prev.memberTok, MaxMemberPool)
                   ELSE IF prev.memberTok # 0 THEN memberPool
                   ELSE PopPool(memberPool, nextMemberTok)
               newRow ==
                   IF canReuse
                   THEN [prev EXCEPT !.party = party, !.leader = leader, !.mode = mode, !.memberCounts = 0]
                   ELSE [prev EXCEPT !.party = party, !.leader = leader, !.mode = mode,
                                     !.rosterParty = party, !.rosterMode = mode,
                                     !.memberTok = nextMemberTok, !.rosterCounts = nextRosterCounts,
                                     !.memberCounts = 0]
               updatesLeader == SavePrevLeaderBeforeCapture /\ Mutation # "skip-prev-leader-capture" /\ prev.leader # leader
               nextRecs == [records EXCEPT ![id] = ClearParty(newRow)]
               factPool == ReleasePartySets(setPool, prev)
               afterRemove == TrackLeaderRemove(id, prev.leader, leaderIndex, leaderSetTok, factPool)
               afterAdd == TrackLeaderAdd(id, leader, afterRemove.idx, afterRemove.tok, afterRemove.pool, nextRecs)
           IN /\ records' = nextRecs
              /\ rowPool' = rowPool
              /\ countsPool' = IF canReuse THEN countsPool ELSE cPoolAfterMode
              /\ memberPool' = IF canReuse THEN memberPool ELSE mPoolAfterMode
              /\ leaderIndex' = IF updatesLeader THEN afterAdd.idx ELSE leaderIndex
              /\ leaderSetTok' = IF updatesLeader THEN afterAdd.tok ELSE leaderSetTok
              /\ setPool' = IF updatesLeader THEN afterAdd.pool ELSE factPool
              /\ UNCHANGED leakedCounts

PendingDelist ==
    \E id \in Listings :
        /\ records[id].live
        /\ LET prev == records[id]
               afterRemove == TrackLeaderRemove(id, prev.leader, leaderIndex, leaderSetTok, ReleasePartySets(setPool, prev))
           IN /\ records' = [records EXCEPT ![id] = EmptyRow]
              /\ rowPool' = PushPool(rowPool, RowTokens, prev.rowTok, MaxRowPool)
              /\ memberPool' = PushPool(memberPool, MemberTokens, prev.memberTok, MaxMemberPool)
              /\ countsPool' = RecycleRowCounts(countsPool, prev)
              /\ leaderIndex' = afterRemove.idx
              /\ leaderSetTok' = afterRemove.tok
              /\ setPool' = afterRemove.pool
              /\ UNCHANGED leakedCounts

DecorateNeedRoles ==
    \E id \in Listings :
        /\ records[id].live
        /\ records[id].memberCounts = 0
        /\ LET prev == records[id]
               isRaid == prev.rosterCounts # 0
               chosen == IF isRaid THEN prev.rosterCounts
                         ELSE PickToken(countsPool, CountsTokens, LiveCountsTokens)
           IN /\ records' = [records EXCEPT ![id].memberCounts = chosen]
              /\ countsPool' = IF isRaid THEN countsPool ELSE PopPool(countsPool, chosen)
              /\ UNCHANGED <<rowPool, memberPool, setPool, leaderSetTok, leaderIndex, leakedCounts>>

ResetAll ==
    /\ \E id \in Listings : records[id].live
    /\ LET r1 == PushPool(rowPool, RowTokens, IF records[1].live THEN records[1].rowTok ELSE 0, MaxRowPool)
           r2 == PushPool(r1, RowTokens, IF records[2].live THEN records[2].rowTok ELSE 0, MaxRowPool)
           m1 == PushPool(memberPool, MemberTokens, IF records[1].live THEN records[1].memberTok ELSE 0, MaxMemberPool)
           m2 == PushPool(m1, MemberTokens, IF records[2].live THEN records[2].memberTok ELSE 0, MaxMemberPool)
           c1 == IF records[1].live THEN RecycleRowCounts(countsPool, records[1]) ELSE countsPool
           c2 == IF records[2].live THEN RecycleRowCounts(c1, records[2]) ELSE c1
           factPool == ReleasePartySets(ReleasePartySets(setPool, records[1]), records[2])
       IN /\ records' = [id \in Listings |-> EmptyRow]
          /\ rowPool' = r2
          /\ memberPool' = m2
          /\ countsPool' = c2
          /\ setPool' = ReleaseLeaderSets(factPool)
          /\ leaderSetTok' = [l \in Leaders |-> 0]
          /\ leaderIndex' = [l \in Leaders |-> {}]
          /\ UNCHANGED leakedCounts

DecorateParty ==
    /\ checkPartyFacts
    /\ \E id \in Listings, specs \in BOOLEAN :
        /\ records[id].live
        /\ LET prev == records[id]
               cleared == ClearParty(prev)
               rs == [records EXCEPT ![id] = cleared]
               live == PartyTokens(rs) \cup {leaderSetTok[l] : l \in Leaders}
               p0 == ReleasePartySets(setPool, prev)
               classes == PickToken(p0, SetTokens, live)
               p1 == PopPool(p0, classes)
               spec == IF specs THEN PickToken(p1, SetTokens, live \cup {classes}) ELSE 0
               p2 == PopPool(p1, spec)
               facts == PickToken(p2, SetTokens, live \cup {classes, spec})
           IN /\ prev.partySets.facts = 0 \/ (specs /\ prev.partySets.specs = 0)
              /\ records' = [rs EXCEPT ![id].partySets = [facts |-> facts, classes |-> classes, specs |-> spec]]
              /\ setPool' = PopPool(p2, facts)
    /\ UNCHANGED <<rowPool, countsPool, memberPool, leaderSetTok, leaderIndex, leakedCounts>>

DisablePartyFilter ==
    /\ checkPartyFacts
    /\ \E id \in Listings :
        /\ records[id].partySets.facts # 0
        /\ records' = [records EXCEPT ![id] = ClearParty(@)]
        /\ setPool' = ReleasePartySets(setPool, records[id])
    /\ UNCHANGED <<rowPool, countsPool, memberPool, leaderSetTok, leaderIndex, leakedCounts>>

Next ==
    /\ UNCHANGED checkPartyFacts
    /\ \/ FullRefreshAdd
       \/ FullRefreshReuse
       \/ FullRefreshDrop
       \/ PendingUpdate
       \/ PendingDelist
       \/ DecorateNeedRoles
       \/ DecorateParty
       \/ DisablePartyFilter
       \/ ResetAll

Owners(t) ==
    {slot \in Listings \X FactFields : records[slot[1]].partySets[slot[2]] = t}
    \cup {<<l, "leader">> : l \in {key \in Leaders : leaderSetTok[key] = t}}

PoolView ==
    IF checkPartyFacts THEN
        <<TRUE, [id \in Listings |-> [records[id] EXCEPT !.partySets = EmptyFacts]],
          rowPool, memberPool, countsPool, leaderIndex, leakedCounts,
          {<<Owners(t), setPool[t]>> : t \in SetTokens},
          [n \in 0..2 |-> Cardinality({t \in SetTokens : setPool[t] = n})]>>
    ELSE <<FALSE, records, rowPool, memberPool, countsPool, leaderIndex, leaderSetTok, setPool, leakedCounts>>

NoDoubleFree ==
    /\ \A t \in RowTokens : rowPool[t] <= 1
    /\ \A t \in CountsTokens : countsPool[t] <= 1
    /\ \A t \in MemberTokens : memberPool[t] <= 1
    /\ \A t \in SetTokens : setPool[t] <= 1

NoAliasedOwnership ==
    /\ \A t \in LiveRowTokens : rowPool[t] = 0
    /\ \A t \in LiveMemberTokens : memberPool[t] = 0
    /\ \A t \in LiveCountsTokens : countsPool[t] = 0
    /\ \A t \in LiveSetTokens : setPool[t] = 0
    /\ (records[1].live /\ records[2].live) =>
        /\ records[1].rowTok # records[2].rowTok
        /\ (records[1].memberTok # 0 /\ records[2].memberTok # 0) => records[1].memberTok # records[2].memberTok
        /\ (records[1].rosterCounts # 0 /\ records[2].rosterCounts # 0) => records[1].rosterCounts # records[2].rosterCounts
        /\ (records[1].memberCounts # 0 /\ records[2].memberCounts # 0) => records[1].memberCounts # records[2].memberCounts
        /\ (records[1].rosterCounts # 0 /\ records[2].memberCounts # 0) => records[1].rosterCounts # records[2].memberCounts
        /\ (records[1].memberCounts # 0 /\ records[2].rosterCounts # 0) => records[1].memberCounts # records[2].rosterCounts
    /\ (leaderSetTok[1] # 0 /\ leaderSetTok[2] # 0) => leaderSetTok[1] # leaderSetTok[2]

PoolCapsBounded ==
    /\ PoolSum(rowPool, RowTokens) <= MaxRowPool
    /\ PoolSum(countsPool, CountsTokens) <= MaxCountsPool
    /\ PoolSum(memberPool, MemberTokens) <= MaxMemberPool
    /\ PoolSum(setPool, SetTokens) <= MaxSetPool

CountsPoolNoLeak == ~leakedCounts

PartySetsOwned ==
    ~checkPartyFacts \/ \A t \in SetTokens :
        Cardinality(Owners(t)) + setPool[t] <= 1

PartySetsReturned ==
    ~checkPartyFacts \/ \A id \in Listings :
        LET row == records[id]
            released == Cardinality({k \in FactFields : row.partySets[k] # 0})
            size == PoolSum(setPool, SetTokens) + released
        IN PoolSum(ReleasePartySets(setPool, row), SetTokens) = IF size < MaxSetPool THEN size ELSE MaxSetPool

LeaderIndexExact ==
    /\ \A l \in Leaders :
        /\ leaderIndex[l] = {id \in Listings : records[id].live /\ records[id].leader = l}
        /\ (leaderIndex[l] = {}) <=> (leaderSetTok[l] = 0)

NoStaleRosterReuse ==
    \A id \in Listings : records[id].live =>
        /\ records[id].rosterParty = records[id].party
        /\ records[id].rosterMode = records[id].mode

====
