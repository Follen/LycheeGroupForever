local _, private = ...
local L = private.L

private.States = {
    { id = "find_team", group = "find", label = L("Teams", "寻找队伍") },
    { id = "find_team_empty", group = "find", label = L("No teams", "暂无队伍"), emptyResults = true },
    { id = "find_solo", group = "find", label = L("Solo players", "寻找散人"), intent = "solo" },
    { id = "find_solo_empty", group = "find", label = L("No solo players", "暂无散人"), intent = "solo", emptyResults = true },
    { id = "find_lychee", group = "find", label = L("Lychee teams", "荔枝队伍"), intent = "lychee" },
    { id = "find_filter_team", group = "find", label = L("Team filters", "队伍筛选"), overlay = "find.filters" },
    { id = "find_filter_solo", group = "find", label = L("Solo filters", "散人筛选"), overlay = "find.filters", intent = "solo" },
    { id = "find_activity_picker", group = "find", label = L("Activities", "选择活动"), overlay = "find.activityPicker" },
    { id = "find_favorites", group = "find", label = L("Favorites", "收藏活动"), overlay = "find.favoritesPicker" },
    { id = "find_apply_modal", group = "find", label = L("Apply", "申请入队"), overlay = "find.apply", intent = "lychee" },
    { id = "find_auto_whisper", group = "find", label = L("Auto whispers", "自动私聊"), overlay = "autoWhisper" },
    { id = "find_tooltip_lychee", group = "find", label = L("Team tooltip", "队伍详情"), overlay = "tooltip", intent = "lychee" },
    { id = "find_tooltip_solo", group = "find", label = L("Solo tooltip", "散人详情"), overlay = "tooltip", intent = "solo" },
    { id = "contacts_all", group = "contacts", label = L("All contacts", "全部联系人"), tab = "all", chat = true },
    { id = "contacts_unread", group = "contacts", label = L("Unread messages", "未读消息"), tab = "unread" },
    { id = "contacts_applications", group = "contacts", label = L("Applications", "我的申请"), tab = "applications", chat = true },
    { id = "contacts_empty", group = "contacts", label = L("No contacts", "暂无联系人"), tab = "all", emptyContacts = true },
    { id = "create_draft_solo", group = "create", label = L("Solo draft", "单人草稿"), create = "draft_solo" },
    { id = "create_draft_party", group = "create", label = L("Party leader", "小队队长"), create = "draft_party" },
    { id = "create_draft_member", group = "create", label = L("Party member", "普通队员"), create = "draft_member" },
    { id = "create_active_applicants", group = "create", label = L("Applicants", "入队申请"), create = "active_applicants" },
    { id = "create_active_whispers", group = "create", label = L("Incoming whispers", "招募私聊"), create = "active_whispers" },
    { id = "create_active_empty", group = "create", label = L("No responses", "暂无申请和私聊"), create = "active_empty" },
    { id = "notes_populated", group = "notes", label = L("Player notes", "玩家笔记") },
    { id = "notes_new", group = "notes", label = L("New note", "添加笔记"), newNote = true },
    { id = "notes_empty", group = "notes", label = L("No notes", "暂无笔记"), emptyNotes = true },
    { id = "settings_general", group = "settings", label = L("General", "常规与入口"), section = "general" },
    { id = "settings_display", group = "settings", label = L("Appearance", "外观与缩放"), section = "display" },
    { id = "settings_browse", group = "settings", label = L("Find preferences", "寻队偏好"), section = "browse" },
    { id = "settings_blocked", group = "settings", label = L("Blocked leaders", "屏蔽列表"), section = "blockedLeaders" },
    { id = "settings_floating", group = "settings", label = L("Floating window", "悬浮窗"), section = "floating" },
    { id = "settings_notes", group = "settings", label = L("Note settings", "笔记设置"), section = "notes" },
    { id = "settings_transfer", group = "settings", label = L("Import and export", "导入与导出"), section = "transfer" },
    { id = "settings_about", group = "settings", label = L("About", "关于"), section = "about" },
    { id = "settings_credits", group = "settings", label = L("Credits", "鸣谢"), section = "credits" },
    { id = "host_sidebar_collapsed", group = "host", label = L("Collapsed sidebar", "收起侧栏"), collapsed = true },
}

local overlays = {
    ["find.filters"] = function(page) page.filterBtn:Click() end,
    ["find.activityPicker"] = function(page) page:OpenPicker(page.categoryButtons[1], 2) end,
    ["find.favoritesPicker"] = function(page) page:OpenFavorites(page.favNav) end,
    ["find.apply"] = function(page, first) page:OpenApply(first) end,
    autoWhisper = function(_, _, host) host:OpenAutoWhisper("find") end,
    tooltip = function(page, first, host)
        for _, row in ipairs(page.list.rows) do
            if row.key == first.id and row:IsVisible() then
                return host:ShowTooltip(row, first, { source = "search", pinned = true, hoverAnchor = row.titleHit })
            end
        end
        error("No visible result for tooltip")
    end,
}

function private.Settle(host)
    local ctx = host:GetContext()
    ctx.Motion:StopAll()
    ctx.Motion:SetPresence(1)
    host:ClampPosition()
    host:LayoutPage(true)
    host.overlays:Reflow()
    if ctx.FlushLayouts then ctx:FlushLayouts() end
    ctx.Motion:StopAll()
end

function private.Render(host, state, group)
    local target = (state.tab or state.collapsed) and "find" or state.group
    local ok, err = host:Open(target, { section = state.section })
    if not ok then error(err) end
    local page = host.current.controller
    if target == "find" then
        page:SetRailCollapsed(state.collapsed == true, false)
        page.list:SetPixelOffset(0, false)
    elseif target == "notes" then
        page.search.box:SetText("")
        page:RefreshList()
        page:Edit(not state.newNote and page.list.ids[1] or nil, true)
    elseif state.section then
        assert(page.selected == state.section, state.section)
    end
    private.Settle(host)
    if state.tab then
        host:OpenContacts(state.chat and group.invitedKey or nil, state.tab)
    elseif state.overlay then
        overlays[state.overlay](page, group.view.rows[1], host)
        assert(host.overlays.entries[state.overlay].order, state.overlay)
    end
    private.Settle(host)
end
