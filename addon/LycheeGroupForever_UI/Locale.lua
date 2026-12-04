local A = _G.LycheeGroupForever
A.UI = A.UI or {}
local UI = A.UI
UI.Pages = UI.Pages or {}

local strings = {
    find = { "Find a Group", "寻求组队" },
    create = { "Create a Group", "创建组队" },
    notes = { "Player Notes", "荔枝笔记" },
    brandName = { "Lychee", "荔枝" },
    brandSuffix = { " LFG", "组队" },
    pageUnavailable = { "The %s page is unavailable.", "%s 页面暂不可用。" },
    searchNow = { "Search groups", "开始搜索" },
    findEmptyTitle = { "Search to find groups", "点击搜索，开始找队伍" },
    noResultsHelp = { "Try fewer filters, or search again for the latest groups.", "试试减少筛选条件，或再次搜索最新队伍。" },
    searchFailedTitle = { "Search did not complete", "这次搜索未完成" },
    searchWaitingTitle = { "Waiting to resume search", "等待搜索恢复" },
    searchPendingHelp = { "Fetching groups for the selected activity.", "正在获取当前活动的队伍。" },
    chooseActivity = { "Choose an activity", "选择活动" },
    choosePlaystyle = { "Choose a playstyle", "选择玩法风格" },
    playstyle = { "Playstyle", "玩法风格" },
    currentListing = { "Current listing", "当前招募" },
    rosterEmpty = { "Your group members appear here.", "队伍成员将在这里显示。" },
    noActivity = { "Choose an activity first.", "请先选择活动。" },
    preset = { "Preset", "预设" },
    presets = { "Presets", "招募预设" },
    savePreset = { "Save preset", "保存预设" },
    editPreset = { "Edit preset", "编辑预设" },
    deletePreset = { "Delete preset", "删除预设" },
    presetName = { "Preset name", "预设名称" },
    favorite = { "Favorite", "收藏" },
    favorites = { "Favorites", "收藏夹" },
    notesEmptyTitle = { "No player notes yet", "还没有玩家记录" },
    notesIdentityHint = { "Player name", "玩家姓名" },
    noteSearch = { "Search players or reasons", "搜索玩家或理由" },
    nameRequired = { "Enter a player name.", "请填写玩家名。" },
    back = { "Back", "返回" },
    friendBnet = { "Battle.net friend", "战网好友" },
    friendChar = { "In-game friend", "角色好友" },
    friendGuild = { "Guildmate", "同公会" },
    crossFaction = { "Cross-faction", "跨阵营" },
    defeatedEncounters = { "Defeated bosses (%d)", "已击败的首领（%d）" },
    noDefeatedEncounters = { "No bosses defeated", "尚未击败首领" },
    unknownEncounters = { "Boss progress unavailable", "首领进度未知" },
    blocked = { "Blocked", "已屏蔽" },
    recommended = { "Recommended", "推荐" },
    nativeUnavailable = { "The game’s description field is unavailable right now.", "游戏的原生说明输入框暂不可用。" },
    nativeAuthenticator = { "An Authenticator is required to enter a description.", "填写说明需要绑定安全令。" },
    nativeRequired = { "Enter a description for your group.", "请输入队伍说明。" },
    import = { "Import", "导入" },
    export = { "Export", "导出" },
    selectAll = { "Select all", "全选" },
    copyHint = { "Press Ctrl+C to copy the selected text.", "按 Ctrl+C 复制已选中的文本。" },
    importHelp = { "Paste LN- text to merge notes by player identity.", "粘贴 LN- 文本，导入后按玩家身份合并。" },
    themeImportHelp = { "Paste the theme text. The selected theme takes effect after reload.", "粘贴主题文本。选择主题后，重载界面生效。" },
    importNotes = { "Import notes", "导入笔记" },
    exportNotes = { "Export notes", "导出笔记" },
    importTheme = { "Import theme", "导入主题" },
    exportTheme = { "Export theme", "导出主题" },
    importResult = { "%d notes imported.", "已导入 %d 条笔记。" },
    themeImportResult = { "Theme imported. Reload to apply a pending theme change.", "主题已导入。若切换了主题，请重载界面。" },
    invalidData = { "The transfer text is invalid.", "导入文本格式无效。" },
    transferFailed = { "The transfer could not be completed.", "无法完成导入或导出。" },
    theme = { "Interface theme", "界面主题" },
    themeDefault = { "Default theme", "默认主题" },
    themeFrosted = { "Frosted glass", "透明毛玻璃" },
    themeHelp = { "Changes the appearance of the main and floating windows after reload.", "切换主窗口与悬浮窗外观，重载后生效。" },
    reload = { "Reload interface", "重载界面" },
    credits = { "Credits", "鸣谢" },
    addonVersion = { "Version", "版本" },
    addonAuthor = { "Author", "作者" },
    metadataMissing = { "Unavailable", "未提供" },
    otherAddons = { "More addons", "其他插件" },
    lycheeLauncher = { "Lychee Launcher", "荔枝启动器" },
    lycheeLauncherHelp = { "Find spells, items and settings from one search.", "在一个搜索框中查找技能、物品与设置。" },
    lycheeTalent = { "Lychee Talent", "荔枝天赋" },
    lycheeTalentHelp = { "Browse and save talent builds.", "浏览和保存天赋方案。" },
    newBeeBox = { "NewBeeBox", "新手盒子" },
    neteaseDD = { "NetEase DD", "网易 DD" },
    downloadLink = { "Download link", "下载链接" },
    copyDownloadLink = { "Copy download link", "复制下载链接" },
    soulRevival = { "Soul Revival", "灵魂复苏" },
    rurutia = { "Rurutia", "Rurutia" },
    douyin = { "Douyin", "抖音" },
    bilibili = { "Bilibili", "哔哩哔哩" },
}

function UI:T(key, ...)
    local entry = strings[key]
    if not entry then return A:T(key, ...) end
    local locale = A:GetLocale()
    local value = entry[(locale == "zhCN" or locale == "zhTW") and 2 or 1]
    if select("#", ...) > 0 then return value:format(...) end
    return value
end

UI.L = setmetatable({}, {
    __index = function(_, key) return UI:T(key) end,
})
