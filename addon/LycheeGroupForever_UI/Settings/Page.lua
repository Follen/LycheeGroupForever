local addonName, private = ...
local A = _G.LycheeGroupForever
local UI = A.UI or {}
A.UI = UI
UI.Pages = UI.Pages or {}

local Registry, Events = A.Registry, A.Events
local Theme = A.API.Theme
local Page = {}
Page.__index = Page
local bindingAction = "LYCHEEGROUPFOREVER_TOGGLE"
local linkPadding, linkIconSize, linkIconGap = 16, 18, 8

local function S(en, zh)
    return A:GetLocale() == "enUS" and en or zh
end

local function Local(en, zh)
    return function() return S(en, zh) end
end

local function Resolve(value)
    if type(value) == "function" then return value() end
    return value
end

local function Choice(value, en, zh)
    return { value = value, label = S(en, zh) }
end

local function ThemeName(theme)
    if theme.id == "lycheegroupforever.default" then return S("Default Dark", "默认深色") end
    if theme.id == "lycheegroupforever.frosted" then return S("Frosted Glass", "透明毛玻璃") end
    return theme.name
end

local function ThemeChoices()
    local items = {}
    for _, theme in ipairs(Theme:List()) do
        items[#items + 1] = { value = theme.id, label = ThemeName(theme) }
    end
    table.sort(items, function(a, b)
        local first = "lycheegroupforever.default"
        local second = "lycheegroupforever.frosted"
        if a.value == b.value then return false end
        if a.value == first or b.value == first then return a.value == first end
        if a.value == second or b.value == second then return a.value == second end
        if a.label == b.label then return a.value < b.value end
        return a.label < b.label
    end)
    return items
end

local fontLabels = {}

local function FontChoices()
    local items = { Choice("default", "LycheeFont", "荔枝字体"), Choice("game", "Game Default", "游戏默认") }
    fontLabels = {}
    for _, item in ipairs(A.Fonts:Choices()) do
        items[#items + 1] = item
        fontLabels[item.value] = item.label
    end
    return items
end

local function FontName(value)
    if value == "default" then return S("LycheeFont", "荔枝字体") end
    if value == "game" then return S("Game Default", "游戏默认") end
    return fontLabels[value] or (value and value:match("([^\\/]+)%.[^%.]+$")) or S("Installed font", "已选字体")
end

local function OpenThemeTransfer(mode)
    return UI:OpenTransferModal({ kind = "theme", mode = mode, activate = true })
end

local function ExportThemeHelp()
    local status = Theme:GetStatus()
    for _, theme in ipairs(Theme:List()) do
        if theme.id == status.selected then
            local label = status.pending and S("Pending theme", "待生效主题") or S("Current theme", "当前主题")
            return label .. " · " .. ThemeName(theme)
        end
    end
end

local function IntegrationStatus()
    local api, adapters = A.API.Floating, A.Adapters
    local broker = adapters and adapters.DataBroker
    if not api:IsAvailable() then return S("Disabled", "已关闭") end
    if api.IsAttached and api:IsAttached() then return S("Connected to external bar", "已接入外部信息条") end
    if broker and broker.object then return S("External bar interface ready", "信息条接口已就绪") end
    return S("Ready for a compatible bar", "等待兼容的信息条插件")
end

local function Register(id, order, title, rows, extra)
    local section = { order = order, title = title, rows = rows }
    if extra then
        for key, value in pairs(extra) do section[key] = value end
    end
    Registry:RegisterSettingsSection(id, section)
end

local function Toggle(key, en, zh, help)
    return { kind = "toggle", key = key, label = Local(en, zh), help = help }
end

local function Slider(key, min, max, en, zh, help, commitOnRelease)
    return { kind = "slider", key = key, min = min, max = max, step = 5,
        label = Local(en, zh), help = help, commitOnRelease = commitOnRelease }
end

local function Action(id, en, zh, action, help)
    return { kind = "action", id = id, label = Local(en, zh), help = help,
        button = id == "autoWhisper" and Local("Edit templates", "编辑模板")
            or id == "themeImport" and Local("Paste code", "粘贴导入") or Local("Copy code", "复制导出码"), action = action }
end

local definitions = {}
for path, definition in pairs({
    ["settings.notesRemindOnInvite"] = { default = true },
    ["settings.notesRemindOnParty"] = { default = true },
}) do
    if A.Configuration.definitions[path] == nil then definitions[path] = definition end
end
assert(A.Configuration:RegisterDefinitions(definitions))

local builtInRegistered
local function EnsureBuiltInSections()
    if builtInRegistered then return end
    builtInRegistered = true
    Register("general", 10, Local("General", "常规"), {
        { kind = "choice", key = "language", label = Local("Language", "语言"),
            choices = function() return { Choice("auto", "Game language", "跟随游戏"),
                { value = "zhCN", label = "简体中文" }, { value = "zhTW", label = "繁體中文" }, { value = "enUS", label = "English" } } end },
        { kind = "binding", label = Local("Toggle Lychee LFG", "开关荔枝组队") },
        Action("autoWhisper", "Whisper templates", "私聊模板", function() UI:OpenAutoWhisper() end),
    })

    local defaultScale = Local("Default 100%", "默认 100%")
    Register("display", 20, Local("Appearance and Scale", "外观与缩放"), {
        { kind = "choice", label = Local("Theme", "主题"), help = Local("Reload required", "需重载界面"),
            choices = ThemeChoices, get = function() return Theme:GetStatus().selected end, set = function(value) return Theme:Activate(value) end },
        { kind = "action", label = Local("Theme pending", "主题待生效"),
            button = Local("Reload interface", "重载界面"), action = ReloadUI, visible = function() return Theme:GetStatus().pending end },
        { kind = "choice", key = "font", label = Local("UI font", "界面字体"),
            choices = FontChoices, valueLabel = FontName },
        Slider("fontScale", 70, 130, "Font size", "字体大小", defaultScale),
        Slider("uiScale", 75, 125, "Window scale", "主窗口缩放", Local("Applies on release", "松开滑块生效"), true),
        { kind = "choice", key = "windowStrata", label = Local("Window layer", "窗口层级"),
            help = Local("Lower this to keep bags and character panels in front", "调低后可让背包和角色面板显示在前面"),
            choices = function() return { Choice("HIGH", "High (default)", "高（默认）"),
                Choice("MEDIUM", "Normal", "普通"), Choice("LOW", "Low", "低") } end },
        Toggle("reduceMotion", "Reduced motion", "减少动态效果", Local("Disable window and button transitions", "关闭窗口与按钮过渡动画")),
    })

    Register("browse", 30, Local("Find a Group", "寻队偏好"), {
        Slider("memberIconScale", 75, 175, "Member icon size", "成员图标大小", defaultScale),
        { kind = "choice", key = "memberIconShape", label = Local("Member icon shape", "成员图标形状"),
            choices = function() return { Choice("square", "Square", "圆角方形"), Choice("circle", "Circle", "圆形") } end },
        Toggle("memberClassBorder", "Class color border", "职业颜色边框"),
        Toggle("memberLeaderMark", "Leader crown", "队长皇冠"),
        { kind = "choice", key = "defaultSort", label = Local("Default sort", "默认排序"),
            choices = function() return { Choice("default", "Game order", "游戏默认"), Choice("oldest", "Oldest listings", "最早发布"),
                Choice("newest", "Newest listings", "最近发布"), Choice("level", "Level", "等级"),
                Choice("activity", "Activity", "活动"), Choice("leader", "Leader", "队长") } end,
            set = function(value)
                local ok, err = A:SetSetting("defaultSort", value)
                if ok and A.FindPreferences and A.FindPreferences.SetSort then
                    A.FindPreferences:SetSort(value)
                    local group = A:GetService("group")
                    if group and group.SetFilters then
                        local category = (group.GetCategory and group:GetCategory()) or A.FindPreferences:InitialCategory()
                        group:SetFilters(A.FindPreferences:Category(category))
                    end
                end
                return ok, err
            end },
        Toggle("autoAcceptInvite", "Auto-accept invite", "自动进组", function() return UI:T("acceptScope") end),
    })

    Register("blockedLeaders", 35, Local("Blocked Leaders", "屏蔽列表"), {}, { kind = "blockedLeaders" })

    Register("floating", 40, Local("Floating Window", "悬浮窗与入口"), {
        Toggle("floating", "Floating window", "悬浮窗"),
        Toggle("minimap", "Minimap button", "小地图按钮"),
        Toggle("nativeLFGEntry", "Native queue eye", "接管小地图组队眼睛",
            Local("Opens Lychee while recruiting or applying", "招募或申请期间，点击打开荔枝组队")),
        Toggle("floatingCompatibility", "External bar integration", "外部信息条接入"),
        { kind = "status", label = Local("Integration status", "接入状态"), get = IntegrationStatus },
    })

    Register("notes", 50, Local("Lychee Notes", "荔枝笔记"), {
        Toggle("notesEnabled", "Player notes", "启用玩家笔记", Local("Mark players in results and applications", "在寻队和申请列表标记有笔记的玩家")),
        Toggle("notesRemindOnInvite", "Invite reminder", "邀请提醒", Local("Show the inviter's note in chat", "在聊天框显示邀请人的备注")),
        Toggle("notesRemindOnParty", "Party join reminder", "入队提醒", Local("Show party members' notes in chat", "在聊天框显示队友的备注")),
    })

    Register("transfer", 60, Local("Import / Export", "主题导入与导出"), {
        Action("themeImport", "Import theme", "导入主题", function() OpenThemeTransfer("import") end,
            Local("Selected on import. Reload required.", "导入后自动切换，需重载界面")),
        Action("themeExport", "Export theme", "导出主题", function() OpenThemeTransfer("export") end, ExportThemeHelp),
    })

    Register("about", 70, Local("About", "关于"), {
        { kind = "aboutHeader", help = Local("Forever (16001) · /lgf", "无限服 (16001) · /lgf") },
    })

    Register("credits", 80, Local("Credits", "鸣谢"), {
        { kind = "links", portrait = true, label = "@露露缇娅", icon = "credits-rurutia.tga", links = {
            { "bilibili", "https://space.bilibili.com/455259", "credits-bilibili.tga" },
            { "douyin", "https://v.douyin.com/U6Jk7GPitmk/", "credits-douyin.tga" },
        } },
        { kind = "links", portrait = true, label = "@灵魂复苏", icon = "credits-soul-revival.tga", links = {
            { "bilibili", "https://space.bilibili.com/10420749", "credits-bilibili.tga" },
            { "douyin", "https://v.douyin.com/UD4dIzYrhao/", "credits-douyin.tga" },
        } },
    })
end

local function BindingContext()
    return C_KeyBindings.GetBindingContextForAction(bindingAction)
end

function Page:StopCapture()
    self.capturing, self.bindingConflict = nil, nil
    self.events:EnableKeyboard(false)
end

function Page:CancelBindingCapture()
    if not (self.capturing or self.bindingConflict or self.deferred) then return false end
    self.deferred = nil
    self:StopCapture()
    self:Sync()
    return true
end

function Page:ApplyBinding(key, confirmed)
    self:StopCapture()
    if InCombatLockdown() then
        self.deferred = { key = key, confirmed = confirmed }
        self:Sync()
        return
    end
    local context = BindingContext()
    local previous = GetBindingKey(bindingAction, nil, context)
    local occupied = GetBindingAction(key, nil, context)
    if occupied == bindingAction then self:Sync(); return end
    if occupied ~= "" and occupied ~= nil and occupied ~= confirmed then
        self.bindingConflict = { key = key, action = occupied }
        self:Sync()
        return
    end
    if not SetBinding(key, bindingAction, context) then
        UI:ShowNotice(A:T("bindingFailed"))
    else
        local removed = not previous or SetBinding(previous, nil, context)
        if not removed or not A.Platform.Compat.SaveBindings() then
            SetBinding(key, occupied ~= "" and occupied or nil, context)
            if previous then SetBinding(previous, bindingAction, context) end
            UI:ShowNotice(A:T("bindingFailed"))
        end
    end
    self:Sync()
end

function Page:CaptureBinding()
    if UI.sandboxGroup then return end
    local conflict = self.bindingConflict
    if conflict then return self:ApplyBinding(conflict.key, conflict.action) end
    if self.capturing or self.deferred then
        self.deferred = nil
        self:StopCapture()
    elseif InCombatLockdown() then
        self.deferred = {}
    else
        self.ctx:ClearFocus()
        self.capturing = true
        self.events:EnableKeyboard(true)
        self.events:SetPropagateKeyboardInput(false)
    end
    self:Sync()
end

local modifiers = {
    LSHIFT = true, RSHIFT = true, LCTRL = true, RCTRL = true, LALT = true, RALT = true,
    LALTGR = true, RALTGR = true, UNKNOWN = true,
}

function Page:OnKeyDown(key)
    if not self.capturing then return end
    if key == "ESCAPE" then
        self:StopCapture()
        self:Sync()
        return
    end
    if modifiers[key] then return end
    local modifier = (IsAltKeyDown() and "ALT-" or "") .. (IsControlKeyDown() and "CTRL-" or "")
        .. (IsShiftKeyDown() and "SHIFT-" or "")
    self:ApplyBinding(modifier .. key)
end

function Page:SyncBinding(row)
    local key = GetBindingKey(bindingAction, nil, BindingContext())
    local detail = key and A:T("bindingCurrent", "[ " .. GetBindingText(key) .. " ]") or A:T("bindingUnbound")
    local button = A:T("bindingChange")
    if self.capturing then
        detail, button = A:T("bindingListen"), A:T("cancel")
    elseif self.deferred then
        detail, button = A:T("bindingCombat"), A:T("cancel")
    elseif self.bindingConflict then
        local conflict = self.bindingConflict
        detail = S("Key already bound to ", "该按键已绑定到 ") .. (GetBindingName(conflict.action) or conflict.action)
        button = S("Replace binding", "覆盖按键")
    end
    row.cancel:SetShown(self.bindingConflict ~= nil or key ~= nil and not self.capturing and not self.deferred)
    self.ctx:SetText(row.cancel.label, self.bindingConflict and A:T("cancel") or S("Unbind", "解除绑定"))
    row.cancel:SetTextColors(self.bindingConflict and "muted" or "brand", "text", "text")
    self.ctx:SetText(row.help, detail)
    self.ctx:SetText(row.control.label, button)
end

local function RowValue(row)
    if row.get then return row.get() end
    return A:GetSetting(row.key)
end

function Page:SetValue(definition, value)
    if UI.sandboxGroup then return self:Sync() end
    local ok, err
    if definition.set then ok, err = definition.set(value)
    else ok, err = A:SetSetting(definition.key, value) end
    if not ok and err then UI:ShowNotice(err) end
    self:Sync()
end

local function RowLabel(definition, value)
    if definition.valueLabel then return definition.valueLabel(value) end
    for _, option in ipairs(Resolve(definition.choices)) do
        if value == option.value then return option.label end
    end
    return tostring(value or "")
end

function Page:BuildRow(panel, definition)
    local C = self.ctx.C
    local row = CreateFrame("Frame", nil, panel.canvas)
    row.definition = definition
    C.Panel(row, "surfaceContainer", 12)
    if definition.key == "memberIconScale" or definition.key == "defaultSort" then
        local text = definition.key == "memberIconScale" and S("Member icons", "成员图标") or S("Results and invites", "列表与邀请")
        row.section = C.Text(panel.canvas, text, "font14", "muted")
        row.section:SetPoint("BOTTOMLEFT", row, "TOPLEFT", 6, 8)
    end
    row.label = C.Text(row, "", "font16", "text")
    row.label:SetWordWrap(true)
    local kind = definition.kind or "status"
    if definition.help or kind == "binding" then
        row.help = C.Text(row, "", "font14", "muted")
        row.help:SetWordWrap(true)
    end
    if kind == "toggle" then
        row.control = C.Check(row, "", function(value) self:SetValue(definition, value) end)
        row.control.label:Hide()
        row.control:SetWidth(self.ctx.Theme.switchWidth)
    elseif kind == "choice" then
        row.control = C.Choice(row, 200, function() return Resolve(definition.choices) end,
            function(value) self:SetValue(definition, value) end)
    elseif kind == "slider" then
        row.value = C.Text(row, "", "font14", "text")
        row.value:SetPoint("RIGHT", -16, 0)
        row.value:SetJustifyH("RIGHT")
        local function Preview(value)
            self.ctx:SetText(row.value, string.format("%d%%", value))
        end
        row.control = C.Slider(row, 128, definition.min, definition.max, definition.step, function(value)
            Preview(value)
            self:SetValue(definition, value)
        end, { commitOnRelease = definition.commitOnRelease, onPreview = Preview })
    elseif kind == "action" then
        row.control = C.Button(row, "", 200, function()
            if not UI.sandboxGroup or definition.id == "autoWhisper" then definition.action(self, row) end
        end, { variant = "tonal" })
    elseif kind == "binding" then
        row.control = C.Button(row, "", 200, function() self:CaptureBinding() end, { variant = "tonal" })
        row.cancel = C.Button(row, A:T("cancel"), 200, function()
            if self.bindingConflict then self:StopCapture(); self:Sync(); return end
            if UI.sandboxGroup or InCombatLockdown() then return end
            local context = BindingContext()
            local key = GetBindingKey(bindingAction, nil, context)
            if key and SetBinding(key, nil, context) then
                if not A.Platform.Compat.SaveBindings() then
                    SetBinding(key, bindingAction, context)
                    UI:ShowNotice(A:T("bindingFailed"))
                end
            elseif key then UI:ShowNotice(A:T("bindingFailed")) end
            self:Sync()
        end, { surfaceColors = { "surfaceHigh", "surfaceHighest", "secondaryContainer" } })
        row.cancel:SetPoint("RIGHT", row.control, "LEFT", -8, 0)
        row.cancel:Hide()
    elseif kind == "aboutHeader" then
        self:BuildAboutHeader(row)
    elseif kind == "links" then
        self:BuildLinks(row, definition)
    else
        row.control = C.Text(row, "", "font14", "muted")
        row.control:SetJustifyH("RIGHT")
        row.control:SetWordWrap(true)
    end
    return row
end

function Page:SyncRow(row)
    local def, ctx = row.definition, self.ctx
    row:SetShown(not def.visible or def.visible())
    ctx:SetText(row.label, Resolve(def.label) or "")
    if def.help then ctx:SetText(row.help, Resolve(def.help) or "") end
    if def.kind == "toggle" then
        row.control:SetValue(RowValue(def))
    elseif def.kind == "choice" then
        local value = RowValue(def)
        row.control:SetValue(value, RowLabel(def, value))
    elseif def.kind == "slider" then
        if not row.control:IsDragging() then
            local value = RowValue(def)
            if row.control:GetValue() ~= value then row.control:SetValue(value) end
            ctx:SetText(row.value, string.format("%d%%", value))
        end
    elseif def.kind == "action" then
        ctx:SetText(row.control.label, Resolve(def.button) or Resolve(def.label))
    elseif def.kind == "binding" then
        self:SyncBinding(row)
    elseif def.kind == "aboutHeader" then
        local title = A:T("reminder")
        local version = C_AddOns.GetAddOnMetadata("LycheeGroupForever", "Version") or UI:T("metadataMissing")
        local author = C_AddOns.GetAddOnMetadata("LycheeGroupForever", "Author") or "FollenFang"
        ctx:SetText(row.label, title)
        ctx:SetText(row.meta, S("Version ", "版本 ") .. version .. " · " .. author)
    elseif def.kind == "links" then
        for index, link in ipairs(def.links) do
            local button = row.links[index]
            ctx:SetText(button.label, UI:T(link[1]))
            local iconWidth = link[3] and linkIconSize + linkIconGap or 0
            button:SetWidth(math.ceil(ctx.C.MeasureTextWidth(button.label)) + 2 * linkPadding + iconWidth)
        end
    else
        ctx:SetText(row.control, tostring(RowValue(def) or ""))
    end
end

function Page:BuildAboutHeader(row)
    local C = self.ctx.C
    local brand = CreateFrame("Button", nil, row)
    brand:SetSize(60, 60)
    brand:SetPoint("TOPLEFT", 16, -16)
    brand:RegisterForClicks("LeftButtonUp")
    local logo = C.Icon(brand, 56)
    logo:SetTexture(A.Media("brand-logo.tga"), nil, nil, "TRILINEAR")
    logo:SetPoint("CENTER")
    brand:SetScript("OnClick", function()
        self.aboutClicks = (self.aboutClicks or 0) + 1
        if self.aboutClicks == 10 then
            self.aboutClicks = 0
            UI:ShowNotice("谨献给挚爱：荔枝小月亮")
        end
    end)
    row.aboutHeader = true
    row.meta = C.Text(row, "", "font13", "muted")
    row.meta:SetWordWrap(true)
    C.SetFont(row.label, "font20")
    C.SetLineHeight(row.label, "line28", true)
end

function Page:BuildLinks(row, definition)
    local C = self.ctx.C
    local isPortrait = definition.portrait == true
    local iconSize = isPortrait and 64 or 48
    local icon = isPortrait and C.GameIcon(row, iconSize) or C.Icon(row, iconSize)
    icon:SetTexture(A.UIMedia(definition.icon))
    if isPortrait then
        local border = C.Icon(row, iconSize + 2)
        border:SetPoint("CENTER", icon, "CENTER")
        border:SetTexture(A.UIMedia("member-square-border.tga"))
        border:SetVertexColor(1, 1, 1, 0.36)
        icon:SetTexCoord(0, 1, 0, 1)
        self.ctx:RoundIcon(icon, self.ctx.Theme.media .. "icon-mask.tga")
    end
    icon:SetPoint("TOPLEFT", 16, -16)
    row.linkInset = isPortrait and 96 or 80
    row.minCardHeight = isPortrait and 96 or 84
    row.links = {}
    for index, link in ipairs(definition.links) do
        local function Open() self:OpenCopy(row, link) end
        local button = C.Button(row, "", 112, Open, { variant = "tonal", height = 36, radius = 18 })
        if link[3] then
            local glyph = C.Icon(button, linkIconSize)
            glyph:SetTexture(A.UIMedia(link[3]))
            glyph:SetPoint("LEFT", linkPadding, 0)
            button.label:ClearAllPoints()
            button.label:SetPoint("LEFT", glyph, "RIGHT", linkIconGap, 0)
            button:HookScript("OnEnter", function()
                UI:ShowHintTooltip(button, button.label:GetText(), UI:T("copyProfileLink"))
            end)
            button:HookScript("OnLeave", function() UI:HideTooltip(true) end)
        end
        row.links[index] = button
        if index > 1 then button:SetPoint("LEFT", row.links[index - 1], "RIGHT", 10, 0) end
    end
end

function Page:BuildCopy(row)
    local C = self.ctx.C
    local clip = CreateFrame("Frame", nil, row)
    clip:SetClipsChildren(true)
    local content = CreateFrame("Frame", nil, clip)
    content:SetPoint("TOPLEFT")
    local hint = C.Text(content, "", "font14", "muted")
    hint:SetPoint("TOPLEFT", 0, -5)
    local close = C.IconButton(content, "close", 24, function() self:SetCopy(nil) end)
    close:SetPoint("TOPRIGHT")
    local edit = C.Edit(content, 216, 40)
    edit:SetPoint("TOPLEFT", 0, -30)
    edit.box:HookScript("OnEscapePressed", function() self:SetCopy(nil) end)
    local copy = { clip = clip, content = content, hint = hint, edit = edit, progress = 0, target = 0 }
    edit.box:HookScript("OnTextChanged", function(box, user)
        if user then box:SetText(copy.value or ""); box:HighlightText() end
    end)
    row.copy = copy
    clip:Hide()
    return copy
end

function Page:OpenCopy(row, link)
    local copy = row.copy or self:BuildCopy(row)
    copy.value = link[2]
    self.ctx:SetText(copy.hint, UI:T(link[1]) .. S(" · Press Ctrl+C to copy", " · 按 Ctrl+C 复制"))
    copy.edit.box:SetText(copy.value)
    self:SetCopy(row)
end

function Page:SetCopy(row, immediate)
    local panel = self.panel
    if not panel then return end
    self.ctx.Motion:Stop(self.copyMotion)
    self.copyRow = row
    local moving = false
    for _, item in ipairs(panel.rows) do
        local copy = item.copy
        if copy then
            copy.from, copy.target = copy.progress, item == row and 1 or 0
            if copy.target == 0 then copy.edit.box:ClearFocus() end
            if copy.from ~= copy.target then moving = true end
        end
    end
    local function Finish()
        for _, item in ipairs(panel.rows) do
            local copy = item.copy
            if copy then
                copy.progress = copy.target
                if copy.target == 0 then
                    copy.value = nil
                    copy.edit.box:SetText("")
                end
            end
        end
        self:PlaceRows(panel)
        if row and self.active then
            local box = row.copy.edit.box
            box:SetFocus()
            box:SetCursorPosition(0)
            box:HighlightText()
        end
    end
    if immediate or not moving or self.ctx:IsReducedMotion() then Finish(); return end
    local elapsed = 0
    self.ctx.Motion:Start(self.copyMotion, function(dt)
        elapsed = math.min(.18, elapsed + dt)
        local p = elapsed / .18
        if p == 1 then Finish(); return true end
        for _, item in ipairs(panel.rows) do
            local copy = item.copy
            if copy then copy.progress = copy.from + (copy.target - copy.from) * p * (2 - p) end
        end
        self:PlaceRows(panel)
    end)
end

function Page:MeasureRows(panel, width)
    local actionWidth = math.min(216, math.floor(width * .38))
    local textWidth = width - actionWidth - 64
    for _, row in ipairs(panel.rows) do
        if row:IsShown() then
            row:SetWidth(width)
            local inset = row.aboutHeader and 94 or row.linkInset or 16
            local measureWidth = (row.links or row.aboutHeader) and width - inset - 16 or textWidth
            local controlWidth = actionWidth
            if row.cancel and row.cancel:IsShown() then
                controlWidth = math.max(104, math.ceil(self.ctx.C.MeasureTextWidth(row.control.label)) + 32)
                local cancelWidth = math.max(92, math.ceil(self.ctx.C.MeasureTextWidth(row.cancel.label)) + 28)
                row.cancel:SetSize(cancelWidth, row.control:GetHeight())
                measureWidth = math.max(1, width - controlWidth - 8 - cancelWidth - 64)
            end
            row.label:SetWidth(measureWidth)
            local hasHelp = row.help and (row.help:GetText() or "") ~= ""
            if row.help then
                row.help:SetShown(hasHelp)
                row.help:SetWidth(measureWidth)
                row.help:ClearAllPoints()
            end
            row.label:ClearAllPoints()
            if hasHelp or row.links or row.aboutHeader then
                row.label:SetPoint("TOPLEFT", inset, -14)
            else
                row.label:SetPoint("LEFT", inset, 0)
            end
            local labelHeight = math.ceil(row.label:GetStringHeight())
            local helpHeight = hasHelp and math.ceil(row.help:GetStringHeight()) or 0
            if row.aboutHeader then
                row.meta:SetWidth(measureWidth)
                row.meta:ClearAllPoints()
                row.meta:SetPoint("TOPLEFT", row.label, "BOTTOMLEFT", 0, -4)
                if hasHelp then row.help:SetPoint("TOPLEFT", row.meta, "BOTTOMLEFT", 0, -6) end
                local metaHeight = math.ceil(row.meta:GetStringHeight())
                row.baseHeight = math.max(92, labelHeight + metaHeight + helpHeight + 42)
            else
                if hasHelp then row.help:SetPoint("TOPLEFT", row.label, "BOTTOMLEFT", 0, -4) end
                row.baseHeight = math.max(row.minCardHeight or (hasHelp and 76 or 64), labelHeight + helpHeight + (hasHelp and 34 or 28))
                if row.links then
                    local y = 14 + labelHeight + (hasHelp and (4 + helpHeight + 12) or 10)
                    local button = row.links[1]
                    button:ClearAllPoints()
                    button:SetPoint("TOPLEFT", inset, -y)
                    row.baseHeight = math.max(row.baseHeight, y + button:GetHeight() + 16)
                else
                    local control = row.control
                    control:ClearAllPoints()
                    if row.value then
                        row.value:SetWidth(56)
                        control:SetPoint("RIGHT", row.value, "LEFT", -8, 0)
                        control:SetWidth(actionWidth - 64)
                    else
                        control:SetPoint("RIGHT", -16, 0)
                        if row.definition.kind ~= "toggle" then control:SetWidth(controlWidth) end
                    end
                end
            end
        end
    end
    panel.width = width
end

function Page:PlaceRows(panel)
    if not panel.width then return end
    local y = 0
    for _, row in ipairs(panel.rows) do
        if row:IsShown() then
            if row.section then y = y + 34 end
            if row.y ~= y then
                row:SetPoint("TOPLEFT", 0, -y)
                row.y = y
            end
            local copy, extra = row.copy, 0
            if copy then
                local inset = row.linkInset or 80
                local width = panel.width - inset - 16
                if copy.width ~= width then
                    copy.clip:SetWidth(width)
                    copy.content:SetSize(width, 82)
                    copy.hint:SetWidth(width - 30)
                    copy.edit:SetWidth(width)
                    copy.width = width
                end
                if copy.top ~= row.baseHeight or copy.inset ~= inset then
                    copy.clip:ClearAllPoints()
                    copy.clip:SetPoint("TOPLEFT", inset, -row.baseHeight)
                    copy.top, copy.inset = row.baseHeight, inset
                end
                extra = math.floor(copy.progress * 82 + .5)
                copy.clip:SetHeight(math.max(1, extra))
                copy.clip:SetAlpha(copy.progress)
                copy.clip:SetShown(extra > 0)
            end
            local height = row.baseHeight + extra
            if row:GetHeight() ~= height then row:SetHeight(height) end
            y = y + height + 8
        end
    end
    if panel.canvas:GetHeight() ~= y then panel.canvas:SetHeight(math.max(1, y)) end
end

function Page:BuildBlockedLeadersPanel(section)
    local ctx = self.ctx
    local C, T = ctx.C, ctx.Theme
    local frame = CreateFrame("Frame", nil, self.viewport)
    frame:SetPoint("TOPLEFT", 20, -20)
    frame:SetPoint("BOTTOMRIGHT", -20, 20)

    local panel = { frame = frame, isCustom = true, rows = {}, entries = {}, clearPending = false }
    local title = C.Text(frame, UI:T("blockedLeaders"), "font20", "text")
    title:SetPoint("LEFT", frame, "TOPLEFT", 0, -19)

    local countPill = CreateFrame("Frame", nil, frame)
    countPill:SetHeight(26)
    countPill:SetPoint("LEFT", title, "RIGHT", 10, 0)
    C.Panel(countPill, "secondaryContainer", 13)
    local countLabel = C.Text(countPill, "", "font13", "text")
    countLabel:SetPoint("CENTER")

    function panel:Rules()
        local leaders = A.BlockedLeaders
        if self.keyword then return leaders and leaders.Keywords end
        return leaders
    end

    local modes = C.Segmented(frame, S(312, 240), {
        { "leader", S("Leader name", "队长全名") },
        { "keyword", S("Member keyword", "成员关键词") },
    }, function(mode)
        if panel.mode == mode then return end
        panel:ResetTransient()
        panel.mode, panel.keyword = mode, mode == "keyword"
        panel.addInput.box:SetText("")
        panel.search.box:SetText("")
        panel:Sync()
    end, { height = 40, radius = 20, padding = 4, gap = 2, textInset = 4, wordWrap = false })
    if modes.fill then modes.fill:SetColor(T.surface) end
    for _, button in ipairs(modes.buttons) do
        button.label:ClearAllPoints()
        button.label:SetPoint("CENTER")
        button.label:SetJustifyH("CENTER")
    end
    modes:SetPoint("TOPLEFT", 0, -46)
    panel.modes, panel.mode = modes, "leader"

    local clearBtn = C.Button(frame, S("Clear list", "清空本页"), 96, function()
        if UI.sandboxGroup or not panel:Rules() or panel:Rules():Count() == 0 then return end
        if not panel.clearPending then
            panel.clearPending = true
            panel.cancelClear:Show()
            ctx:SetText(panel.clearBtn.label, S("Confirm clear", "确认清空"))
            return
        end
        panel.clearPending = false
        panel:Rules():Clear()
        panel:Sync()
    end, { variant = "tonal", height = 34, radius = 10 })
    clearBtn:SetPoint("TOPRIGHT", 0, -2)
    panel.clearBtn = clearBtn
    clearBtn:SetTextColors("brand", "accent", "accent")
    panel.cancelClear = C.Button(frame, A:T("cancel"), 72, function() panel:ResetTransient() end, { variant = "tonal", height = 34 })
    panel.cancelClear:SetPoint("RIGHT", clearBtn, "LEFT", -8, 0)
    panel.cancelClear:Hide()

    local inputTop, cardTop = 98, 148
    local addBtn = C.Button(frame, S("Block", "添加屏蔽"), 96, function()
        panel:AddFromInput()
    end, { variant = "primary", height = 38, radius = 10 })
    addBtn:SetPoint("TOPRIGHT", 0, -inputTop)
    panel.addBtn = addBtn

    local addInput = C.Edit(frame, 260, 38)
    addInput:SetPoint("TOPLEFT", 0, -inputTop)
    addInput.box:SetScript("OnEnterPressed", function() panel:AddFromInput() end)
    panel.addInput = addInput

    local card = CreateFrame("Frame", nil, frame)
    card:SetPoint("TOPLEFT", 0, -cardTop)
    card:SetPoint("BOTTOMRIGHT", 0, 0)
    C.Panel(card, "surfaceContainer", 16)
    panel.card = card

    local search = C.Edit(card, 260, 34, false, true)
    search:SetPoint("TOPLEFT", 12, -12)
    search:SetPoint("TOPRIGHT", -12, -12)
    local searchGlyph = C.Glyph(search, "search", 15)
    searchGlyph:SetPoint("LEFT", search, "LEFT", 12, 0)
    search.box:ClearAllPoints()
    search.box:SetPoint("TOPLEFT", search, "TOPLEFT", 34, -3)
    search.box:SetPoint("BOTTOMLEFT", search, "BOTTOMLEFT", 34, 3)
    search.box:SetPoint("RIGHT", search, "RIGHT", -10, 0)
    search.box:HookScript("OnTextChanged", function(_, user)
        if user then panel:Sync() end
    end)
    panel.search = search

    local function FormatDate(ts)
        if type(ts) ~= "number" or ts <= 0 then return nil end
        return date("%Y-%m-%d", ts)
    end

    local list = C.List(card, 400, 200, 56, function() end, nil, {
        initializeRow = function(row)
            row.title:Hide()
            row.meta:Hide()
            row.avatar = C.GameIcon(row, 30)
            row.avatar:SetPoint("LEFT", 12, 0)
            row.unblockBtn = C.Button(row, UI:T("unblock"), 88, function()
                if UI.sandboxGroup or not row.key or not A.BlockedLeaders then return end
                panel:Rules():Remove(row.key)
            end, { variant = "tonal", height = 30, radius = 8 })
            row.unblockBtn:SetPoint("RIGHT", -10, 0)
            row.nameText = C.Text(row, "", "font15", "text")
            row.nameText:SetWordWrap(false)
            row.nameText:SetPoint("TOPLEFT", 52, -10)
            row.nameText:SetPoint("TOPRIGHT", row.unblockBtn, "LEFT", -12, -10)
            row.metaText = C.Text(row, "", "font12", "dim")
            row.metaText:SetWordWrap(false)
            row.metaText:SetPoint("BOTTOMLEFT", 52, 10)
            row.metaText:SetPoint("BOTTOMRIGHT", row.unblockBtn, "LEFT", -12, 10)
        end,
    })
    list:SetPoint("TOPLEFT", 12, -54)
    list:SetGutter(12)
    list:SetStyle({ radius = 10, selectionFill = false, selectionMark = false, alternateRows = true })
    panel.list = list

    local emptyWrap = CreateFrame("Frame", nil, card)
    emptyWrap:SetPoint("CENTER", list, "CENTER")
    emptyWrap:SetSize(320, 60)
    local emptyIcon = C.Icon(emptyWrap, 28)
    emptyIcon:SetTexture(A.Media("friend.tga"))
    emptyIcon:SetVertexColor(unpack(T.dim))
    emptyIcon:SetAlpha(0.55)
    emptyIcon:SetPoint("TOP", 0, 0)
    local emptyTitle = C.Text(emptyWrap, "", "font16", "muted")
    emptyTitle:SetPoint("TOP", emptyIcon, "BOTTOM", 0, -10)
    panel.emptyWrap = emptyWrap

    local function RenderBlockedRow(row, key)
        local entry = panel.entries[key]
        if not entry then return end
        local classFile = entry.classFile
        local validClass = classFile and A.Platform.WorldData.ClassIDs[classFile] ~= nil
        if validClass then
            UI:SetMemberIcon(row.avatar, { classFile = classFile })
            row.avatar:SetVertexColor(1, 1, 1, 1)
            local r, g, b = UI:ClassColor(classFile)
            row.nameText:SetTextColor(r, g, b, 1)
        else
            row.avatar:SetTexture(A.Media("friend.tga"))
            row.avatar:SetTexCoord(0, 1, 0, 1)
            row.avatar:SetVertexColor(unpack(T.dim))
            ctx:Color(row.nameText, T.text)
        end
        ctx:SetText(row.nameText, entry.name or key)
        local parts = {}
        if panel.keyword then parts[1] = S("Any member", "匹配队长和队员") end
        if validClass then
            local names = _G.LOCALIZED_CLASS_NAMES_MALE or {}
            parts[#parts + 1] = names[classFile] or classFile
        end
        local dt = FormatDate(entry.blockedAt)
        if dt then parts[#parts + 1] = S("Blocked ", "屏蔽于 ") .. dt end
        ctx:SetText(row.metaText, #parts > 0 and table.concat(parts, " · ") or S("Blocked leader", "已屏蔽队长"))
        ctx:SetText(row.unblockBtn.label, UI:T("unblock"))
        local btnW = math.max(76, math.ceil(C.MeasureTextWidth(row.unblockBtn.label)) + 24)
        row.unblockBtn:SetWidth(btnW)
    end

    function panel:AddFromInput()
        if UI.sandboxGroup or not A.BlockedLeaders then return end
        local raw = addInput.box:GetText() or ""
        local entry, result = self:Rules():Add(raw)
        if self.keyword and not entry then
            UI:ShowNotice(S("Enter a name fragment.", "请输入名字中的关键词，不含竖线或换行。"))
            addInput.box:SetFocus()
            return
        end
        if entry and result == false then
            UI:ShowNotice(S("Already on this list.", "这条规则已在列表中。"))
            return
        end
        if not entry then
            UI:ShowNotice(result or S("Enter the player's first name and surname.", "请输入玩家的名字和姓氏。"))
            addInput.box:SetFocus()
            return
        end
        addInput.box:SetText("")
        addInput.box:ClearFocus()
        search.box:SetText("")
        self:Sync()
    end

    local settingsPage = self
    function panel:Layout()
        local rawW, rawH = frame:GetWidth() or 0, frame:GetHeight() or 0
        local railW = settingsPage.rail and settingsPage.rail:GetWidth() or 190
        local cardW = rawW > 10 and rawW or math.max(200, (settingsPage.width or 820) - railW - 80)
        local fullH = rawH > 10 and rawH or math.max(240, (settingsPage.height or 500) - 64)
        local cardH = math.max(120, fullH - cardTop)
        local inputWidth = math.max(160, cardW - addBtn:GetWidth() - 10)
        addInput:SetWidth(inputWidth)
        if addInput.placeholder then addInput.placeholder:SetWidth(inputWidth - 24) end
        if search.placeholder then search.placeholder:SetWidth(math.max(1, cardW - 68)) end
        local listTop = search:IsShown() and 54 or 12
        list:ClearAllPoints()
        list:SetPoint("TOPLEFT", 12, -listTop)
        list:SetWidth(math.max(160, cardW - 24))
        list:SetViewport(math.max(56, cardH - listTop - 12))
    end

    function panel:ResetTransient()
        self.clearPending = false
        self.cancelClear:Hide()
        ctx:SetText(clearBtn.label, S("Clear list", "清空本页"))
        addInput.box:ClearFocus()
        search.box:ClearFocus()
    end

    function panel:Sync()
        local rules = self:Rules()
        local total = rules and rules:Count() or 0
        modes:SetValue(self.mode)
        ctx:SetText(title, UI:T("blockedLeaders"))
        ctx:SetText(addBtn.label, self.keyword and S("Add keyword", "添加关键词") or S("Block", "添加屏蔽"))
        addInput:SetPlaceholder(self.keyword and S("One keyword, e.g. Boost", "输入一个关键词，例如：超级效率") or S("First name Surname", "名字 姓氏（空格分隔）"))
        search:SetPlaceholder(self.keyword and S("Search keywords", "搜索关键词") or UI:T("blockedSearch"))
        local countText = (self.keyword and S("%d keywords", "%d 条关键词") or S("%d blocked", "%d 位队长")):format(total)
        ctx:SetText(countLabel, countText)
        local pillW = math.max(54, math.ceil(C.MeasureTextWidth(countLabel)) + 20)
        countPill:SetWidth(pillW)
        if total == 0 then self.clearPending = false end
        local clearText, confirmText = S("Clear list", "清空本页"), S("Confirm clear", "确认清空")
        ctx:SetText(clearBtn.label, self.clearPending and confirmText or clearText)
        local actionWidth = math.max(96, math.ceil(math.max(C.MeasureTextWidth(addBtn.label),
            C.MeasureTextWidth(clearBtn.label, clearText), C.MeasureTextWidth(clearBtn.label, confirmText))) + 28)
        clearBtn:SetWidth(actionWidth)
        addBtn:SetWidth(actionWidth)
        clearBtn:SetAvailable(total > 0)
        self.cancelClear:SetShown(self.clearPending)
        search:SetShown(total > 0)
        if total == 0 and search.box:GetText() ~= "" then search.box:SetText("") end
        local query = total > 0 and search.box:GetText() or ""
        local items = rules and rules:List(query) or {}
        local keys, byKey = {}, {}
        for index, entry in ipairs(items) do
            keys[index], byKey[entry.key] = entry.key, entry
        end
        self.entries = byKey
        self:Layout()
        list:SetItems(keys, RenderBlockedRow)
        local isEmpty = #keys == 0
        emptyWrap:SetShown(isEmpty)
        if isEmpty then
            ctx:SetText(emptyTitle, self.keyword
                and (total == 0 and S("No keywords yet", "还没有屏蔽关键词") or S("No matching keywords", "没有匹配的关键词"))
                or (total == 0 and S("No blocked leaders", "暂无屏蔽记录") or S("No matching leaders", "没有匹配的队长")))
        end
    end

    self.panels[section.id] = panel
    return panel
end

function Page:BuildPanel(section)
    if section.kind == "blockedLeaders" then
        return self:BuildBlockedLeadersPanel(section)
    end
    local frame = CreateFrame("Frame", nil, self.viewport)
    frame:SetPoint("TOPLEFT", 16, -16)
    frame:SetPoint("BOTTOMRIGHT", -16, 16)
    local scroll = CreateFrame("ScrollFrame", nil, frame)
    scroll:SetPoint("TOPLEFT")
    scroll:SetPoint("BOTTOMRIGHT", -14, 0)
    local canvas = CreateFrame("Frame", nil, scroll)
    canvas:SetSize(1, 1)
    scroll:SetScrollChild(canvas)
    local slider = self.ctx.C.ScrollBar(frame)
    slider:SetPoint("TOPRIGHT", 0, -2)
    slider:SetPoint("BOTTOMRIGHT", 0, 2)
    slider:SetScript("OnValueChanged", function(_, value)
        if scroll:GetVerticalScroll() ~= value then scroll:SetVerticalScroll(value) end
    end)
    scroll:SetScript("OnScrollRangeChanged", function(_, _, height)
        slider:SetMinMaxValues(0, math.max(0, height))
        slider:SetShown(height > 0)
    end)
    scroll:SetScript("OnVerticalScroll", function(_, offset)
        if slider:GetValue() ~= offset then slider:SetValue(offset) end
    end)
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(_, delta)
        scroll:SetVerticalScroll(math.max(0, math.min(scroll:GetVerticalScrollRange(), scroll:GetVerticalScroll() - delta * 42)))
    end)
    local panel = { frame = frame, canvas = canvas, rows = {} }
    for i, definition in ipairs(Resolve(section.rows) or {}) do
        panel.rows[i] = self:BuildRow(panel, definition)
    end
    self.panels[section.id] = panel
    return panel
end

function Page:Select(id)
    local section = self.sections[id]
    if not section then return end
    if self.selected ~= id then
        self.ctx:CloseMenu()
        self:SetCopy(nil, true)
        self:StopCapture()
        self.deferred = nil
        if self.panel then
            self.ctx.Motion:Stop(self.panel.frame)
            self.panel.frame:SetAlpha(1)
            if self.panel.ResetTransient then self.panel:ResetTransient() end
            self.panel.frame:Hide()
        end
        self.selected = id
        self.panel = self.panels[id] or self:BuildPanel(section)
        self.panel.frame:Show()
        self.ctx.Motion:Alpha(self.panel.frame, 1, 0.14, 0)
    end
    local target
    for item, button in pairs(self.buttons) do
        local active = item == id
        button:SetActive(active)
        if active then target = button end
    end
    if target and self.railSelection then
        self.railSelection:Select(0, target.tabY, self.rail:GetWidth(), 38, self.rail:IsVisible())
    end
    self:Sync()
end

function Page:RefreshSections()
    local C, ctx = self.ctx.C, self.ctx
    local sections = Registry:GetSettingsSections()
    for index, section in ipairs(sections) do
        local id = section.id
        self.sections[id] = section
        local title = Resolve(section.title or section.label) or (section.labelKey and UI:T(section.labelKey)) or id
        local button = self.buttons[id]
        if not button then
            local width = self.rail:GetWidth()
            button = C.Button(self.rail, title, width, function() self:Select(id) end,
                { height = 38, radius = 8, fontSize = "font14", lineHeight = "line20", selectionFill = false })
            button:SetTextColors("muted", "text", "onSecondaryContainer")
            if self.railSelection then button:SetFrameLevel(self.railSelection:GetFrameLevel() + 1) end
            button.label:ClearAllPoints()
            button.label:SetPoint("LEFT", 16, 0)
            button.label:SetJustifyH("LEFT")
            button.label:SetWidth(width - 28)
            self.buttons[id] = button
        end
        ctx:SetText(button.label, title)
        button.tabY = -(index - 1) * 42
        button:SetPoint("TOPLEFT", 0, button.tabY)
        button:SetHeight(38)
    end
    self.rail:SetHeight(math.max(1, #sections * 42))
    return sections[1] and sections[1].id
end

function Page:Sync()
    local panel = self.panel
    if not panel then return end
    if panel.isCustom then
        panel:Sync()
        return
    end
    for _, row in ipairs(panel.rows) do self:SyncRow(row) end
    if self.contentWidth then
        if panel.canvas:GetWidth() ~= self.contentWidth then panel.canvas:SetWidth(self.contentWidth) end
        self:MeasureRows(panel, self.contentWidth)
        self:PlaceRows(panel)
    end
end

function Page:Enter(params)
    if not self.active then
        self.active = true
        self.events:RegisterEvent("UPDATE_BINDINGS")
        self.events:RegisterEvent("PLAYER_REGEN_DISABLED")
        self.events:RegisterEvent("PLAYER_REGEN_ENABLED")
        self.events:RegisterEvent("ADDON_LOADED")
        Events:On("theme.changed", function() self:Sync() end, self)
        Events:On(Events.BLOCKED_LEADERS_CHANGED, function()
            if self.selected == "blockedLeaders" then self:Sync() end
        end, self)
        Events:On(Events.CONTRIBUTION_REGISTERED, function(kind)
            if kind == "settingsSection" then self:RefreshSections() end
        end, self)
        self.unsubscribe = A.API.Floating:Subscribe(function() if self.selected == "floating" then self:Sync() end end)
    end
    local first = self:RefreshSections()
    local preferred = params and (params.section or params.sectionID) or self.selected
    self:Select(preferred and self.sections[preferred] and preferred or first)
end

function Page:Leave()
    self.active, self.deferred = nil, nil
    self.events:UnregisterAllEvents()
    Events:OffOwner(self)
    if self.unsubscribe then self.unsubscribe(); self.unsubscribe = nil end
    self:StopCapture()
    self:SetCopy(nil, true)
    if self.panel then
        self.ctx.Motion:Stop(self.panel.frame)
        self.panel.frame:SetAlpha(1)
        if self.panel.ResetTransient then self.panel:ResetTransient() end
    end
    self.ctx:CloseMenu()
    UI:HideTooltip()
end

function Page:GetMinSize()
    return 680, 360
end

function Page:Reflow(width, height)
    local scale = A.Fonts:GetScale()
    local font = self.ctx.fontPath
    if self.width == width and self.scale == scale and self.font == font then
        if self.height ~= height then
            self.height = height
            if self.panel and self.panel.isCustom then self.panel:Layout() end
        end
        return
    end
    self.width, self.height, self.scale, self.font = width, height, scale, font
    local railWidth = width < 800 and 168 or 190
    self.railScroll:SetWidth(railWidth)
    self.rail:SetWidth(railWidth)
    for _, button in pairs(self.buttons) do
        button:SetWidth(railWidth)
        button.label:SetWidth(railWidth - 28)
        if button.active and self.railSelection and button.tabY then
            self.railSelection:Select(0, button.tabY, railWidth, 38, false)
        end
    end
    self.contentWidth = math.max(1, width - railWidth - 86)
    for _, panel in pairs(self.panels) do
        if panel.canvas and panel.canvas:GetWidth() ~= self.contentWidth then panel.canvas:SetWidth(self.contentWidth) end
    end
    self:Sync()
end

function Page:OnPreferencesChanged(changes)
    if changes and changes["settings.language"] then self:RefreshSections() end
    if changes and changes["settings.uiScale"] then
        local frame, scale = self.host.frame, A.Appearance:GetUIScale()
        if frame and frame:GetScale() ~= scale then
            frame:SetScale(scale)
            self.host:RefreshWindowSize()
            self.host:LayoutPage()
        end
    end
    if changes and changes["settings.reduceMotion"] and self.ctx:IsReducedMotion() and self.copyRow then
        self:SetCopy(self.copyRow, true)
    end
    if self.width and (not changes or changes["settings.font"] or changes["settings.fontScale"]) then
        self:Reflow(self.width, self.height)
    else self:Sync() end
end

UI.Pages.settings = function(host, container, ctx)
    EnsureBuiltInSections()
    ctx = ctx or UI:GetContext()
    local self = setmetatable({ host = host, ctx = ctx, panels = {}, buttons = {}, sections = {}, copyMotion = {} }, Page)
    local railScroll = CreateFrame("ScrollFrame", nil, container)
    railScroll:SetPoint("TOPLEFT", 12, -12)
    railScroll:SetPoint("BOTTOMLEFT", 12, 12)
    railScroll:SetWidth(190)
    self.rail = CreateFrame("Frame", nil, railScroll)
    self.rail:SetSize(190, 1)
    self.railSelection = ctx.C.Selection(self.rail, { radius = 8, mark = true })
    railScroll:SetScrollChild(self.rail)
    railScroll:EnableMouseWheel(true)
    railScroll:SetScript("OnMouseWheel", function(scroll, delta)
        scroll:SetVerticalScroll(math.max(0, math.min(scroll:GetVerticalScrollRange(), scroll:GetVerticalScroll() - delta * 42)))
    end)
    self.railScroll = railScroll
    self.viewport = CreateFrame("Frame", nil, container)
    self.viewport:SetPoint("TOPLEFT", railScroll, "TOPRIGHT", 16, 0)
    self.viewport:SetPoint("BOTTOMRIGHT", -12, 12)
    ctx.C.Panel(self.viewport, "surfaceLow", 24)
    local events = CreateFrame("Frame", nil, container)
    events:SetAllPoints()
    events:SetScript("OnKeyDown", function(_, key) self:OnKeyDown(key) end)
    events:EnableKeyboard(false)
    events:SetScript("OnEvent", function(_, event)
        if event == "PLAYER_REGEN_DISABLED" and self.capturing then
            self.deferred = {}
            self:StopCapture()
        elseif event == "PLAYER_REGEN_ENABLED" and self.deferred then
            local pending = self.deferred
            self.deferred = nil
            if pending.key then self:ApplyBinding(pending.key, pending.confirmed) else self:CaptureBinding() end
        end
        if event ~= "ADDON_LOADED" or self.selected == "floating" then self:Sync() end
    end)
    self.events = events
    return self
end
