local addonName, private = ...
local A = _G.LycheeGroupForever
local UI = A.UI or {}
A.UI = UI
UI.Pages = UI.Pages or {}

local Identity, Clean = A.Platform.Identity, A.Platform.Compat.CleanValue
local Page = {}
Page.__index = Page
local classColors = {}

local function S(en, zh)
    return A:GetLocale() == "enUS" and en or zh
end

local function RatingChoices(notes, filter)
    return {
        { value = filter and "all" or "none", label = filter and A:T("all") or notes:T("none") },
        { value = "recommended", label = notes:T("recommended") },
        { value = "blocked", label = notes:T("blocked") },
    }
end

function UI:OpenNotesTransfer(mode)
    return self:OpenTransferModal({ kind = "notes", mode = mode, importMode = "merge" })
end

function Page:RefreshList()
    local filter = self.filter.value
    local records = self.notes:List({
        rating = filter ~= "all" and filter or nil, query = self.search.box:GetText(), sort = "name",
    })
    local keys, byKey = {}, {}
    for index, record in ipairs(records) do
        keys[index], byKey[record.key] = record.key, record
    end
    self.records = byKey
    self.list:SetItems(keys, self.renderRow)
    self.list:Select(self.key)
    self.empty:SetShown(#keys == 0)
end

function Page:SetStatus(message)
    self.ctx:SetText(self.status, message or "")
end

function Page:Edit(player, clearStatus)
    local record, key = self.notes:Find(player)
    local data = type(player) == "table" and player or nil
    local identity = data and (Clean(data.identity) or (Clean(data.firstName) and data)
        or Clean(data.nameKey) or Clean(data.key) or Clean(data.displayName) or Clean(data.name)) or player
    local name = key or Identity.FormatDisplay(identity) or ""
    self.key, self.player = key, data
    self.guid = record and record.guid or data and Clean(data.guid)
    self.name.box:SetText(name)
    self.name.box:SetCursorPosition(0)
    self.name.box:SetEnabled(key == nil)
    self.ctx:SetText(self.heading, name ~= "" and name or self.notes:T("add"))
    self.ctx:SetText(self.details, type(self.guid) == "string" and self.guid or "")
    self.rating:SetValue(record and record.rating or "none")
    self.note.box:SetText(record and record.note or "")
    self.note.box:SetCursorPosition(0)
    self.delete:SetAvailable(key ~= nil)
    self.ctx:SetText(self.delete.label, S("Delete", "删除"))
    self.deletePending = nil
    self.list:Select(key, true)
    if self.active and self.ctx and self.ctx.Motion then
        self.ctx.Motion:Reveal(self.editor, "TOPLEFT", self.sidebar, "TOPRIGHT", 12, 0, 12, 0, 0.14)
    end
    if clearStatus then self:SetStatus() end
end

function Page:Save()
    local name = self.key or Identity.CanonicalKey(self.name.box:GetText())
    if not name then
        self:SetStatus(S("Enter the player's first name and surname.", "请输入玩家的名字和姓氏。"))
        self.name.box:SetFocus()
        return
    end
    local player = self.player or {}
    local samePlayer = name == Identity.CanonicalKey(player.identity or player.firstName and player
        or player.nameKey or player.key or player.displayName or player.name)
    local source = { nameKey = name }
    local changes = { rating = self.rating.value, note = self.note.box:GetText() }
    if self.key or samePlayer then
        source.guid = Clean(self.guid)
        source.unit = Clean(player.unit)
        changes.classFile, changes.specID = Clean(player.classFile), Clean(player.specID)
    end
    local record, err = self.notes:Save(source, changes)
    if not record then self:SetStatus(err); return end
    self.name.box:ClearFocus()
    self.note.box:ClearFocus()
    self:Edit(record.key)
    self:SetStatus(S("Note saved.", "记录已保存。"))
end

function Page:Delete()
    if not self.key then return end
    if not self.deletePending then
        self.deletePending = true
        self.ctx:SetText(self.delete.label, S("Delete again", "确认删除"))
        return
    end
    if self.notes:Remove(self.key) then
        self:Edit(nil)
        self:SetStatus(S("Note deleted.", "记录已删除。"))
    end
end

function Page:Enter(params)
    if not self.active then
        self.active = true
        A.Events:On("notes:changed", function(keys)
            self:RefreshList()
            if self.key and keys[self.key] and not self.notes:Find(self.key) then self:Edit(nil, true) end
        end, self)
    end
    local labels = RatingChoices(self.notes, true)
    for index, button in ipairs(self.filter.buttons) do self.ctx:SetText(button.label, labels[index].label) end
    labels = RatingChoices(self.notes)
    for index, button in ipairs(self.rating.buttons) do self.ctx:SetText(button.label, labels[index].label) end
    self.search:SetPlaceholder(S("Search player notes", "搜索玩家记录"))
    self.name:SetPlaceholder(S("First name and surname", "名字 姓氏"))
    self.note:SetPlaceholder(self.notes:T("note"))
    self.ctx:SetText(self.empty, self.notes:T("empty"))
    self.ctx:SetText(self.actions[1].label, A:T("save"))
    self.ctx:SetText(self.actions[3].label, S("New note", "新记录"))
    self.ctx:SetText(self.actions[4].label, S("Import", "导入"))
    self.ctx:SetText(self.actions[5].label, S("Export", "导出"))
    local player = params and (params.identity or params.playerKey or params.player)
    if player and (params.guid or params.classFile or params.specID or params.unit) then
        player = { identity = player, guid = params.guid, classFile = params.classFile, specID = params.specID, unit = params.unit }
    end
    if player then
        self.filter:SetValue("all")
        self.search.box:SetText("")
    end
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
    if self.ctx and self.ctx.Motion then self.ctx.Motion:FinishPlacement(self.editor) end
    self.records, self.player, self.guid, self.deletePending = nil, nil, nil, nil
    UI:HideTooltip()
end

function Page:GetMinSize()
    return 696, 360
end

function Page:GetGuideTarget()
    return self.editor
end

function Page:Reflow(width, height)
    local scale = A.Fonts:GetScale()
    if self.width == width and self.height == height and self.scale == scale then return end
    local horizontal = self.width ~= width or self.scale ~= scale
    local vertical = self.height ~= height
    self.width, self.height, self.scale = width, height, scale
    local sidebarWidth = math.max(320, math.min(384, math.floor(width * .40)))
    local editorWidth = math.max(330, width - sidebarWidth - 36)
    local controlHeight = math.max(34, math.ceil(30 * scale))
    local fieldWidth = editorWidth - 36
    if vertical then
        self.sidebar:SetHeight(math.max(1, height - 24))
        self.editor:SetHeight(math.max(1, height - 24))
    end
    local viewport = math.max(1, height - 58 - controlHeight * 2)
    local rowHeight = math.max(48, math.ceil(42 * scale))
    if rowHeight ~= self.list.rowHeight then
        self.list:SetRowHeight(rowHeight, rowHeight, viewport)
    else
        self.list:SetViewport(viewport)
    end
    if not horizontal then return end
    self.sidebar:SetWidth(sidebarWidth)
    self.editor:SetWidth(editorWidth)
    self.filter:Layout(sidebarWidth - 20, controlHeight)
    self.search:SetSize(sidebarWidth - 20, controlHeight)
    self.list:SetWidth(sidebarWidth - 20)
    self.name:SetSize(fieldWidth, controlHeight)
    self.rating:Layout(fieldWidth, controlHeight)
    self.note:SetWidth(fieldWidth)
    self.details:SetWidth(fieldWidth)
    self.heading:SetWidth(fieldWidth)
    self.status:SetWidth(fieldWidth)
    for index, button in ipairs(self.actions) do
        button:SetSize(math.floor((fieldWidth - (index <= 3 and 12 or 6)) / (index <= 3 and 3 or 2)), controlHeight)
    end
end

function Page:OnPreferencesChanged(changes)
    if self.width and (not changes or changes["settings.font"] or changes["settings.fontScale"]) then
        self:Reflow(self.width, self.height)
    end
end

UI.Pages.notes = function(host, container, ctx)
    ctx = ctx or UI:GetContext()
    local notes = assert(UI:GetNotes())
    local C = ctx.C
    local self = setmetatable({ ctx = ctx, notes = notes }, Page)
    local sidebar = CreateFrame("Frame", nil, container)
    local editor = CreateFrame("Frame", nil, container)
    self.sidebar, self.editor = sidebar, editor
    sidebar:SetPoint("TOPLEFT", 12, -12)
    C.Panel(sidebar, "surfaceLow", 24)
    editor:SetPoint("TOPLEFT", sidebar, "TOPRIGHT", 12, 0)
    C.Panel(editor, "surfaceLow", 24)

    self.filter = C.Segmented(sidebar, 276, RatingChoices(notes, true), function() self:RefreshList() end,
        { selectionMotion = true, fontSize = "font12" })
    self.filter:SetPoint("TOPLEFT", 10, -10)
    self.filter:SetValue("all")
    self.search = C.Edit(sidebar, 276, 34, false, true)
    self.search:SetPoint("TOPLEFT", self.filter, "BOTTOMLEFT", 0, -8)
    self.search:SetPlaceholder(S("Search player notes", "搜索玩家记录"))
    self.search.box:HookScript("OnTextChanged", function(_, user) if user then self:RefreshList() end end)
    self.list = C.List(sidebar, 276, 48, 48, function(key) self:Edit(key, true) end, nil, {
        initializeRow = function(row)
            row.playerIcon = C.Icon(row, 22)
            row.playerIcon:SetPoint("LEFT", 10, 0)
            row.badge = C.Text(row, "", "font12", "muted")
            row.badge:SetPoint("TOPRIGHT", -8, -6)
            row.title:SetWidth(0)
            row.title:SetPoint("TOPLEFT", 40, -6)
            row.title:SetPoint("TOPRIGHT", row.badge, "TOPLEFT", -8, 0)
            row.meta:SetWidth(0)
            row.meta:SetPoint("BOTTOMLEFT", 40, 6)
            row.meta:SetPoint("BOTTOMRIGHT", -10, 6)
        end,
    })
    self.list:SetPoint("TOPLEFT", self.search, "BOTTOMLEFT", 0, -8)
    self.list:SetStyle({ radius = 0 })
    self.renderRow = function(row, key)
        local record = self.records[key]
        local classFile = record.classFile
        local validClass = classFile and A.Platform.WorldData.ClassIDs[classFile] ~= nil
        local color = validClass and classColors[classFile]
        if not color and validClass then
            local class = RAID_CLASS_COLORS and RAID_CLASS_COLORS[classFile]
            color = class and { class.r, class.g, class.b, 1 } or ctx.Theme.text
            classColors[classFile] = color
        end
        if validClass then UI:SetMemberIcon(row.playerIcon, record) end
        row.playerIcon:SetShown(validClass == true)
        ctx:SetText(row.title, record.key)
        ctx:Color(row.title, color or ctx.Theme.text)
        local preview = record.note:match("[^\r\n]+")
        ctx:SetText(row.meta, preview and preview:gsub("|", "||") or notes:T("noNote"))
        ctx:SetText(row.badge, record.rating ~= "none" and notes:T(record.rating) or "")
        ctx:Color(row.badge, record.rating == "blocked" and ctx.Theme.warning or ctx.Theme.good)
    end
    self.empty = C.Text(sidebar, notes:T("empty"), "font14", "muted")
    self.empty:SetPoint("TOPLEFT", self.list, "TOPLEFT", 10, -16)

    self.heading = C.Text(editor, "", "font24", "text")
    self.heading:SetPoint("TOPLEFT", 18, -16)
    self.details = C.Text(editor, "", "font12", "muted")
    self.details:SetPoint("TOPLEFT", self.heading, "BOTTOMLEFT", 0, -4)
    self.name = C.Edit(editor, 294, 34)
    self.name:SetPoint("TOPLEFT", 18, -64)
    self.name:SetPlaceholder(S("First name and surname", "名字 姓氏"))
    self.name.box:SetScript("OnEnterPressed", function() self.note.box:SetFocus() end)
    self.rating = C.Segmented(editor, 294, RatingChoices(notes), nil, { selectionMotion = true, fontSize = "font12" })
    self.rating:SetPoint("TOPLEFT", self.name, "BOTTOMLEFT", 0, -8)
    self.note = C.Edit(editor, 294, 80, true)
    self.note:SetPoint("TOPLEFT", self.rating, "BOTTOMLEFT", 0, -8)
    self.note:SetPlaceholder(notes:T("note"))

    local save = C.Button(editor, A:T("save"), 92, function() self:Save() end, { variant = "primary" })
    self.delete = C.Button(editor, S("Delete", "删除"), 92, function() self:Delete() end)
    local new = C.Button(editor, S("New note", "新记录"), 92, function()
        self:Edit(nil, true)
        self.name.box:SetFocus()
    end)
    local import = C.Button(editor, S("Import", "导入"), 144, function() UI:OpenNotesTransfer("import") end)
    local export = C.Button(editor, S("Export", "导出"), 144, function() UI:OpenNotesTransfer("export") end)
    self.actions = { save, self.delete, new, import, export }
    import:SetPoint("BOTTOMLEFT", 18, 14)
    export:SetPoint("LEFT", import, "RIGHT", 6, 0)
    save:SetPoint("BOTTOMLEFT", import, "TOPLEFT", 0, 6)
    self.delete:SetPoint("LEFT", save, "RIGHT", 6, 0)
    new:SetPoint("LEFT", self.delete, "RIGHT", 6, 0)
    self.status = C.Text(editor, "", "font12", "muted")
    self.status:SetPoint("BOTTOMLEFT", save, "TOPLEFT", 0, 5)
    self.note:SetPoint("BOTTOMLEFT", save, "TOPLEFT", 0, 27)
    return self
end
