local _, private = ...
local A = _G.LycheeGroupForever
local states, index, L = private.States, {}, private.L
local Suite = {}
A.TestSuite = Suite
for i, state in ipairs(states) do index[state.id] = i end

function Suite:GetStates()
    local out = {}
    for i, state in ipairs(states) do out[i] = { id = state.id, label = state.label, group = state.group } end
    return out
end

local function Bar(host)
    local C = host:GetContext().C
    local frame = CreateFrame("Frame", nil, host.frame)
    frame:SetFrameStrata("FULLSCREEN_DIALOG")
    frame:SetClampedToScreen(true)
    frame:SetSize(456, 42)
    frame:SetPoint("BOTTOM", host.frame, "TOP", 0, 6)
    C.Panel(frame, "surface", 12)
    local function Button(label, command, x)
        local button = C.Button(frame, label, 76, function() Suite:RunSlash(command) end, { variant = "tonal", height = 30 })
        button:SetPoint("LEFT", x, 0)
    end
    Button(L("Prev", "上一个"), "prev", 6)
    Button(L("Next", "下一个"), "next", 292)
    Button(L("Close", "关闭"), "close", 374)
    frame.caption = C.Text(frame, "", "font14", "text")
    frame.caption:SetPoint("CENTER", -41, 0)
    return frame
end

local function Reset(host)
    if not host.frame then return end
    host:CloseMenu()
    host:HideTooltip(true)
    host.overlays:CloseAll("preview")
    host:CloseContacts()
    host:FinishHide()
end

local function Release()
    local host = Suite.host
    if not host then return end
    if Suite.bar then Suite.bar:Hide() end
    A.BlockedLeaders = Suite.blocked
    local find = host.controllers and host.controllers.find
    if find then find.controller:SetRailCollapsed(Suite.collapsed, false) end
    host.onSandboxHide = Suite.previousHide
    host:ClearSandboxProviders()
    Suite.host, Suite.stateId, Suite.previousHide, Suite.blocked = nil, nil, nil, nil
end

function Suite:Close()
    local host = self.host
    if not host then return true end
    if host:IsOpen() then host:Hide() end
    Reset(host)
    if self.host then
        Release()
        host:UnbindContacts()
    end
    return true
end

local function Render(state)
    local host = Suite.host
    Reset(host)
    A.BlockedLeaders = Suite.blocked
    local group = private.Sandbox:New(state)
    if group.blocked then A.BlockedLeaders = group.blocked end
    host:SetSandboxProviders(group, group.notes)
    private.Render(host, state, group)
    if not Suite.headless then
        Suite.bar = Suite.bar or Bar(host)
        Suite.bar.caption:SetText(("%02d / %d   %s"):format(index[state.id], #states, state.label))
        Suite.bar:Show()
    elseif Suite.bar then Suite.bar:Hide() end
    Suite.stateId = state.id
end

function Suite:ShowState(id)
    local state = states[index[id]]
    if not state then return false, L("Unknown state ", "未知场景 ") .. tostring(id) end
    if not self.host then return self:Open(id) end
    local ok, err = pcall(Render, state)
    if not ok then self:Close(); return false, err end
    return true
end

function Suite:Open(id, opts)
    id = id or states[1].id
    if not index[id] then return false, L("Unknown state ", "未知场景 ") .. tostring(id) end
    if not self.host then
        local host, err = A:EnsureModule("ui")
        if not host then return false, err end
        self.host, self.blocked, self.previousHide = host, A.BlockedLeaders, host.onSandboxHide
        self.collapsed = A.Appearance:GetRailCollapsed()
        host.onSandboxHide = Release
    end
    self.headless = opts and opts.headless == true
    return self:ShowState(id)
end

function Suite:RunSlash(arg)
    local cmd = (arg or ""):match("^%s*(.-)%s*$"):lower()
    if cmd == "close" or cmd == "stop" or cmd == "" and self.host then return self:Close() end
    if cmd == "list" then
        for _, state in ipairs(states) do A:Print(state.id .. "  " .. state.label) end
        return true
    end
    local ok, err
    if cmd == "next" or cmd == "prev" then
        local delta = cmd == "next" and 1 or -1
        local i = index[self.stateId] or (delta == 1 and 0 or 1)
        ok, err = self:ShowState(states[(i - 1 + delta) % #states + 1].id)
    else
        ok, err = self:Open(cmd ~= "" and cmd or nil)
    end
    if not ok then A:Print(err) end
    return ok, err
end

local function Bounds(widget)
    local left, bottom, width, height = widget:GetRect()
    if not left or not width or width <= 0 or height <= 0 then return end
    local scale = widget:GetEffectiveScale()
    return { left = left * scale, bottom = bottom * scale, right = (left + width) * scale,
        top = (bottom + height) * scale, width = width * scale, height = height * scale }
end

local function Outside(box, parent)
    return parent and (box.left < parent.left - 2 or box.right > parent.right + 2
        or box.top > parent.top + 2 or box.bottom < parent.bottom - 2)
end

local function Intersection(a, b)
    local x = math.min(a.right, b.right) - math.max(a.left, b.left)
    local y = math.min(a.top, b.top) - math.max(a.bottom, b.bottom)
    return x, y
end

local controls = { Button = true, CheckButton = true, EditBox = true, Slider = true }
local function Visible(w)
    return w:IsVisible() and w:GetAlpha() > 0 and w._hitVisible ~= false
end

function Suite:AuditCurrentState()
    local host = self.host
    if not host then return nil, L("Preview closed", "预览已关闭") end
    private.Settle(host)
    local report = { stateId = self.stateId, pageID = host.pageID, hostBounds = Bounds(host.frame),
        truncated = {}, clipped = {}, overlaps = {}, blankControls = {}, visibleTexts = {} }
    local roots, seen, texts = {}, {}, {}
    local function Root(frame, name)
        if frame and Visible(frame) then roots[frame] = name end
    end
    Root(host.frame, "host")
    Root(host.dock, "contacts")
    Root(host.Tooltip.frame, "tooltip")
    Root(host:GetContext().menu, "menu")
    for key, entry in pairs(host.overlays.entries) do
        if entry.order then Root(entry.frame, key) end
    end
    local function Text(value)
        if value and value:find("%S") and not texts[value] then
            texts[value] = true
            table.insert(report.visibleTexts, value)
        end
    end
    local function Walk(w, path, parent, boundary, listCell, control, clip)
        if seen[w] or not Visible(w) or w == self.bar then return end
        seen[w] = true
        local kind, box = w:GetObjectType(), Bounds(w)
        if clip and box then
            local x, y = Intersection(box, clip)
            if x <= 0 or y <= 0 then return end
        end
        local font = kind == "FontString"
        local texture = kind == "Texture" or kind == "MaskTexture"
        local value = (font or kind == "EditBox" or controls[kind] and w.GetText) and w:GetText() or nil
        Text(value)
        listCell = listCell or w._hitVisible ~= nil
        local info = { path = path, widgetKind = kind, bounds = box, text = value }
        if font and w:IsTruncated() then
            info.width, info.stringWidth = w:GetWidth(), w:GetStringWidth()
            info.isListCell, info.isControlLabel = listCell == true, control == true and not listCell
            table.insert(report.truncated, info)
        end
        if box and not texture and (Outside(box, parent) or Outside(box, boundary)) then
            info.parentBounds = parent
            table.insert(report.clipped, info)
        end
        if texture then return w:GetTexture() ~= nil or w:GetAtlas() ~= nil end
        if not font and not w.GetChildren then return end
        local ink = value and value:find("%S") ~= nil
        if font then return ink, ink and info or nil end
        local siblings = {}
        local clips = kind == "ScrollFrame" or w:DoesClipChildren()
        local function Visit(children)
            for i, child in ipairs(children) do
                if not roots[child] then
                    local childPath = path .. "/" .. child:GetObjectType() .. i
                    local visible, item = Walk(child, childPath, not clips and box or nil, boundary,
                        listCell, control or controls[kind], clips and box or clip)
                    ink = ink or visible
                    if item and item.bounds then
                        for _, other in ipairs(siblings) do
                            local x, y = Intersection(item.bounds, other.bounds)
                            if x >= 2 and y >= 2 then
                                table.insert(report.overlaps, { first = other, second = item, width = x, height = y })
                            end
                        end
                        table.insert(siblings, item)
                    end
                end
            end
        end
        Visit({ w:GetRegions() })
        Visit({ w:GetChildren() })
        if (kind == "Button" or kind == "CheckButton") and box and not ink and w:IsMouseEnabled() and w:IsEnabled() then
            table.insert(report.blankControls, info)
        end
        return ink, controls[kind] and info or nil
    end
    for root, name in pairs(roots) do Walk(root, name, nil, Bounds(root), false, false) end
    table.sort(report.visibleTexts)
    return report
end
