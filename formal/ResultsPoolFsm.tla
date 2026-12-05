---- MODULE ResultsPoolFsm ----
EXTENDS Naturals, FiniteSets

CONSTANTS Mutation, RecycleMemberCountsOnReuse, SavePrevLeaderBeforeCapture
VARIABLES records, rowPool, countsPool, memberPool, setPool, leaderSetTok, leaderIndex, leakedCounts

Listings == {1, 2}
Leaders == {1, 2}
Parties == {1, 2}
Modes == {"compact", "raid"}

RowTokens == {1, 2}
CountsTokens == {1, 2}
MemberTokens == {1, 2}
SetTokens == {1, 2}

MaxRowPool == 1
MaxCountsPool == 2
MaxMemberPool == 1
MaxSetPool == 1

EmptyRow == [live |-> FALSE, rowTok |-> 0, mode |-> "compact", memberTok |-> 0,
             rosterCounts |-> 0, memberCounts |-> 0, party |-> 1, leader |-> 1,
             rosterParty |-> 1, rosterMode |-> "compact"]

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
LiveSetTokens == {leaderSetTok[l] : l \in Leaders} \ {0}

PickToken(pool, dom, liveSet) ==
    IF \E t \in dom : pool[t] > 0
    THEN CHOOSE t \in dom : pool[t] > 0
    ELSE CHOOSE t \in dom : t \notin liveSet

PopPool(pool, tok) ==
    IF tok = 0 \/ pool[tok] = 0 THEN pool
    ELSE [pool EXCEPT ![tok] = @ - 1]

Init ==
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

RebuildLeaderIndex(nextRecords, curSetPool, curLeaderSetTok) ==
    LET releasedPool ==
            LET p1 == PushPool(curSetPool, SetTokens, curLeaderSetTok[1], MaxSetPool)
            IN PushPool(p1, SetTokens, curLeaderSetTok[2], MaxSetPool)
        idx == [l \in Leaders |-> {id \in Listings : nextRecords[id].live /\ nextRecords[id].leader = l}]
        t1 == IF idx[1] # {} THEN PickToken(releasedPool, SetTokens, {}) ELSE 0
        pAfter1 == PopPool(releasedPool, t1)
        t2 == IF idx[2] # {} THEN PickToken(pAfter1, SetTokens, IF t1 = 0 THEN {} ELSE {t1}) ELSE 0
        pAfter2 == PopPool(pAfter1, t2)
    IN [idx |-> idx, tok |-> [l \in Leaders |-> IF l = 1 THEN t1 ELSE t2], pool |-> pAfter2]

TrackLeaderRemove(id, oldLeader, curIdx, curTok, curPool) ==
    LET nextSet == curIdx[oldLeader] \ {id}
        emptied == curIdx[oldLeader] # {} /\ nextSet = {}
        nextPool == IF emptied THEN PushPool(curPool, SetTokens, curTok[oldLeader], MaxSetPool) ELSE curPool
        nextTok == IF emptied THEN [curTok EXCEPT ![oldLeader] = 0] ELSE curTok
        nextIdx == [curIdx EXCEPT ![oldLeader] = nextSet]
    IN [idx |-> nextIdx, tok |-> nextTok, pool |-> nextPool]

TrackLeaderAdd(id, newLeader, curIdx, curTok, curPool) ==
    LET needTok == curTok[newLeader] = 0
        liveSets == {curTok[l] : l \in Leaders} \ {0}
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
                          rosterParty |-> party, rosterMode |-> mode]
               nextRecs == [records EXCEPT ![id] = newRow]
               rebuilt == RebuildLeaderIndex(nextRecs, setPool, leaderSetTok)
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
               nextRecs == [records EXCEPT ![id] = newRow]
               rebuilt == RebuildLeaderIndex(nextRecs, setPool, leaderSetTok)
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
               rebuilt == RebuildLeaderIndex(nextRecs, setPool, leaderSetTok)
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
               afterRemove == TrackLeaderRemove(id, prev.leader, leaderIndex, leaderSetTok, setPool)
               afterAdd == TrackLeaderAdd(id, leader, afterRemove.idx, afterRemove.tok, afterRemove.pool)
           IN /\ records' = [records EXCEPT ![id] = newRow]
              /\ rowPool' = rowPool
              /\ countsPool' = IF canReuse THEN countsPool ELSE cPoolAfterMode
              /\ memberPool' = IF canReuse THEN memberPool ELSE mPoolAfterMode
              /\ leaderIndex' = IF updatesLeader THEN afterAdd.idx ELSE leaderIndex
              /\ leaderSetTok' = IF updatesLeader THEN afterAdd.tok ELSE leaderSetTok
              /\ setPool' = IF updatesLeader THEN afterAdd.pool ELSE setPool
              /\ UNCHANGED leakedCounts

PendingDelist ==
    \E id \in Listings :
        /\ records[id].live
        /\ LET prev == records[id]
               afterRemove == TrackLeaderRemove(id, prev.leader, leaderIndex, leaderSetTok, setPool)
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
           s1 == PushPool(setPool, SetTokens, leaderSetTok[1], MaxSetPool)
           s2 == PushPool(s1, SetTokens, leaderSetTok[2], MaxSetPool)
       IN /\ records' = [id \in Listings |-> EmptyRow]
          /\ rowPool' = r2
          /\ memberPool' = m2
          /\ countsPool' = c2
          /\ setPool' = s2
          /\ leaderSetTok' = [l \in Leaders |-> 0]
          /\ leaderIndex' = [l \in Leaders |-> {}]
          /\ UNCHANGED leakedCounts

Next ==
    \/ FullRefreshAdd
    \/ FullRefreshReuse
    \/ FullRefreshDrop
    \/ PendingUpdate
    \/ PendingDelist
    \/ DecorateNeedRoles
    \/ ResetAll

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

LeaderIndexExact ==
    /\ \A l \in Leaders :
        /\ leaderIndex[l] = {id \in Listings : records[id].live /\ records[id].leader = l}
        /\ (leaderIndex[l] = {}) <=> (leaderSetTok[l] = 0)

NoStaleRosterReuse ==
    \A id \in Listings : records[id].live =>
        /\ records[id].rosterParty = records[id].party
        /\ records[id].rosterMode = records[id].mode

====
