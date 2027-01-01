local function Frame(parent, shown)
    local frame = {
        parent = parent, shown = shown ~= false, width = 64, height = 48, level = 4, strata = "HIGH",
        path = "stock.ttf", fontSize = 12, flags = "OUTLINE", enabled = true,
        color = { 0.2, 0.2, 0.2, 1 }, shadow = { 0, 0, 0, 1 },
        points = {}, scripts = {}, hooks = {}, text = "",
    }
    function frame:GetParent() return self.parent end
    function frame:SetParent(value) self.parent = value end
    function frame:GetWidth() return self.width end
    function frame:GetHeight() return self.height end
    function frame:SetSize(width, height) self.width, self.height = width, height end
    function frame:SetWidth(width) self.width = width end
    function frame:GetFrameStrata() return self.strata end
    function frame:SetFrameStrata(value) self.strata = value end
    function frame:GetFrameLevel() return self.level end
    function frame:SetFrameLevel(value) self.level = value end
    function frame:GetNumPoints() return #self.points end
    function frame:GetPoint(index) return unpack(self.points[index], 1, 5) end
    function frame:SetPoint(...) self.points[#self.points + 1] = { ... } end
    function frame:ClearAllPoints() self.points = {} end
    function frame:IsShown() return self.shown end
    function frame:IsVisible() return self.shown and (not self.parent or self.parent:IsVisible()) end
    function frame:SetShown(value)
        if self.shown == value then return end
        self.shown = value
        self:Fire(value and "OnShow" or "OnHide")
    end
    function frame:Show() self:SetShown(true) end
    function frame:Hide() self:SetShown(false) end
    function frame:GetFont() return self.path, self.fontSize, self.flags end
    function frame:SetFont(path, size, flags) self.path, self.fontSize, self.flags = path, size, flags end
    function frame:GetTextColor() return unpack(self.color, 1, 4) end
    function frame:SetTextColor(r, g, b, a) self.color = { r, g, b, a or 1 } end
    function frame:GetShadowColor() return unpack(self.shadow, 1, 4) end
    function frame:SetShadowColor(r, g, b, a) self.shadow = { r, g, b, a or 1 } end
    function frame:GetText() return self.text end
    function frame:SetText(value) self.text = value end
    function frame:HasText() return self.text ~= "" end
    function frame:IsEnabled() return self.enabled end
    function frame:SetEnabled(value) self.enabled = value end
    function frame:HasFocus() return self.focus == true end
    function frame:SetFocus()
        if not self.focus then self.focus = true; self:Fire("OnEditFocusGained") end
    end
    function frame:ClearFocus()
        if self.focus then self.focus = false; self:Fire("OnEditFocusLost") end
    end
    function frame:GetScript(event) return self.scripts[event] end
    function frame:SetScript(event, value) self.scripts[event] = value end
    function frame:HookScript(event, value)
        self.hooks[event] = self.hooks[event] or {}
        table.insert(self.hooks[event], value)
    end
    function frame:Fire(event, ...)
        if self.scripts[event] then self.scripts[event](self, ...) end
        for _, fn in ipairs(self.hooks[event] or {}) do fn(self, ...) end
    end
    return frame
end

local function Test(Equal, Fixture)
    local env, Load = Fixture()
    local A = Load("Core/Events", "Platform/Compat")
    A.UI = { T = function(_, key) return key end }
    A.Fonts = { GetPath = function() return "lychee.ttf" end, GetScale = function() return 1 end }
    local allowed, popup, cleared, copied, synchronized = true, nil, 0, 0, 0
    local scrolling, edits, preemptions = 0, 0, 0
    local combat = false
    env.InCombatLockdown = function() return combat end
    env.C_AddOns = { LoadAddOn = function() error("The fixture already loaded VanillaStyle") end }
    env.C_LFGList = {
        IsPlayerAuthenticatedForLFG = function(categoryID) return allowed and categoryID == 114 end,
        GetLfgCategoryInfo = function() return { autoChooseActivity = true } end,
        ClearCreationTextFields = function() cleared = cleared + 1 end,
        CopyActiveEntryInfoToCreationFields = function() copied = copied + 1 end,
    }
    env.StaticPopup_Show = function(id) popup = id end
    env.LFGListingActivityView_OnShow = function() synchronized = synchronized + 1 end
    env.ScrollingEdit_OnTextChanged = function() scrolling = scrolling + 1 end
    env.hooksecurefunc = function(target, name, callback)
        local previous = target[name]
        target[name] = function(...)
            previous(...)
            callback(...)
        end
    end

    local stock, shell, external = Frame(nil, false), Frame(), Frame()
    local view = Frame(stock)
    local comment = Frame(view)
    local box = Frame(comment)
    local instructions = Frame(box, false)
    local border = Frame(comment)
    comment.TopTex = border
    instructions:SetText("Stock instructions")
    comment:SetPoint("CENTER", view, "CENTER", 3, -7)
    box:SetPoint("TOPLEFT", comment, "TOPLEFT", 2, -3)
    box:SetPoint("BOTTOMRIGHT", comment, "BOTTOMRIGHT", -1, 2)
    box:SetText("Registered draft")
    box.Instructions, comment.EditBox, view.Comment, stock.ActivityView = instructions, box, comment, view
    env.LFGListingFrame = stock
    shell:SetFrameStrata("DIALOG")
    shell:SetFrameLevel(15)
    function shell:SetFocused(focused) self.focused = focused end
    local function StockMouse() end
    local function StockText() end
    comment:SetScript("OnMouseDown", StockMouse)
    box:SetScript("OnTextChanged", StockText)
    local chunk = assert(loadfile("addon/LycheeGroupForever_UI/Native.lua"))
    setfenv(chunk, env)()
    local native, opts = A.UI.Native, {
        onLost = function(reason)
            Equal(reason, "preempted", "preemption reason")
            preemptions = preemptions + 1
        end,
        onTextChanged = function(actual, userInput)
            Equal(actual, box, "change uses registered edit box")
            Equal(userInput, true, "user input forwarded")
            edits = edits + 1
        end,
    }

    Equal(native:GetLeaseState(), "idle")
    Equal(native:ClearText(), false)
    Equal(native:CopyActiveEntryToFields(), false)
    combat = true
    Equal(native:AcquireComment(shell, 114, opts), nil, "combat defers acquisition")
    Equal(comment:GetParent(), view)
    combat = false
    box:SetFocus()
    Equal(native:AcquireComment(shell, 114, opts), box)
    Equal(native:GetLeaseState(), "leased")
    Equal(comment:GetParent(), shell)
    Equal(box:GetParent(), comment)
    Equal(comment:GetNumPoints(), 2)
    Equal(comment:GetFrameStrata(), "DIALOG")
    Equal(comment:GetFrameLevel(), 16)
    Equal(box:GetFrameLevel(), 17)
    shell:SetFrameStrata("LOW")
    shell:SetFrameLevel(2)
    native:SyncCommentLayer()
    Equal(comment:GetFrameStrata(), "LOW")
    Equal(box:GetFrameStrata(), "LOW")
    Equal(comment:GetFrameLevel(), 3)
    Equal(box:GetFrameLevel(), 4)
    Equal(box:HasFocus(), false)
    Equal(box:GetText(), "Registered draft")
    Equal(box:GetFont(), "lychee.ttf")
    Equal(instructions:IsShown(), false)
    Equal(border:IsShown(), false, "native border yields to the Material field")
    Equal(box:GetWidth(), 30, "borrowed field uses the shell width")
    comment:Fire("OnSizeChanged", 200, 120)
    Equal(box:GetWidth(), 182, "native viewport resize reflows the box")
    Equal(instructions:GetWidth(), 182, "native viewport resize reflows instructions")
    comment:Fire("OnMouseDown", "LeftButton")
    Equal(box:HasFocus(), true)
    Equal(shell.focused, true)
    box:Fire("OnTextChanged", true)
    Equal(scrolling, 1)
    Equal(edits, 1)
    Equal(native:ClearText(), true)
    Equal(native:CopyActiveEntryToFields(), true)
    Equal(cleared, 1)
    Equal(copied, 1)
    Equal(native:SyncFont("live.ttf", 22), true)
    Equal(box:GetFont(), "live.ttf")
    Equal(select(2, box:GetFont()), 22)
    Equal(instructions:GetFont(), "live.ttf")

    Equal(native:ReleaseComment("page"), true)
    Equal(native:GetLeaseState(), "idle")
    Equal(comment:GetParent(), view)
    Equal(comment:GetNumPoints(), 1)
    Equal(select(2, comment:GetPoint(1)), view)
    Equal(select(5, comment:GetPoint(1)), -7)
    Equal(comment:GetWidth(), 64)
    Equal(comment:GetHeight(), 48)
    Equal(comment:GetFrameStrata(), "HIGH")
    Equal(comment:GetFrameLevel(), 4)
    Equal(box:GetNumPoints(), 2)
    Equal(select(4, box:GetPoint(2)), -1)
    Equal(box:GetWidth(), 64)
    Equal(box:GetFont(), "stock.ttf")
    Equal(select(2, box:GetFont()), 12)
    Equal(select(3, box:GetFont()), "OUTLINE")
    Equal(instructions:GetFont(), "stock.ttf")
    Equal(instructions:GetText(), "Stock instructions")
    Equal(instructions:IsShown(), false)
    Equal(instructions:GetWidth(), 64)
    Equal(border:IsShown(), true)
    Equal(comment:GetScript("OnMouseDown"), StockMouse)
    Equal(box:GetScript("OnTextChanged"), StockText)
    Equal(box:GetScript("OnEscapePressed"), nil)
    Equal(box:HasFocus(), true)
    Equal(shell.focused, false)
    Equal(native:ReleaseComment("again"), false)
    Equal(native:GetLeaseState(), "idle")

    allowed = false
    Equal(native:AcquireComment(shell, 114, opts), box)
    Equal(native:IsAuthenticated(114), false)
    Equal(box:IsEnabled(), false)
    Equal(instructions:IsShown(), true)
    comment:Fire("OnMouseDown", "RightButton")
    Equal(popup, nil)
    comment:Fire("OnMouseDown", "LeftButton")
    Equal(popup, "GROUP_FINDER_AUTHENTICATOR_POPUP")
    Equal(box:HasFocus(), false)
    allowed = true
    Equal(native:AcquireComment(shell, 114, opts), box, "same shell updates the lease")
    Equal(native:IsAuthenticated(114), true)
    Equal(box:IsEnabled(), true)
    comment:SetParent(external)
    Equal(native:GetLeaseState(), "preempted")
    Equal(preemptions, 1)
    Equal(comment:GetParent(), view)
    Equal(comment:GetScript("OnMouseDown"), StockMouse)
    Equal(box:GetFont(), "stock.ttf")
    Equal(box:HasFocus(), true)
    Equal(native:ReleaseComment(), false)
    Equal(native:GetLeaseState(), "idle")

    Equal(native:AcquireComment(shell, 114, opts), box)
    box:SetParent(external)
    Equal(native:GetLeaseState(), "preempted")
    Equal(box:GetParent(), comment)
    Equal(comment:GetParent(), view)
    Equal(preemptions, 2)

    Equal(native:AcquireComment(shell, 114, opts), box)
    stock:Show()
    Equal(native:GetLeaseState(), "preempted")
    Equal(preemptions, 3)
    Equal(synchronized, 1)
    Equal(native:AcquireComment(shell, 114, opts), nil, "stock window keeps ownership while visible")
    stock:Hide()
    Equal(native:AcquireComment(shell, 114, opts), box)
    shell:Hide()
    Equal(native:GetLeaseState(), "idle")
    Equal(comment:GetParent(), view)
    Equal(box:GetFont(), "stock.ttf")
    local ir, ig, ib, ia = box.Instructions:GetTextColor()
    Equal(ir, 0.2, "instructions text color restored")
    Equal(ia, 1, "instructions text alpha restored")
    local _, _, _, sa = box.Instructions:GetShadowColor()
    Equal(sa, 1, "instructions shadow alpha restored")
end

if arg and arg[0] and arg[0]:match("test_native_lease%.lua$") then
    local count = 0
    local function Equal(actual, expected, message)
        count = count + 1
        assert(actual == expected, (message or "value") .. ": expected " .. tostring(expected) .. ", got " .. tostring(actual))
    end
    local function Fixture()
        local env = setmetatable({ LycheeGroupForever = {} }, { __index = _G })
        env._G = env
        local function Load(...)
            for index = 1, select("#", ...) do
                local name = select(index, ...)
                setfenv(assert(loadfile("addon/LycheeGroupForever/" .. name .. ".lua")), env)()
            end
            return env.LycheeGroupForever
        end
        return env, Load
    end
    Test(Equal, Fixture)
    print(("native_lease: %d assertions passed"):format(count))
end

return Test
