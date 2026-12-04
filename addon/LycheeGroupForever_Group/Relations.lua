local _, G = ...
local A = _G.LycheeGroupForever
local C, I = A.Platform.Compat, A.Platform.Identity
local R = { count = 0 }
G.Relations = R

local owners, indexes, dirty = {}, {}, {}
local events = {
    FRIENDLIST_UPDATE = "character",
    BN_FRIEND_LIST_SIZE_CHANGED = "bnet", BN_FRIEND_INFO_CHANGED = "bnet",
    BN_FRIEND_ACCOUNT_ONLINE = "bnet", BN_FRIEND_ACCOUNT_OFFLINE = "bnet",
    BN_CONNECTED = "bnet", BN_DISCONNECTED = "bnet",
    GUILD_ROSTER_UPDATE = "guild", PLAYER_GUILD_UPDATE = "guild", CLUB_ADDED = "guild",
    CLUB_MEMBER_ADDED = "guild", CLUB_MEMBER_REMOVED = "guild",
    CLUB_MEMBER_UPDATED = "guild", CLUB_MEMBERS_UPDATED = "guild",
}
R.events = events

local function PublicTable(value)
    value = C.CleanValue(value)
    if type(value) == "table" then return value end
end

local function Put(map, name, guid)
    local key = I.CanonicalKey(name)
    guid = C.CleanValue(guid)
    if key then map.names[key] = true end
    if type(guid) == "string" and guid ~= "" then map.guids[guid] = true end
end

local function ReadCharacter(map)
    if not C_FriendList.IsLegacyFriendSystemEnabled() then return end
    for index = 1, C.CleanValue(C_FriendList.GetNumFriends(), 0) do
        local info = PublicTable(C_FriendList.GetFriendInfoByIndex(index))
        if info then Put(map, info.name, info.guid) end
    end
end

local function ReadBnet(map)
    local count = C.CleanValue(BNGetNumFriends(), 0)
    for index = 1, count do
        local accounts = C.CleanValue(C_BattleNet.GetFriendNumGameAccounts(index), 0)
        for account = 1, accounts do
            local info = PublicTable(C_BattleNet.GetFriendGameAccountInfo(index, account))
            if info and C.CleanValue(info.clientProgram) == BNET_CLIENT_WOW
                and C.CleanValue(info.wowProjectID) == WOW_PROJECT_ID and C.CleanValue(info.isOnline) == true
                and C.CleanValue(info.isInCurrentRegion) == true then
                Put(map, info.characterName, info.playerGuid)
            end
        end
    end
end

local function ReadGuild(map)
    for _, member in ipairs(C.GetGuildClubMembers() or {}) do Put(map, member.name, member.guid) end
end

local readers = { character = ReadCharacter, bnet = ReadBnet, guild = ReadGuild }

function R:Acquire(owner)
    assert(owner ~= nil, "relations consumer requires an owner")
    if owners[owner] then return end
    owners[owner], self.count = true, self.count + 1
    G.Game:RefreshSubscriptions()
end

function R:Release(owner)
    if not owners[owner] then return end
    owners[owner], self.count = nil, self.count - 1
    if self.count == 0 then indexes, dirty = {}, {} end
    G.Game:RefreshSubscriptions()
end

function R:Invalidate(source)
    if source then
        dirty[source] = true
    else
        indexes, dirty = {}, {}
    end
end

local function Matches(source, key, guid)
    local index = indexes[source]
    if not index or dirty[source] then
        index = { names = {}, guids = {} }
        readers[source](index)
        indexes[source], dirty[source] = index, nil
    end
    return index.names[key] == true or index.guids[guid] == true
end

function R:Decorate(row, key, guid)
    if self.count == 0 or C.InChatLockdown() then return end
    key, guid = C.CleanValue(key), C.CleanValue(guid)
    if not key and not guid then return end
    row.isBNetFriend = Matches("bnet", key, guid)
    row.isCharFriend = Matches("character", key, guid)
    row.isGuildMate = Matches("guild", key, guid)
    row.isFriend = row.isBNetFriend or row.isCharFriend
end
