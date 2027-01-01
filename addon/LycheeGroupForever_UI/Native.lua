local A = _G.LycheeGroupForever
local UI = A.UI
local Compat = A.Platform.Compat
local clean = Compat.CleanValue
local Native = { state = "idle" }
UI.Native = Native

local watchedParents = setmetatable({}, { __mode = "k" })
local watchedWindows = setmetatable({}, { __mode = "k" })
local watchedShells = setmetatable({}, { __mode = "k" })
local stockBorder = {
    "TopLeftTex", "TopRightTex", "TopTex", "BottomLeftTex", "BottomRightTex",
    "BottomTex", "LeftTex", "RightTex", "MiddleTex",
}

local function SaveRegion(region)
    local saved = {
        parent = region:GetParent(), points = {}, width = region:GetWidth(), height = region:GetHeight(),
        strata = region:GetFrameStrata(), level = region:GetFrameLevel(), shown = region:IsShown(),
    }
    for index = 1, region:GetNumPoints() do saved.points[index] = { region:GetPoint(index) } end
    return saved
end

local function RestoreRegion(region, saved)
    if region:GetParent() ~= saved.parent then region:SetParent(saved.parent) end
    region:ClearAllPoints()
    region:SetSize(saved.width, saved.height)
    for _, point in ipairs(saved.points) do region:SetPoint(unpack(point, 1, 5)) end
    region:SetFrameStrata(saved.strata)
    region:SetFrameLevel(saved.level)
    region:SetShown(saved.shown)
end

local function SetFocused(shell, focused)
    if shell.SetFocused then shell:SetFocused(focused) end
end

local function Restore(lease)
    local box, comment = lease.box, lease.comment
    box:ClearFocus()
    for _, binding in ipairs(lease.scripts) do binding[1]:SetScript(binding[2], binding[3]) end
    RestoreRegion(comment, lease.stockComment)
    RestoreRegion(box, lease.stockBox)
    box:SetFont(unpack(lease.font, 1, 3))
    box:SetEnabled(lease.enabled)
    if lease.instructions then
        box.Instructions:SetFont(unpack(lease.instructions.font, 1, 3))
        if lease.instructions.color and box.Instructions.SetTextColor then
            box.Instructions:SetTextColor(unpack(lease.instructions.color, 1, 4))
        end
        if lease.instructions.shadow and box.Instructions.SetShadowColor then
            box.Instructions:SetShadowColor(unpack(lease.instructions.shadow, 1, 4))
        end
        box.Instructions:SetText(lease.instructions.text)
        box.Instructions:SetWidth(lease.instructions.width)
        box.Instructions:SetShown(lease.instructions.shown)
    end
    for region, shown in pairs(lease.art) do region:SetShown(shown) end
    SetFocused(lease.shell, false)
end

function Native:IsAuthenticated(categoryID)
    local check = C_LFGList and C_LFGList.IsPlayerAuthenticatedForLFG
    if Compat.IsSecret(categoryID) or categoryID ~= nil and type(categoryID) ~= "number" then return false end
    return check and clean(check(categoryID)) == true or false
end

function Native:ShowAuthenticatorPopup()
    return StaticPopup_Show("GROUP_FINDER_AUTHENTICATOR_POPUP")
end

function Native:ReleaseComment(reason)
    local lease = self.lease
    if not lease then
        if reason ~= "preempted" then self.state = "idle" end
        return false
    end
    local preempted = reason == "preempted"
        or lease.comment:GetParent() ~= lease.shell or lease.box:GetParent() ~= lease.stockBox.parent
    self.lease = nil
    self.state = preempted and "preempted" or "idle"
    Restore(lease)
    if lease.view:IsVisible() and LFGListingActivityView_OnShow then
        LFGListingActivityView_OnShow(lease.view)
    end
    if lease.hadFocus and lease.box:IsEnabled() then lease.box:SetFocus() end
    if preempted and lease.opts.onLost then lease.opts.onLost(reason or "preempted") end
    return true
end

function Native:GetLeaseState()
    local lease = self.lease
    if lease and (lease.comment:GetParent() ~= lease.shell or lease.box:GetParent() ~= lease.stockBox.parent) then
        self:ReleaseComment("preempted")
    end
    return self.state
end

local function WatchParent(region)
    if watchedParents[region] then return end
    watchedParents[region] = true
    hooksecurefunc(region, "SetParent", function(target)
        local lease = Native.lease
        if lease and (target == lease.comment or target == lease.box) then Native:GetLeaseState() end
    end)
end

local function WatchWindow(frame, view)
    if watchedWindows[frame] then return end
    watchedWindows[frame] = true
    local function OnShow()
        if Native.lease and Native.lease.frame == frame then Native:ReleaseComment("preempted") end
    end
    frame:HookScript("OnShow", OnShow)
    view:HookScript("OnShow", OnShow)
end

local function WatchShell(shell)
    if watchedShells[shell] then return end
    watchedShells[shell] = true
    shell:HookScript("OnHide", function(target)
        if Native.lease and Native.lease.shell == target then Native:ReleaseComment("hide") end
    end)
end

function Native:SyncFont(path, size)
    if self:GetLeaseState() ~= "leased" then return false end
    local lease = self.lease
    local context = lease.opts.context or UI.context
    path = path or (context and context.fontPath) or A.Fonts:GetPath()
    size = size or (context and context:GetFontSize("nativeFontSize")) or 14 * A.Fonts:GetScale()
    lease.box:SetFont(path, size, "")
    if lease.instructions then
        lease.box.Instructions:SetFont(path, size, "")
        local dim = context and context.Theme and (context.Theme.dim or context.Theme.muted)
        if dim and lease.box.Instructions.SetTextColor then
            lease.box.Instructions:SetTextColor(dim[1], dim[2], dim[3], dim[4] or 1)
        end
        if lease.box.Instructions.SetShadowColor then
            lease.box.Instructions:SetShadowColor(0, 0, 0, 0)
        end
    end
    return true
end

local function RefreshInstructions(lease)
    if not lease.instructions then return end
    local box = lease.box
    box.Instructions:SetShown(not lease.authorized or not box:HasText())
end

local function Configure(lease, categoryID, opts)
    lease.categoryID, lease.opts = categoryID, opts
    lease.authorized = Native:IsAuthenticated(categoryID)
    local box = lease.box
    if not lease.authorized then box:ClearFocus() end
    box:SetEnabled(lease.authorized)
    if lease.instructions then
        local id = clean(categoryID)
        local category = type(id) == "number" and C_LFGList.GetLfgCategoryInfo and clean(C_LFGList.GetLfgCategoryInfo(id))
        local required = category and clean(category.autoChooseActivity) == true
        box.Instructions:SetText(not lease.authorized and (_G.LFG_AUTHENTICATOR_DESCRIPTION_BOX or UI:T("nativeAuthenticator"))
            or required and (_G.DESCRIPTION_OF_YOUR_GROUP_MANDATORY or UI:T("nativeRequired"))
            or _G.DESCRIPTION_OF_YOUR_GROUP or UI:T("comment"))
        RefreshInstructions(lease)
    end
end

local function Bind(lease, region, event, fn)
    local previous = region:GetScript(event)
    lease.scripts[#lease.scripts + 1] = { region, event, previous }
    region:SetScript(event, function(self, ...)
        if Native:GetLeaseState() == "leased" and Native.lease == lease then
            fn(self, previous, ...)
        elseif previous then
            previous(self, ...)
        end
    end)
end

local function BindScripts(lease)
    local box, comment = lease.box, lease.comment
    local function MouseDown(_, _, button)
        if button ~= "LeftButton" or lease.opts.owner and lease.opts.owner.readOnly then return end
        if not Native:IsAuthenticated(lease.categoryID) then Native:ShowAuthenticatorPopup()
        elseif lease.authorized then box:SetFocus() end
    end
    Bind(lease, comment, "OnMouseDown", MouseDown)
    Bind(lease, comment, "OnSizeChanged", function(control, previous, width, height)
        if previous then previous(control, width, height) end
        box:SetWidth(math.max(1, width - 18))
        if lease.instructions then box.Instructions:SetWidth(box:GetWidth()) end
    end)
    Bind(lease, box, "OnMouseDown", MouseDown)
    Bind(lease, box, "OnTextChanged", function(input, _, userInput)
        ScrollingEdit_OnTextChanged(input, comment)
        RefreshInstructions(lease)
        if lease.opts.onTextChanged then lease.opts.onTextChanged(input, userInput == true) end
    end)
    Bind(lease, box, "OnEditFocusGained", function(input, previous)
        if previous then previous(input) end
        SetFocused(lease.shell, true)
    end)
    Bind(lease, box, "OnEditFocusLost", function(input, previous)
        if previous then previous(input) end
        SetFocused(lease.shell, false)
    end)
    Bind(lease, box, "OnEscapePressed", function(input) input:ClearFocus() end)
end

local function ApplyCommentLayer(lease)
    local shell, comment, box = lease.shell, lease.comment, lease.box
    comment:SetFrameStrata(shell:GetFrameStrata())
    comment:SetFrameLevel(shell:GetFrameLevel() + 1)
    box:SetFrameStrata(shell:GetFrameStrata())
    box:SetFrameLevel(comment:GetFrameLevel() + 1)
end

function Native:SyncCommentLayer()
    if self:GetLeaseState() == "leased" then ApplyCommentLayer(self.lease) end
end

function Native:AcquireComment(shell, categoryID, opts)
    opts = opts or {}
    if not shell or InCombatLockdown() then return nil, UI:T("nativeUnavailable") end
    if self:GetLeaseState() == "leased" and self.lease.shell == shell then
        Configure(self.lease, categoryID, opts)
        self:SyncFont()
        return self.lease.box
    end
    self:ReleaseComment("replace")
    if not LFGListingFrame then C_AddOns.LoadAddOn("Blizzard_GroupFinder_VanillaStyle") end
    local frame = LFGListingFrame
    local view = frame and frame.ActivityView
    local comment = view and view.Comment
    local box = comment and comment.EditBox
    if not box or frame:IsVisible() then return nil, UI:T("nativeUnavailable") end

    local lease = {
        shell = shell, frame = frame, view = view, comment = comment, box = box,
        stockComment = SaveRegion(comment), stockBox = SaveRegion(box),
        hadFocus = box:HasFocus(), enabled = box:IsEnabled(), font = { box:GetFont() }, scripts = {}, art = {},
    }
    if box.Instructions then
        lease.instructions = {
            font = { box.Instructions:GetFont() },
            color = box.Instructions.GetTextColor and { box.Instructions:GetTextColor() } or nil,
            shadow = box.Instructions.GetShadowColor and { box.Instructions:GetShadowColor() } or nil,
            text = box.Instructions:GetText(), shown = box.Instructions:IsShown(), width = box.Instructions:GetWidth(),
        }
    end
    box:ClearFocus()
    comment:SetParent(shell)
    comment:ClearAllPoints()
    local inset = opts.inset or 8
    local function HideArt(region)
        if region and lease.art[region] == nil then
            lease.art[region] = region:IsShown()
            region:Hide()
        end
    end
    for _, key in ipairs(stockBorder) do HideArt(comment[key]) end
    HideArt(comment.NineSlice)
    HideArt(comment.CharCount)
    if comment.GetRegions then
        for _, region in ipairs({ comment:GetRegions() }) do HideArt(region) end
    end
    comment:SetPoint("TOPLEFT", shell, "TOPLEFT", inset, -inset)
    comment:SetPoint("BOTTOMRIGHT", shell, "BOTTOMRIGHT", -inset, inset)
    ApplyCommentLayer(lease)
    comment:Show()
    box:Show()
    self.lease, self.state = lease, "leased"
    BindScripts(lease)
    box:SetWidth(math.max(1, shell:GetWidth() - 2 * inset - 18))
    if lease.instructions then box.Instructions:SetWidth(box:GetWidth()) end
    Configure(lease, categoryID, opts)
    self:SyncFont()
    WatchParent(comment)
    WatchParent(box)
    WatchWindow(frame, view)
    WatchShell(shell)
    return box
end

function Native:ClearText()
    if self:GetLeaseState() ~= "leased" then return false end
    C_LFGList.ClearCreationTextFields()
    return true
end

function Native:ClearFocus()
    if self:GetLeaseState() == "leased" then self.lease.box:ClearFocus() end
end

function Native:CopyActiveEntryToFields()
    if self:GetLeaseState() ~= "leased" then return false end
    C_LFGList.CopyActiveEntryInfoToCreationFields()
    return true
end
