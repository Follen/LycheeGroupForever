local function Noop() end

local widget = {
    ClearAllPoints = Noop, SetPoint = Noop, SetWidth = Noop, SetHeight = Noop, SetSize = Noop,
    SetWordWrap = Noop, SetMaxLines = Noop, SetJustifyH = Noop, SetTexture = Noop, SetVertexColor = Noop,
    HookScript = Noop, SetScript = Noop, SetTextColors = Noop, SetValue = Noop, GetLeft = Noop,
    SetGutter = Noop, SetStyle = Noop, SetState = Noop, SetViewport = Noop, SetAvailableWidth = Noop, Update = Noop,
}
widget.__index = widget
function widget:SetText(value) self.text = value end
function widget:SetTextColor(...) self.color = table.concat({ ... }, ",") end
function widget:GetStringWidth() return #(self.text or "") * 6 end
function widget:Hide() self.shown = false end
function widget:Show() self.shown = true end
function widget:SetShown(value) self.shown = value end
function widget:IsShown() return self.shown end

local function Widget()
    return setmetatable({ shown = true }, widget)
end

local function Control()
    local control = Widget()
    control.icon, control.label, control.track, control.box = Widget(), Widget(), Widget(), Widget()
    return control
end

local function Components(rendered)
    local C = {
        Button = Control, IconButton = Control, Navigation = Control, Edit = Control, Check = Control,
        Panel = Noop, Text = Widget, Icon = Widget, GameIcon = Widget, Glyph = Widget,
        SetLineHeight = Noop, InvalidateLayout = Noop, MeasureTextWidth = widget.GetStringWidth,
    }
    function C.TableHeader(_, definitions)
        local header, x = Widget(), 0
        header.columns = {}
        for _, column in ipairs(definitions) do
            header.columns[column.key] = { x = x, width = column.width }
            x = x + column.width
        end
        return header
    end
    function C.List()
        local list = Widget()
        list.rows = {}
        function list:SetRowInitializer(init) self.initialize = init end
        function list:SetItems(ids, render)
            for index, key in ipairs(ids) do
                local row = self.rows[index]
                if not row then
                    row = Widget()
                    row.title, row.meta = Widget(), Widget()
                    self.initialize(row)
                    self.rows[index] = row
                end
                row.key = key
                render(row, key)
                rendered[key] = row
            end
        end
        return list
    end
    return C
end

return function(eq, fixture)
    local env, load = fixture()
    local A = load("Libs/LycheeUI/Core", "Locale", "Core/Events", "Core/Registry", "Core/Loader", "Platform/Compat",
        "Platform/WorldData", "Configuration", "FindPreferences", "Core", "Presentation")
    env.CreateFrame = Widget
    env.wipe = function(t) for k in pairs(t) do t[k] = nil end return t end
    local rendered = {}
    local theme = { media = "", text = { 1, 1, 1, 1 }, muted = { 0.5, 0.5, 0.5, 1 } }
    local ctx = setmetatable({ C = Components(rendered), Theme = theme }, env.LycheeUI.Context)
    A.Appearance = { GetTableState = Noop }
    A.UI = {
        T = function(_, key) return A:T(key) end, PageText = Noop, SetRoleIcon = Noop, SetActivityIcon = Noop,
        GetAvailableRoles = function() return true, true, true end,
        StatusColor = function() return theme.text end,
        Members = { CreateMarks = Widget, CreateRoster = Widget, BindGroupMarks = Noop },
    }
    setfenv(assert(loadfile("addon/LycheeGroupForever_UI/Find/Page.lua")), env)("LycheeGroupForever_UI", {})
    local group = {}
    setfenv(assert(loadfile("addon/LycheeGroupForever_Group/Domain/FilterSort.lua")), env)("LycheeGroupForever_Group", group)

    local full = "通灵学院 / 斯坦索姆 / 厄运之槌 / 黑石塔上层"
    local compact = "通灵学院 +3"
    local result = {
        id = 17, partyGUID = "P17", comment = "", name = "", activityName = compact, fullActivityName = full,
        activities = { { id = 1, name = "通灵学院" }, { id = 2, name = "斯坦索姆" },
            { id = 3, name = "厄运之槌" }, { id = 4, name = "黑石塔上层" } },
    }
    local app = { partyGUID = "P17", status = "applied", comment = "", activityName = compact, fullActivityName = full }
    function group:GetResultsView() return { rows = { result }, byID = { [17] = result }, total = 1 } end
    function group:GetFilters() return { selectedActivities = { [4] = true }, selectedGroups = {} } end
    function group:GetSearchState() return "done" end
    function group:GetActiveApplicationCount() return 1 end
    function group:GetApplications() return { app } end
    function group:GetApplicationForGUID(guid) if guid == app.partyGUID then return app end end

    local page = A.UI.Pages.find({ Element = Noop }, Widget(), ctx)
    page.group, page.category = group, 2
    page:SyncApplications()
    page:UpdateResults(nil, true)
    local row = rendered[17]
    eq(row.actPairs[1].label.text, "黑石塔上层", "Find selected activity")
    eq(row.actPairs[1].label:IsShown(), true)
    eq(row.actPairs[2].label:IsShown(), false)
    eq(row.activityMore.text, "+3", "Find other activities")
    eq(row.activityMore:IsShown(), true)
    eq(rendered.P17.actLabel.text, compact, "My Applications activity")
    eq(row.cells.title.color, table.concat(theme.muted, ","), "Find default title color")
    eq(row.cells.title.text, full, "Find default title")
    eq(rendered.P17.titleCell.text, full, "My Applications default title")

    result.name = "通灵学院/斯坦索姆/黑石塔上层"
    page:UpdateResults(nil, true)
    eq(row.cells.title.text, result.name, "Find listing name")
    eq(row.cells.title.color, table.concat(theme.muted, ","), "Find listing name color")
    result.comment = "黑上G团 蓝10起"
    page:UpdateResults(nil, true)
    eq(row.cells.title.text, result.comment, "Find custom title")
    eq(row.cells.title.color, table.concat(theme.text, ","), "Find custom title color")

    result.commentSecret, result.rawComment = true, {}
    page:UpdateResults(nil, true)
    eq(row.cells.title.text, result.rawComment, "Find secret comment passed to SetText")
    result.commentSecret = false
    page:UpdateResults(nil, true)
    eq(row.cells.title.text, result.comment, "Find restores the public title on a reused row")

    result.isFriend = true
    page:UpdateResults(nil, true)
    local friendColor = row.cells.title.color
    eq(friendColor ~= table.concat(theme.text, ","), true, "friend color overrides custom title color")
    result.comment = ""
    page:UpdateResults(nil, true)
    eq(row.cells.title.color, friendColor, "same friend color on a default title")
    eq(friendColor ~= table.concat(theme.muted, ","), true, "friend color overrides default title color")

    result.isBNetFriend = true
    page:UpdateResults(nil, true)
    local bnetColor = row.cells.title.color
    eq(bnetColor ~= friendColor, true, "local BNet friend uses BNet blue instead of char friend purple")
    result.isBNetFriend, result.isFriend, result.isGuildMate = nil, nil, true
    page:UpdateResults(nil, true)
    local guildColor = row.cells.title.color
    eq(guildColor ~= bnetColor and guildColor ~= friendColor, true, "guild mate uses distinct guild green")
    result.isGuildMate = nil

    function group:GetFilters() return { selectedActivities = {}, selectedGroups = {} } end
    result.activities = { { id = 11, name = "血色大教堂" }, { id = 12, name = "血色军械库" } }
    page:UpdateResults(nil, true)
    eq(row.actPairs[1].label.text, "血色大教堂", "unfiltered multi-activity shows primary only")
    eq(row.actPairs[2].label:IsShown(), false, "second activity pair stays hidden")
    eq(row.activityMore.text, "+1", "remaining activities collapse into +N")
    eq(row.activityMore:IsShown(), true, "more indicator shown for multi-activity row")
end
