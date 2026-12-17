local A = _G.LycheeGroupForever
local UI = A.UI

local COLLAPSED_HEIGHT = 100
local EXPANDED_HEIGHT = COLLAPSED_HEIGHT + 54
local ROW_GAP = 12
local TEXT_LEFT = 62
local HISTORY_RIGHT = 6

local function HexColor(r, g, b)
    return ("|cff%02x%02x%02x"):format(
        math.floor((r or 1) * 255 + 0.5),
        math.floor((g or 1) * 255 + 0.5),
        math.floor((b or 1) * 255 + 0.5)
    )
end

local function SetSublayer(panel, sublayer)
    if panel and panel.regions then
        for _, region in ipairs(panel.regions) do
            if region.SetDrawLayer then region:SetDrawLayer("BACKGROUND", sublayer) end
        end
    end
end

local function FitHistory(row, width)
    if not row.ageWidth then return end
    local count = row.countWidth
    local inline = row.ageWidth + (count > 0 and count + 20 or 0)
    local stacked = count > 0 and row.headerEnd + 8 + inline + 20 + HISTORY_RIGHT > width
    if row.stacked ~= stacked then
        row.stacked = stacked
        row.age:ClearAllPoints()
        row.count:ClearAllPoints()
        if stacked then
            row.count:SetPoint("BOTTOMRIGHT", row.history, "RIGHT", -10, 0)
            row.age:SetPoint("TOPRIGHT", row.history, "RIGHT", -10, 0)
        else
            row.age:SetPoint("RIGHT", -10, 0)
            row.count:SetPoint("RIGHT", row.age, "LEFT", -20, 0)
        end
        row.history:SetHeight(stacked and 42 or 28)
    end
    row.arrow:SetShown(count > 0 and not stacked)
    local historyWidth = math.max(64, (stacked and math.max(count, row.ageWidth) or inline) + 20)
    if row.historyWidth ~= historyWidth then
        row.historyWidth = historyWidth
        row.history:SetWidth(historyWidth)
    end
end

function UI:NewWhispersView(parent, page, ctx)
    local C, theme = ctx.C, ctx.Theme
    local root = CreateFrame("Frame", nil, parent)
    root:SetPoint("TOPLEFT", 24, -122)
    root:SetPoint("BOTTOMRIGHT", -24, 36)
    local view = { frame = root, filter = "all" }
    local byKey, keys
    local list, replyBar, input
    local buttons = {}
    local compact = { variant = "compact", height = 28, radius = 7 }
    local accentC = theme.accent or theme.primary or { 0.85, 0.25, 0.3, 1 }
    local declineSurfaces = {
        { accentC[1], accentC[2], accentC[3], 0.10 },
        { accentC[1], accentC[2], accentC[3], 0.16 },
        { accentC[1], accentC[2], accentC[3], 0.28 },
    }
    local goodC = theme.good or { 0.66, 0.84, 0.73, 1 }
    local warnC = theme.warning or { 0.90, 0.77, 0.55, 1 }
    local outlineC = theme.outlineVariant or { 0.28, 0.28, 0.28, 1 }
    local goodTint = { goodC[1], goodC[2], goodC[3], 0.16 }
    local warnTint = { warnC[1], warnC[2], warnC[3], 0.16 }

    local toolbar = CreateFrame("Frame", nil, root)
    toolbar:SetPoint("TOPLEFT")
    toolbar:SetSize(208, 36)
    C.Panel(toolbar, "surfaceContainer", 10)
    for index, filter in ipairs({ "all", "uninvited" }) do
        local button = C.Button(toolbar, "", 99, function()
            if view.filter == filter then return end
            view.filter = filter
            list:SetPixelOffset(0, false)
            page:SyncWhispers()
        end, compact)
        button:SetPoint("LEFT", 4 + (index - 1) * 101, 0)
        buttons[filter] = button
    end
    local clear = C.Button(root, UI:T("whisperClear"), 96, function() page.group:ClearWhispers() end,
        { variant = "tonal", height = 32, radius = 8 })
    clear:SetPoint("TOPRIGHT", 0, -2)

    local function History(row, key)
        local entry = byKey[key]
        if not entry then return end
        local note = entry.applicant and entry.applicant.note
        if not note and #entry.messages <= 1 and not entry.noteReason and #entry.lastText <= 36 then return end
        local r, g, b = UI:ClassColor(entry.classFile)
        local classHex = HexColor(r, g, b)
        local title = classHex .. entry.name .. "|r"
        if entry.level then title = title .. " |cffA6A6A6· " .. UI:T("levelValue", entry.level) .. "|r" end
        local lines = {}
        if note and note ~= "" then lines[1] = note end
        local selfLabel = UI:T("whisperYou")
        for index = math.max(1, #entry.messages - 5), #entry.messages do
            local message = entry.messages[index]
            if message.dir == "out" then
                lines[#lines + 1] = "|cffAAC7FF" .. selfLabel .. ":|r |cffB8C2CC" .. message.text .. "|r"
            else
                lines[#lines + 1] = classHex .. entry.name .. ":|r |cffF0F0F0" .. message.text .. "|r"
            end
        end
        UI:ShowHintTooltip(row, title, table.concat(lines, "\n"), {
            width = 300, preferBelow = false, rev = entry.messageCount, status = entry.noteReason, statusColor = theme.muted,
        })
    end

    local function SyncReplyHost()
        if not replyBar then return end
        local targetRow
        if list and list.rows then
            for _, row in ipairs(list.rows) do
                local active = view.replyKey ~= nil and row:IsShown() and row.key == view.replyKey
                if row.reply then
                    row.reply:SetActive(active)
                    if row.reply.label then ctx:SetText(row.reply.label, UI:T(active and "whisperCollapse" or "whisperReply")) end
                end
                if active then targetRow = row end
            end
        end
        if not targetRow then
            if replyBar.SetParent and replyBar.GetParent and replyBar:GetParent() ~= root then
                replyBar:SetParent(root)
            end
            replyBar:Hide()
            return
        end
        local wasFocused = input and input.box and input.box.HasFocus and input.box:HasFocus()
        if replyBar.SetParent and (not replyBar.GetParent or replyBar:GetParent() ~= targetRow) then
            replyBar:SetParent(targetRow)
        end
        replyBar:ClearAllPoints()
        replyBar:SetPoint("TOPLEFT", targetRow, "TOPLEFT", 16, 2 - COLLAPSED_HEIGHT)
        replyBar:SetPoint("TOPRIGHT", targetRow, "TOPRIGHT", -16, 2 - COLLAPSED_HEIGHT)
        if replyBar.SetFrameLevel and targetRow.GetFrameLevel then
            replyBar:SetFrameLevel(targetRow:GetFrameLevel() + 5)
        end
        replyBar:Show()
        if wasFocused and input and input.box and input.box.SetFocus then
            input.box:SetFocus()
        end
    end

    list = C.List(root, 450, 184, COLLAPSED_HEIGHT + ROW_GAP, function(key) page.group:MarkWhispersRead(key) end, History)
    list:SetRowHeight(COLLAPSED_HEIGHT + ROW_GAP, COLLAPSED_HEIGHT)
    if list.SetRowHeightResolver then
        list:SetRowHeightResolver(function(key)
            return key == view.replyKey and EXPANDED_HEIGHT or COLLAPSED_HEIGHT
        end)
    end
    list:SetPoint("TOPLEFT", 0, -46)
    list:SetGutter(14)
    list:SetStyle({ selectionFill = false, selectionMark = false, alternateRows = false, radius = 12 })
    if _G.hooksecurefunc and list.Refresh then
        hooksecurefunc(list, "Refresh", SyncReplyHost)
    end
    local empty = C.Text(root, "", "font16", "muted")
    empty:SetPoint("CENTER", list, "CENTER")

    function view:Resize(width, height)
        if not width or not height then return end
        local viewport = math.max(EXPANDED_HEIGHT, height - 204)
        if width ~= self.width then list:SetWidth(width); self.width = width end
        if viewport ~= self.viewport then list:SetViewport(viewport); self.viewport = viewport end
        self.height = height
        SyncReplyHost()
    end

    function view:CloseReply()
        if not self.replyKey then return end
        self.replyKey = nil
        input.box:ClearFocus()
        input.box:SetText("")
        if replyBar.SetParent and replyBar.GetParent and replyBar:GetParent() ~= root then
            replyBar:SetParent(root)
        end
        replyBar:Hide()
        if list.RefreshGeometry then list:RefreshGeometry() end
        SyncReplyHost()
    end

    local function OpenReply(key)
        local entry = byKey[key]
        if not entry then return end
        if view.replyKey == key then
            view:CloseReply()
            return
        end
        input.box:SetText("")
        view.replyKey = key
        input:SetPlaceholder(UI:T("replyTo", entry.name))
        if list.RefreshGeometry then list:RefreshGeometry() end
        SyncReplyHost()
        page.group:MarkWhispersRead(key)
        input.box:SetFocus()
    end

    list:SetRowInitializer(function(row)
        row.title:Hide()
        row.meta:Hide()
        row.card = C.Panel(row, "surfaceContainer", 12)
        SetSublayer(row.card, -8)
        row.unread = row:CreateTexture(nil, "ARTWORK")
        row.unread:SetColorTexture(unpack(theme.primary))
        row.unread:SetWidth(3)
        row.unread:SetPoint("TOPLEFT", 6, -14)
        row.unread:SetPoint("BOTTOMLEFT", 6, 14)
        row.avatar = C.GameIcon(row, 32)
        row.avatar:SetPoint("TOPLEFT", 18, -14)
        row.history = CreateFrame("Button", nil, row)
        row.history:SetPoint("RIGHT", row, "TOPRIGHT", -HISTORY_RIGHT, -25)
        row.age = C.Text(row.history, "", "font12", "dim")
        row.age:SetWordWrap(false)
        row.count = C.Text(row.history, "", "font12", warnC)
        row.arrow = C.Text(row.history, "›", "font12", warnC)
        row.arrow:SetPoint("CENTER", row.age, "LEFT", -10, 0)
        row:HookScript("OnSizeChanged", FitHistory)
        row.history:SetScript("OnEnter", function() History(row, row.key) end)
        row.history:SetScript("OnClick", function() History(row, row.key) end)
        row.history:SetScript("OnLeave", function() UI:HideTooltip(true) end)
        row.name = C.Text(row, "", "font14", "text")
        row.name:SetPoint("LEFT", row, "TOPLEFT", TEXT_LEFT, -25)
        row.name:SetWordWrap(false)
        row.levelChip = CreateFrame("Frame", nil, row)
        row.levelChip:EnableMouse(false)
        row.levelChip:SetHeight(24)
        C.Panel(row.levelChip, "surfaceHigh", 8)
        row.level = C.Text(row.levelChip, "", "font12", "muted")
        row.level:SetPoint("CENTER")
        row.levelChip:Hide()
        row.roles = { C.Icon(row, 16), C.Icon(row, 16), C.Icon(row, 16) }
        row.ratingChip = CreateFrame("Frame", nil, row)
        row.ratingChip:EnableMouse(false)
        row.ratingChip:SetHeight(24)
        row.ratingBg = C.Panel(row.ratingChip, warnTint, 8)
        row.rating = C.Text(row.ratingChip, "", "font12", "muted")
        row.rating:SetPoint("CENTER", 9, 0)
        row.notebook = UI.Members:NoteIcon(row.ratingChip, 14)
        row.notebook:SetPoint("LEFT", 10, 0)
        row.ratingChip:Hide()
        row.dismiss = C.IconButton(row, nil, 32, function()
            local entry = byKey[row.key]
            if entry and entry.applicant then page.group:DeclineApplicant(row.key)
            else page.group:DismissWhisper(row.key) end
        end, {
            height = 32, radius = 16, iconSize = 20, surfaceColors = declineSurfaces,
        })
        if row.dismiss.icon then row.dismiss.icon:SetTexture(theme.media .. "decline.tga") end
        row.dismiss:HookScript("OnEnter", function(button)
            local entry = byKey[row.key]
            UI:ShowHintTooltip(button, UI:T(entry and entry.applicant and "decline" or "dismissContact"), row.name:GetText())
        end)
        row.dismiss:HookScript("OnLeave", function() UI:HideTooltip(true) end)
        row.dismiss:SetPoint("TOPRIGHT", -16, -50)
        row.reply = C.Button(row, UI:T("whisperReply"), 64, function() OpenReply(row.key) end,
            { variant = "tonal", height = 32, radius = 8 })
        row.reply:SetPoint("RIGHT", row.dismiss, "LEFT", -8, 0)
        row.invite = C.Button(row, UI:T("invite"), 72, function()
            local entry = byKey[row.key]
            local invite = entry and entry.applicant and page.group.InviteApplicant or page.group.InviteWhisper
            local ok, err = invite(page.group, row.key)
            if not ok and err then UI:ShowNotice(err) end
        end, { variant = "primary", height = 32, radius = 8 })
        row.invite:SetPoint("RIGHT", row.reply, "LEFT", -8, 0)
        row.statusPill = CreateFrame("Frame", nil, row)
        row.statusPill:EnableMouse(false)
        row.statusPill:SetAllPoints(row.invite)
        C.Panel(row.statusPill, goodTint, 8)
        row.status = C.Text(row.statusPill, "", "font12", "good")
        row.status:SetPoint("CENTER")
        row.statusPill:Hide()
        row.bubble = CreateFrame("Frame", nil, row)
        row.bubble:EnableMouse(false)
        row.bubble:SetHeight(42)
        row.bubble:SetPoint("TOPLEFT", row, "TOPLEFT", TEXT_LEFT, -45)
        row.bubble:SetPoint("TOPRIGHT", row.invite, "TOPLEFT", -12, 5)
        C.Panel(row.bubble, { 1, 1, 1, 0.045 }, 10)
        row.preview = C.Text(row.bubble, "", "font13", "text")
        row.preview:SetPoint("LEFT", row.bubble, "LEFT", 12, 0)
        row.preview:SetPoint("RIGHT", row.bubble, "RIGHT", -12, 0)
        row.preview:SetWordWrap(true)
        row.preview:SetMaxLines(2)
    end)

    local roleNames = { "TANK", "HEALER", "DAMAGER" }
    local roleKeys = { "tank", "healer", "dps" }
    local function Render(row, key)
        local entry = byKey[key]
        if not entry then return end
        UI:SetMemberIcon(row.avatar, entry)
        ctx:SetText(row.name, entry.name)
        row.name:SetTextColor(UI:ClassColor(entry.classFile))
        local anchor = row.name
        local headerEnd = TEXT_LEFT + math.ceil(row.name:GetStringWidth())
        if entry.level then
            ctx:SetText(row.level, entry.levelText or UI:T("levelValue", entry.level))
            local levelWidth = math.ceil(row.level:GetStringWidth()) + 20
            row.levelChip:SetWidth(levelWidth)
            headerEnd = headerEnd + 8 + levelWidth
            row.levelChip:ClearAllPoints()
            row.levelChip:SetPoint("LEFT", anchor, "RIGHT", 8, 0)
            row.levelChip:Show()
            anchor = row.levelChip
        else
            ctx:SetText(row.level, "")
            row.levelChip:Hide()
        end
        for i, icon in ipairs(row.roles) do
            local role = roleNames[i]
            if entry.roles and entry.roles[roleKeys[i]] or entry.role == role then
                UI:SetRoleIcon(icon, role)
                icon:ClearAllPoints()
                icon:SetPoint("LEFT", anchor, "RIGHT", 8, 0)
                icon:Show()
                headerEnd = headerEnd + 8 + 16
                anchor = icon
            else
                icon:Hide()
            end
        end
        local hasNote = view.showNotes
            and (entry.noteType ~= nil or (type(entry.noteReason) == "string" and entry.noteReason ~= ""))
        if hasNote then
            ctx:SetText(row.rating, UI:T("noteTag"))
            ctx:Color(row.rating, warnC)
            local noteWidth = math.ceil(row.rating:GetStringWidth()) + 38
            row.ratingChip:SetWidth(noteWidth)
            headerEnd = headerEnd + 8 + noteWidth
            row.ratingChip:ClearAllPoints()
            row.ratingChip:SetPoint("LEFT", anchor, "RIGHT", 8, 0)
            row.ratingChip:Show()
        else
            ctx:SetText(row.rating, "")
            row.ratingChip:Hide()
        end
        local multiple = entry.messageCount > 1
        row.history:EnableMouse(multiple)
        row.count:SetShown(multiple)
        if multiple then ctx:SetText(row.count, UI:T("whisperMessages", entry.messageCount)) end
        ctx:Color(row.age, multiple and warnC or theme.muted)
        ctx:SetText(row.age, A.Presentation.FormatAge(GetTime() - entry.lastAt))
        row.headerEnd = headerEnd
        row.countWidth = multiple and math.ceil(row.count:GetStringWidth()) or 0
        row.ageWidth = math.ceil(row.age:GetStringWidth())
        FitHistory(row, row:GetWidth())
        local preview = entry.lastDir == "out"
            and ("|cffA6A6A6" .. UI:T("whisperYou") .. "：|r|cffC4C4C4" .. entry.lastText .. "|r")
            or entry.lastText
        ctx:SetText(row.preview, preview)
        row.unread:SetShown(entry.thread and entry.thread.status == "unread" or entry.status == "unread")
        local replying = key == view.replyKey
        row.reply:SetActive(replying)
        ctx:SetText(row.reply.label, UI:T(replying and "whisperCollapse" or "whisperReply"))
        local invited = not entry.canInvite
        row.invite:SetShown(not invited)
        row.statusPill:SetShown(invited)
        if invited then ctx:SetText(row.status, UI:T(entry.status == "joined" and "whisperJoined" or "whisperInvited")) end
    end

    replyBar = CreateFrame("Frame", nil, root)
    replyBar:SetHeight(44)
    local divider = replyBar:CreateTexture(nil, "ARTWORK")
    divider:SetColorTexture(outlineC[1], outlineC[2], outlineC[3], 0.35)
    divider:SetHeight(1)
    divider:SetPoint("TOPLEFT", 0, 0)
    divider:SetPoint("TOPRIGHT", 0, 0)
    local function Send()
        if not view.replyKey then return end
        local ok, err = page.group:ReplyWhisper(view.replyKey, input.box:GetText())
        if ok then view:CloseReply()
        elseif err then UI:ShowNotice(err) end
    end
    local send = C.Button(replyBar, UI:T("whisperSend"), 64, Send, { variant = "primary", height = 32, radius = 8 })
    send:SetPoint("BOTTOMRIGHT", 0, 0)
    input = C.Edit(replyBar, 280, 32)
    input:SetPoint("BOTTOMLEFT", 0, 0)
    input:SetPoint("RIGHT", send, "LEFT", -8, 0)
    input:HookScript("OnSizeChanged", function(control, width)
        if control.placeholder then control.placeholder:SetWidth(math.max(1, width - 24)) end
    end)
    input.box:SetMaxBytes(255)
    input.box:SetScript("OnEnterPressed", Send)
    input.box:SetScript("OnEscapePressed", function() view:CloseReply() end)
    replyBar:Hide()

    function view:Sync()
        local data = page.group:GetIncomingView(page.roleFilter, self.filter == "uninvited")
        local total, uninvited = data.total, data.uninvited
        self.showNotes = not A.GetSetting or A:GetSetting("noteMarks") ~= false
        ctx:SetText(buttons.all.label, ("%s (%d)"):format(UI:T("all"), total))
        ctx:SetText(buttons.uninvited.label, ("%s (%d)"):format(UI:T("whisperUninvited"), uninvited))
        for filter, button in pairs(buttons) do button:SetActive(self.filter == filter) end
        local canClear = select(1, page.group:GetWhisperCount()) > 0
        clear:SetEnabled(canClear)
        clear:SetAlpha(canClear and 1 or 0.4)
        keys, byKey = data.keys, data.byKey
        if self.replyKey and not byKey[self.replyKey] then self:CloseReply() end
        list:SetItems(keys, Render)
        SyncReplyHost()
        empty:SetShown(#keys == 0)
        if #keys == 0 then ctx:SetText(empty, UI:T(total == 0 and "whispersEmpty" or "whispersAllInvited")) end
    end

    function view:Hide()
        self:CloseReply()
        list:Clear()
        byKey, keys = nil, nil
        root:Hide()
    end
    return view
end
