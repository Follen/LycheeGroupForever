local _, G = ...
local A = _G.LycheeGroupForever
local strings = {
    idle = { "Ready to search", "可以搜索" },
    searching = { "Searching…", "正在搜索…" },
    done = { "Search complete", "搜索完成" },
    failed = { "Search failed", "搜索失败" },
    throttled = { "Search rate limited", "搜索过于频繁" },
    lycheeRecruit = { "Lychee recruiting", "荔枝招募中" },
    seeking = { "Looking for group", "单人求组中", "單人求組中" },
    listingExpired = { "Listing expired or was removed by the server.", "服务器已自动取消挂单（超时或受限），请稍后再试。", "伺服器已自動取消掛單（逾時或受限），請稍後再試。" },
    listingExpiredFull = { "Listing ended because the group is full.", "队伍已满员，招募已自动结束。", "隊伍已滿員，招募已自動結束。" },
    recruiting = { "Recruiting", "正在招募" },
    listingPending = { "Waiting for the game to confirm the listing…", "等待游戏确认招募操作…" },
    rolePending = { "Waiting for role confirmation…", "等待职责确认…" },
    voiceNone = { "No voice chat", "不使用语音" },
    voiceLegacy = { "In-game voice chat", "游戏内语音" },
    voiceDiscord = { "Discord voice chat", "Discord 语音" },
    voiceCustom = { "Custom voice chat", "自定义语音" },
    voiceUnavailable = { "This voice mode is unavailable.", "当前无法使用此语音方式。" },
    voiceSwitchFailed = { "Could not change the voice provider.", "无法切换语音服务。" },
    whisperStale = { "This listing has changed. Refresh the results and try again.", "这条招募已变更，请刷新结果后重试。" },
    whisperRestricted = { "Whispers are currently restricted.", "当前无法发送密语。" },
    whisperTarget = { "The group leader's name is unavailable.", "无法获取队长的姓名。" },
    whisperUnavailable = { "Could not open a whisper.", "无法打开密语。" },
    invitePermission = { "Only the group leader or an assistant can invite players.", "只有队长或助理可以邀请玩家。" },
    inviteSoloOnly = { "Only solo players can be invited directly.", "只能直接邀请单人求组玩家。" },
    listingUnavailable = { "Group listing is currently unavailable.", "当前无法使用组队招募。" },
    listingPermission = { "Only the group leader can manage the listing.", "只有队长可以管理招募。" },
    listingCapacity = { "Too many activities are selected.", "选择的活动过多。" },
    listingPartyFull = { "Your group already fills a selected activity (%d players).", "当前队伍已达到所选活动人数上限（%d 人）。" },
    listingUpdateTimeout = { "The game has not confirmed the update. Check the current listing.", "游戏尚未确认更新，请查看当前招募。" },
    publishFailed = { "Could not list the group.", "无法发布招募。" },
    updateFailed = { "Could not update the listing.", "无法更新招募。" },
    removeFailed = { "Could not end the listing.", "无法结束招募。" },
    noActiveListing = { "There is no active listing.", "当前没有进行中的招募。" },
    invalidActivity = { "Choose a valid activity.", "请选择有效的活动。" },
    invalidPreset = { "Choose valid activities and enter a preset name.", "请选择有效的活动并填写预设名称。" },
    rolesFailed = { "Could not save your listing roles.", "无法保存招募职责。" },
    searchRestricted = { "Click Search to start a search.", "请点击搜索按钮开始搜索。" },
    searchQueued = { "Waiting for the current search, then searching your latest selection.", "正在等待上次搜索结束，随后会自动搜索最新选择。" },
    searchThrottled = { "Search is limited. Click Search again in %d seconds.", "搜索过于频繁，请在 %d 秒后再次点击搜索。" },
    searchTimeout = { "The search timed out.", "搜索超时。" },
    searchFailed = { "The search did not complete.", "搜索未完成。" },
}

function G:T(key, ...)
    local entry = strings[key]
    if not entry then return A:T(key, ...) end
    local locale = A:GetLocale()
    local message = entry[(locale == "zhCN" or locale == "zhTW") and 2 or 1]
    return select("#", ...) > 0 and message:format(...) or message
end
