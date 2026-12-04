local addonName, private = ...
local A = _G.LycheeGroupForever

local strings = {
    welcome = { "Thanks for using Lychee LFG. This quick guide will show you how to find a group, post a listing and take player notes.",
        "感谢您使用荔枝组队，我们创建了一个新手引导，来帮助你更好的使用它" },
    start = { "Start guide", "开始引导" },
    skip = { "Skip", "跳过" },
    prev = { "Previous", "上一步" },
    next = { "Next", "下一步" },
    finish = { "Finish", "完成" },
    counter = { "%d / %d", "%d / %d" },
    combat = { "Start the guide after combat.", "请在战斗结束后开始引导。" },
    unavailable = { "Could not open the guide window.", "无法打开引导窗口。" },
    rail = { "Choose an activity category in the Find rail to see relevant groups. Dungeon categories let you search for specific dungeons.",
        "在寻队页左侧选一个活动分类，就能查看对应的队伍。地下城分类可以按指定副本搜索。" },
    activity = { "Open the activity picker. Select the activities you want, then start the search.",
        "打开活动选择器，勾选你想参加的活动，再开始搜索。" },
    filter = { "Open Filters to narrow the list by group size, roles, friends, guildmates or player notes.",
        "打开筛选，按队伍类型、职责、好友、公会成员或玩家记录缩小范围。" },
    results = { "Double-click a result to open a whisper to the group leader. Type your message when you are ready.",
        "双击队伍即可打开给队长的密语输入框。准备好后，再输入你想说的话。" },
    comment = { "On Create, choose an activity and playstyle, then write a comment. The game displays that comment on your Forever listing.",
        "在建队页选择活动和游戏风格，再填写备注。游戏会把备注显示在你的无限服招募上。" },
    notes = { "Save a player’s first name and surname, a rating and a note. Open a player's note again from the Find tooltip.",
        "用玩家的名字和姓氏保存评价和备注。你也可以从寻队提示中再次打开这条记录。" },
    floating = { "Use Floating Window settings to show or hide the quick entry points. The floating window can take you to your active listing.",
        "打开悬浮窗设置，可以显示或隐藏快捷入口。悬浮窗可直接打开你正在发布的招募。" },
}

function private.Text(key, ...)
    local entry = strings[key]
    local value = entry[A:GetLocale() == "enUS" and 1 or 2]
    if select("#", ...) > 0 then return value:format(...) end
    return value
end
