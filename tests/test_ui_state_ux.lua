local function Noop() end
local function Empty() return {} end

local widget = {
    SetAllPoints = Noop, SetPoint = Noop, ClearAllPoints = Noop, SetSize = Noop, SetHeight = Noop, SetWidth = Noop,
    SetFrameStrata = Noop, SetFrameLevel = Noop, EnableMouse = Noop, RegisterForClicks = Noop,
    SetWordWrap = Noop, SetMaxLines = Noop, SetTexture = Noop, SetRotation = Noop, SetVertexColor = Noop,
    SetGutter = Noop, SetStyle = Noop, SetRowInitializer = Noop, SetViewport = Noop, SetPixelOffset = Noop,
    SetActive = Noop, SetPrimary = Noop, SetRadius = Noop, SetSurfaceColors = Noop, SetAlpha = Noop,
    GetFrameLevel = function() return 1 end, GetWidth = function() return 800 end,
    GetHeight = function() return 600 end, GetTop = Noop, IsMouseOver = Noop,
}
widget.__index = widget
function widget:SetScript(name, action) self.scripts[name] = action end
function widget:HookScript(name, action)
    local old = self.scripts[name]
    self.scripts[name] = function(...)
        if old then old(...) end
        action(...)
    end
end
function widget:Show() self.shown = true end
function widget:Hide()
    if not self.shown then return end
    self.shown = false
    if self.scripts.OnHide then self.scripts.OnHide(self) end
end
function widget:IsShown() return self.shown end
function widget:SetShown(value) if value then self:Show() else self:Hide() end end
function widget:SetEnabled(value) self.enabled = value end
function widget:SetItems(items) self.items = items end
function widget:Clear() self.items = {} end

local function Widget()
    return setmetatable({ shown = true, enabled = true, scripts = {} }, widget)
end

local function Button(_, _, _, action)
    local button = Widget()
    button.label = Widget()
    button:SetScript("OnClick", action)
    return button
end

local function TestPicker(eq, UI, host, ctx)
    local anchor, calls = Widget(), {}
    local function Confirm(category, ids, activities, groups)
        calls[#calls + 1] = { category = category, ids = ids, activities = activities, groups = groups }
    end
    local picker = UI:NewActivityPicker(host, ctx, Confirm, false)
    local function ConfirmAll(scenario)
        calls = {}
        eq(picker.confirm.enabled, true, scenario .. " enables Search")
        picker:Commit()
        eq(#calls, 1, scenario .. " confirms once")
        if calls[1] then
            eq(calls[1].category, 2)
            eq(calls[1].ids, nil, scenario .. " searches all activities")
            eq(next(calls[1].activities), nil)
            eq(next(calls[1].groups), nil)
        end
    end
    picker:Open(anchor, 2, {}, {})
    ConfirmAll("Empty Find selection")
    picker:Open(anchor, 2, { [805] = true }, {})
    eq(picker.confirm.enabled, true, "selected dungeon enables Search")
    picker:Choose(805)
    ConfirmAll("Unchecking the last dungeon")

    picker:Open(anchor, 2, {}, {})
    picker.titleBtn.scripts.OnClick(picker.titleBtn)
    eq(picker.reversed, true)
    eq(picker.list.items[1], 827, "reversing dungeons changes visible order")
    picker:Close()
    picker:Open(anchor, 2, {}, {})
    eq(picker.reversed, true, "reopening dungeons remembers reverse order")
    eq(picker.list.items[1], 827)
    picker:Close()
    picker:Open(anchor, 116, {}, {})
    eq(picker.reversed, false, "quests start in default order")
    picker:Close()
    picker:Open(anchor, 2, {}, {})
    eq(picker.reversed, true, "visiting quests preserves dungeon order")
    eq(picker.list.items[1], 827)
    picker:Close()

    calls = {}
    local create = UI:NewActivityPicker(host, ctx, Confirm, true)
    create:Open(anchor, 2, {}, {})
    create:Commit()
    eq(#calls, 0, "Create requires an activity")
    create:Open(anchor, 2, {}, {})
    create:Choose(805)
    eq(#calls, 1, "Create accepts a selected activity")
    eq(calls[1].ids[1], 805)
end

local function TestDraft(eq, UI, host, ctx, group)
    local clears, comment = 0, Widget()
    UI.Native = {
        AcquireComment = function() return comment end, ReleaseComment = Noop,
        ClearText = function() clears = clears + 1 end,
    }
    local page = UI.Pages.create(host, Widget(), ctx)
    page:Enter()
    eq(page.draft.categoryID, 114, "new real draft uses the default category")
    eq(#page.draft.activityIDs, 0)
    eq(clears, 1, "first entry clears the native comment once")
    page:ApplyPreset({ categoryID = 2, activityIDs = { 805 } })
    eq(page.draft.categoryID, 2)
    eq(page.draft.activityIDs[1], 805)
    local clearsBeforeReopen = clears
    page:Leave()
    page:Enter()
    eq(page.draft.categoryID, 2, "reopening Create keeps the draft category")
    eq(page.draft.activityIDs[1], 805, "reopening Create keeps the selected dungeon")
    eq(clears, clearsBeforeReopen, "reopening Create keeps the native comment")
    page:Leave()

    local sandbox = setmetatable({
        isGuideSandbox = true, GetCategories = function() return { { id = 116 } } end,
        GetSandboxActivities = function() return { 903 } end, GetSandboxComment = function() return "Guide" end,
    }, { __index = group })
    UI.GetGroup = function() return sandbox end
    page:Enter()
    eq(page.draft.categoryID, 116, "guide entry starts a sandbox draft")
    eq(page.draft.activityIDs[1], 903)
    page:Leave()
    UI.GetGroup = function() return group end
    local clearsBeforeReturn = clears
    page:Enter()
    eq(page.draft.categoryID, 114, "returning from the guide starts a real draft")
    eq(#page.draft.activityIDs, 0)
    eq(clears, clearsBeforeReturn + 1, "new real draft clears the native comment once")
    page:Leave()

    local activeListing = { categoryID = 2, activityID = 805, activityIDs = { 805 }, activityName = "Graveyard", comment = "Live" }
    group.GetListing = function() return activeListing end
    UI.Native.CopyActiveEntryToFields = Noop
    page:Enter()
    page:Edit()
    eq(page.draft.activityIDs[1], 805, "editing loads the active listing activity")
    page:Leave()
    activeListing = nil
    local clearsBeforeDelistReturn = clears
    page:Enter()
    eq(#page.draft.activityIDs, 0, "delisting outside Create clears stale listing activities")
    eq(clears, clearsBeforeDelistReturn + 1, "delisting outside Create clears the native comment")
    page:Leave()
    group.GetListing = Noop
end

return function(eq, fixture)
    local env, load = fixture()
    local A = load("Locale", "Core/Events", "Platform/Compat")
    env.CreateFrame = Widget
    local first = { id = 805, groupKey = 805, name = "Graveyard" }
    local second = { id = 827, groupKey = 827, name = "Library" }
    local catalog = {
        { key = 805, name = first.name, variants = { first } },
        { key = 827, name = second.name, variants = { second } },
    }
    local group = {
        GetActivityGroups = function(_, id) return id == 2 and catalog or {} end,
        GetCategories = function() return { { id = 114 }, { id = 2 } } end,
        GetActivities = function(_, id) return id == 2 and { first, second } or {} end,
        GetActivity = function(_, id) if id == 805 then return first end end,
        GetCategory = Noop, GetListing = Noop, GetApplicants = Empty, ConsumeListingResult = Noop, IsListingPending = Noop,
        CanManageListing = function() return true end, Attach = Noop, Detach = Noop, Subscribe = Noop,
    }
    A.ActivityLabels = { Category = tostring }
    A.Platform.Roster = { Get = Empty, GetAuthority = Empty, Acquire = Noop, Release = Noop }
    A.UI = {
        GetGroup = function() return group end, T = function(_, key) return A:T(key) end,
        Members = { CreateRoster = Widget }, SetActivityIcon = Noop, SetRoleIcon = Noop,
        NewPresetsDrawer = function() return { frame = Widget(), Enter = Noop, Leave = Noop, SetEnabled = Noop } end,
    }
    local components = {
        Fill = Noop, Shadow = Noop, Element = Noop, Panel = Widget, Text = Widget, Icon = Widget, List = Widget,
        IconButton = Button, Button = Button, Navigation = Button, GameIcon = Widget,
        ChoiceTrigger = function(parent, width, action) return Button(parent, "", width, action) end,
        Field = Widget, TableHeader = Widget, MeasureTextWidth = function() return 48 end,
    }
    local ctx = {
        C = components, Theme = { media = "", muted = { 1, 1, 1 }, text = { 1, 1, 1 } },
        Motion = { Reveal = Noop, FinishPlacement = Noop, Stop = Noop, Alpha = Noop },
        SetText = Noop, CloseMenu = Noop, Color = Noop, IsHiding = Noop,
    }
    for _, file in ipairs({ "OverlayHost", "Find/ActivityPicker", "Create/Page" }) do
        setfenv(assert(loadfile("addon/LycheeGroupForever_UI/" .. file .. ".lua")), env)()
    end
    local host = { frame = Widget() }
    host.overlays = A.UI.OverlayHost:New(host.frame, ctx)
    TestPicker(eq, A.UI, host, ctx)
    TestDraft(eq, A.UI, host, ctx, group)
end
