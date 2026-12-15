local addonName, private = ...
local A = _G.LycheeGroupForever
local UI = A.UI or {}
A.UI = UI
UI.Pages = UI.Pages or {}

local Identity, Clean = A.Platform.Identity, A.Platform.Compat.CleanValue
local World = A.Platform.WorldData
local Page = {}
Page.__index = Page
local classColors = {}

local function S(en, zh)
    return A:GetLocale() == "enUS" and en or zh
end

local function DateText(ts)
    if type(ts) ~= "number" or ts <= 0 then return "" end
    return date("%y/%m/%d", ts)
end

local function ClassColor(classFile, fallback)
    if not classFile or not World.ClassIDs[classFile] then return fallback end
    local cached = classColors[classFile]
    if cached then return cached end
    local colors = _G.CUSTOM_CLASS_COLORS or RAID_CLASS_COLORS
    local c = colors and colors[classFile]
    if not c then return fallback end
    cached = { c.r, c.g, c.b, 1 }
    classColors[classFile] = cached
    return cached
end

local function ClassChoices()
    local items = { { value = false, label = UI:T("unknown") } }
    local order = { "WARRIOR", "PALADIN", "HUNTER", "ROGUE", "PRIEST", "SHAMAN", "MAGE", "WARLOCK", "DRUID" }
    local names = _G.LOCALIZED_CLASS_NAMES_MALE or {}
    for _, token in ipairs(order) do
        items[#items + 1] = { value = token, label = names[token] or token }
    end
    return items
end

local function ClassLabel(token)
    if not token or not World.ClassIDs[token] then return UI:T("unknown") end
    local names = _G.LOCALIZED_CLASS_NAMES_MALE or {}
    return names[token] or token
end

function Page:RefreshList()
    local all = self.notes:List({ sort = "name" })
    local total = #all
    local countText = total > 0 and (S("%d notes", "共 %d 条"):format(total)) or ""
    self.ctx:SetText(self.pageCount, countText)
    local query = self.search.box:GetText()
    local records = query ~= "" and self.notes:List({ query = query, sort = "name" }) or all
    local keys, byKey = {}, {}
    for index, record in ipairs(records) do
        keys[index], byKey[record.key] = record.key, record
    end
    self.records = byKey
    self.list:SetItems(keys, self.renderRow)
    self.list:Select(self.key)
    self.empty:SetShown(#keys == 0)
end

function Page:SetStatus(message, kind)
    self.ctx:SetText(self.status, message or "")
    local T = self.ctx.Theme
    self.ctx:Color(self.status, kind == "good" and T.good or kind == "warning" and T.warning or T.muted)
end

function Page:LayoutEditorFields()
    local isNew = self.key == nil
    self.avatar:SetShown(not isNew)
    self.heading:SetShown(not isNew)
    self.details:SetShown(not isNew)
    self.nameLabel:SetShown(isNew)
    self.name:SetShown(isNew)
    local top = isNew and 120 or 104
    self.classLabel:ClearAllPoints()
    self.classLabel:SetPoint("TOPLEFT", 24, -top)
    self.classChoice:ClearAllPoints()
    self.classChoice:SetPoint("TOPLEFT", 24, -(top + 24))
    self.noteLabel:ClearAllPoints()
    self.noteLabel:SetPoint("TOPLEFT", 24, -(top + 78))
    self.note:ClearAllPoints()
    self.note:SetPoint("TOPLEFT", 24, -(top + 102))
    local editorHeight = self.editor:GetHeight()
    local avail = math.max(120, math.min(280, editorHeight - (top + 102) - 96))
    self.note:SetHeight(avail)
end

function Page:Edit(player, clearStatus)
    local record, key = self.notes:Find(player)
    local data = type(player) == "table" and player or nil
    local identity = data and (Clean(data.identity) or (Clean(data.firstName) and data)
        or Clean(data.nameKey) or Clean(data.key) or Clean(data.displayName) or Clean(data.name)) or player
    local name = key or Identity.FormatDisplay(identity) or ""
    self.key, self.player = key, data
    local profileKey = data and Identity.CanonicalKey(identity)
    self.profileKey, self.classPicked = profileKey and profileKey:lower(), nil
    self.guid = record and record.guid or data and Clean(data.guid)
    self.selectedClass = (record and record.classFile) or (data and Clean(data.classFile)) or false
    self.name.box:SetText(name)
    self.name.box:SetCursorPosition(0)
    self.name.box:SetEnabled(key == nil)
    self.ctx:SetText(self.heading, name ~= "" and name or S("New note", "添加笔记"))
    local color = ClassColor(self.selectedClass, self.ctx.Theme.text)
    self.ctx:Color(self.heading, color)
    local validClass = self.selectedClass and World.ClassIDs[self.selectedClass] ~= nil
    if validClass then
        UI:SetMemberIcon(self.avatar, { classFile = self.selectedClass })
        self.avatar:SetVertexColor(1, 1, 1, 1)
    else
        self.avatar:SetTexture(A.Media("friend.tga"))
        self.avatar:SetTexCoord(0, 1, 0, 1)
        self.avatar:SetVertexColor(unpack(self.ctx.Theme.dim))
    end
    local updated = record and DateText(record.updatedAt or record.createdAt)
    local sub = updated and updated ~= "" and (S("Updated ", "更新于 ") .. updated) or (type(self.guid) == "string" and self.guid or "")
    self.ctx:SetText(self.details, sub)
    self.classChoice:SetValue(self.selectedClass or false, ClassLabel(self.selectedClass))
    self.note.box:SetText(record and record.note or "")
    self.note.box:SetCursorPosition(0)
    self.delete:SetAvailable(key ~= nil)
    self.ctx:SetText(self.delete.label, S("Delete note", "删除笔记"))
    self.deletePending = nil
    self:LayoutEditorFields()
    self.list:Select(key, true)
    if self.active and self.ctx and self.ctx.Motion then
        self.ctx.Motion:Alpha(self.editor, 1, 0.14, 0.25)
    end
    if clearStatus then self:SetStatus() end
end

function Page:Save()
    local name = self.key or Identity.CanonicalKey(self.name.box:GetText())
    if not name then
        self:SetStatus(S("Enter the player's first name and surname.", "请输入玩家的名字和姓氏。"), "warning")
        self.name.box:SetFocus()
        return
    end
    local player = self.player or {}
    local samePlayer = self.key ~= nil or name:lower() == self.profileKey
    local source = { nameKey = name }
    local changes = { note = self.note.box:GetText() }
    if self.classPicked or samePlayer and self.selectedClass then
        changes.classFile = World.ClassIDs[self.selectedClass] and self.selectedClass or false
    end
    if samePlayer then
        source.guid = Clean(self.guid)
        source.unit = Clean(player.unit)
        changes.specID = Clean(player.specID)
    end
    local record, err = self.notes:Save(source, changes)
    if not record then self:SetStatus(err, "warning"); return end
    self.name.box:ClearFocus()
    self.note.box:ClearFocus()
    self:Edit(record.key)
    self:SetStatus(S("Note saved.", "笔记已保存。"), "good")
end

function Page:Delete()
    if not self.key then return end
    if not self.deletePending then
        self.deletePending = true
        self.ctx:SetText(self.delete.label, S("Confirm delete", "确认删除"))
        return
    end
    if self.notes:Remove(self.key) then
        self:Edit(nil)
        self:SetStatus(S("Note deleted.", "笔记已删除。"), "muted")
    end
end

function Page:Enter(params)
    local nextNotes = assert(UI:GetNotes())
    if self.notes ~= nextNotes then
        self.notes = nextNotes
        self.key = nil
    end
    if not self.active then
        self.active = true
        A.Events:On("notes:changed", function(keys)
            self:RefreshList()
            if self.key and keys[self.key] and not self.notes:Find(self.key) then self:Edit(nil, true) end
        end, self)
    end
    self.ctx:SetText(self.pageTitle, UI:T("notes"))
    self.search:SetPlaceholder(S("Search Lychee notes", "搜索荔枝笔记"))
    self.name:SetPlaceholder(S("First name and surname", "名字 姓氏"))
    self.note:SetPlaceholder(S("Write a note about this player…", "写下关于这位玩家的备注…"))
    self.ctx:SetText(self.empty, self.notes:T("empty"))
    self.ctx:SetText(self.actions[1].label, A:T("save"))
    self.ctx:SetText(self.actions[3].label, S("New note", "添加笔记"))
    local player = params and (params.identity or params.playerKey or params.player)
    if player and (params.guid or params.classFile or params.specID or params.unit) then
        player = { identity = player, guid = params.guid, classFile = params.classFile, specID = params.specID, unit = params.unit }
    end
    if player then self.search.box:SetText("") end
    self:RefreshList()
    self:Edit(player or self.key or self.list.ids[1], true)
end

function Page:Leave()
    self.active = nil
    A.Events:OffOwner(self)
    self.search.box:ClearFocus()
    self.name.box:ClearFocus()
    self.note.box:ClearFocus()
    self.list:Clear()
    if self.ctx and self.ctx.Motion then
        self.ctx.Motion:Stop(self.editor)
        self.editor:SetAlpha(1)
    end
    self.records, self.player, self.guid, self.deletePending = nil, nil, nil, nil
    self.profileKey, self.classPicked = nil, nil
    UI:HideTooltip()
end

function Page:GetMinSize()
    return 760, 500
end

function Page:Reflow(width, height)
    local scale = A.Fonts:GetScale()
    if self.width == width and self.height == height and self.scale == scale then return end
    self.width, self.height, self.scale = width, height, scale
    local innerWidth = math.max(400, width - 48)
    local listWidth = math.max(260, math.min(400, math.floor(innerWidth * 0.42)))
    local editorWidth = math.max(280, innerWidth - listWidth - 20)
    local bodyHeight = math.max(200, height - 96)
    self.listCol:SetSize(listWidth, bodyHeight)
    self.search:SetSize(listWidth - 14, 40)
    local rowHeight = math.max(70, math.ceil(66 * scale))
    local listViewport = math.max(76, bodyHeight - 52)
    self.list:SetWidth(listWidth)
    if rowHeight ~= self.list.rowHeight then
        self.list:SetRowHeight(rowHeight, rowHeight, listViewport)
    else
        self.list:SetViewport(listViewport)
    end
    self.editor:ClearAllPoints()
    self.editor:SetPoint("TOPLEFT", self.listCol, "TOPRIGHT", 20, 0)
    self.editor:SetSize(editorWidth, bodyHeight)
    local fieldWidth = math.max(180, editorWidth - 48)
    self.heading:SetWidth(math.max(80, fieldWidth - 52))
    self.details:SetWidth(math.max(80, fieldWidth - 52))
    self.name:SetWidth(fieldWidth)
    self.classChoice:SetWidth(fieldWidth)
    self.note:SetWidth(fieldWidth)
    self.status:SetWidth(fieldWidth)
    self:LayoutEditorFields()
end

function Page:OnPreferencesChanged(changes)
    if self.width and (not changes or changes["settings.font"] or changes["settings.fontScale"]) then
        self.scale = nil
        self:Reflow(self.width, self.height)
    end
end

UI.Pages.notes = function(host, container, ctx)
    ctx = ctx or UI:GetContext()
    local notes = assert(UI:GetNotes())
    local C, T = ctx.C, ctx.Theme
    local self = setmetatable({ ctx = ctx, notes = notes }, Page)

    local main = CreateFrame("Frame", nil, container)
    main:SetAllPoints()
    C.Panel(main, "surfaceLow", 24)
    self.main = main

    self.pageTitle = C.Text(main, UI:T("notes"), "font24", "text")
    self.pageTitle:SetPoint("TOPLEFT", 24, -20)
    self.pageCount = C.Text(main, "", "font14", "muted")
    self.pageCount:SetPoint("LEFT", self.pageTitle, "RIGHT", 12, -2)

    local addButton = C.Button(main, S("New note", "添加笔记"), 116, function()
        self:Edit(nil, true)
        self.name.box:SetFocus()
    end, { variant = "primary", height = 36, radius = 18 })
    addButton:SetPoint("TOPRIGHT", -24, -20)
    addButton.icon = C.Glyph(addButton, "plus", 14)
    addButton.icon:SetPoint("LEFT", 14, 0)
    addButton.label:ClearAllPoints()
    addButton.label:SetPoint("LEFT", addButton.icon, "RIGHT", 6, 0)
    addButton:SetWidth(math.max(108, math.ceil(C.MeasureTextWidth(addButton.label)) + 44))
    self.addButton = addButton

    local listCol = CreateFrame("Frame", nil, main)
    listCol:SetPoint("TOPLEFT", 24, -72)
    listCol:SetSize(340, 400)
    self.listCol = listCol

    self.search = C.Edit(listCol, 326, 40, false, true)
    self.search:SetPoint("TOPLEFT", 0, 0)
    local searchGlyph = C.Glyph(self.search, "search", 16)
    searchGlyph:SetPoint("LEFT", self.search, "LEFT", 14, 0)
    self.search.box:ClearAllPoints()
    self.search.box:SetPoint("TOPLEFT", self.search, "TOPLEFT", 38, -4)
    self.search.box:SetPoint("BOTTOMLEFT", self.search, "BOTTOMLEFT", 38, 4)
    self.search.box:SetPoint("RIGHT", self.search, "RIGHT", -12, 0)
    self.search:SetPlaceholder(S("Search Lychee notes", "搜索荔枝笔记"))
    self.search.box:HookScript("OnTextChanged", function(_, user) if user then self:RefreshList() end end)

    self.list = C.List(listCol, 340, 320, 72, function(key) self:Edit(key, true) end, nil, {
        initializeRow = function(row)
            row.playerIcon = C.GameIcon(row, 32)
            row.playerIcon:SetPoint("LEFT", 12, 0)
            row.date = C.Text(row, "", "font12", "dim")
            row.date:SetPoint("TOPRIGHT", -12, -14)
            row.date:SetJustifyH("RIGHT")
            row.title:ClearAllPoints()
            C.SetFont(row.title, "font16")
            C.SetLineHeight(row.title, "line22", true)
            row.title:SetWidth(0)
            row.title:SetPoint("TOPLEFT", 54, -12)
            row.title:SetPoint("TOPRIGHT", row.date, "LEFT", -8, 0)
            row.meta:ClearAllPoints()
            C.SetFont(row.meta, "font14")
            C.SetLineHeight(row.meta, "line20", true)
            row.meta:SetWidth(0)
            row.meta:SetPoint("BOTTOMLEFT", 54, 12)
            row.meta:SetPoint("BOTTOMRIGHT", -12, 12)
        end,
    })
    self.list:SetPoint("TOPLEFT", 0, -52)
    self.list:SetGutter(14)
    self.list:SetStyle({ radius = 8, selectionMark = false, selectionFill = true, alternateRows = true })
    self.renderRow = function(row, key)
        local record = self.records[key]
        local classFile = record.classFile
        local validClass = classFile and World.ClassIDs[classFile] ~= nil
        local color = ClassColor(classFile, T.text)
        if validClass then
            UI:SetMemberIcon(row.playerIcon, record)
            row.playerIcon:SetVertexColor(1, 1, 1, 1)
        else
            row.playerIcon:SetTexture(A.Media("friend.tga"))
            row.playerIcon:SetTexCoord(0, 1, 0, 1)
            row.playerIcon:SetVertexColor(unpack(T.dim))
        end
        ctx:SetText(row.title, record.key)
        ctx:Color(row.title, color)
        local preview = record.note and record.note:match("[^\r\n]+")
        ctx:SetText(row.meta, preview and preview:gsub("|", "||") or notes:T("noNote"))
        ctx:Color(row.meta, preview and T.muted or T.dim)
        ctx:SetText(row.date, DateText(record.updatedAt or record.createdAt))
    end
    self.empty = C.Text(listCol, notes:T("empty"), "font14", "dim")
    self.empty:SetPoint("TOPLEFT", self.list, "TOPLEFT", 12, -20)

    local editor = CreateFrame("Frame", nil, main)
    editor:SetPoint("TOPLEFT", listCol, "TOPRIGHT", 20, 0)
    editor:SetSize(380, 400)
    C.Panel(editor, "surfaceContainer", 20)
    self.editor = editor

    local caption = C.Text(editor, UI:T("notes"), "font12", "dim")
    caption:SetPoint("TOPLEFT", 24, -18)

    self.avatar = C.GameIcon(editor, 40)
    self.avatar:SetPoint("TOPLEFT", 24, -44)
    self.heading = C.Text(editor, "", "font20", "text")
    self.heading:SetPoint("TOPLEFT", 74, -44)
    self.heading:SetWordWrap(false)
    self.details = C.Text(editor, "", "font12", "muted")
    self.details:SetPoint("TOPLEFT", 74, -70)
    self.details:SetWordWrap(false)

    self.nameLabel = C.Text(editor, S("Player (First Surname)", "玩家（名字 姓氏）"), "font14", "muted")
    self.nameLabel:SetPoint("TOPLEFT", 24, -44)
    self.name = C.Edit(editor, 294, 40)
    self.name:SetPoint("TOPLEFT", 24, -68)
    self.name:SetPlaceholder(S("First name and surname", "名字 姓氏"))
    self.name.box:SetScript("OnEnterPressed", function() self.note.box:SetFocus() end)
    self.name.box:HookScript("OnTextChanged", function(box, user)
        if not user or self.key or self.classPicked or not self.profileKey then return end
        local key = Identity.CanonicalKey(box:GetText())
        local class = key and key:lower() == self.profileKey and Clean(self.player.classFile) or false
        if class ~= self.selectedClass then
            self.selectedClass = class
            self.classChoice:SetValue(class, ClassLabel(class))
        end
    end)

    self.classLabel = C.Text(editor, S("Class", "职业"), "font14", "muted")
    self.classChoice = C.Choice(editor, 294, ClassChoices, function(value)
        self.classPicked = true
        self.selectedClass = value or false
        if self.key then
            local color = ClassColor(self.selectedClass, T.text)
            self.ctx:Color(self.heading, color)
            if self.selectedClass and World.ClassIDs[self.selectedClass] then
                UI:SetMemberIcon(self.avatar, { classFile = self.selectedClass })
                self.avatar:SetVertexColor(1, 1, 1, 1)
            else
                self.avatar:SetTexture(A.Media("friend.tga"))
                self.avatar:SetTexCoord(0, 1, 0, 1)
                self.avatar:SetVertexColor(unpack(T.dim))
            end
        end
    end)
    self.classChoice:SetHeight(40)

    self.noteLabel = C.Text(editor, S("Note", "备注"), "font14", "muted")
    self.note = C.Edit(editor, 294, 160, true)
    self.note:SetPlaceholder(S("Write a note about this player…", "写下关于这位玩家的备注…"))

    local save = C.Button(editor, A:T("save"), 104, function() self:Save() end,
        { variant = "primary", height = 40, radius = 20 })
    save:SetPoint("BOTTOMRIGHT", -24, 20)
    self.delete = C.Button(editor, S("Delete note", "删除笔记"), 104, function() self:Delete() end,
        { variant = "text", selectionFill = false, height = 40 })
    self.delete:SetTextColors("muted", "accent", "accent")
    self.delete:SetPoint("BOTTOMLEFT", 16, 20)

    self.status = C.Text(editor, "", "font12", "muted")
    self.status:SetPoint("BOTTOMLEFT", 24, 68)
    self.actions = { save, self.delete, addButton }
    function self:GetGuideTarget(key)
        if key == "add" then return self.addButton end
        if key == "search" then return self.search end
        if key == "list" then return self.listCol end
        if key == "editor" then return self.editor end
    end
    return self
end
