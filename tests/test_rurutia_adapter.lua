return function(Equal, Fixture)
    local function MakeFrame(opts)
        opts = opts or {}
        local scripts = {}
        local hooks = {}
        local shown = opts.shown ~= false
        local visible = opts.visible ~= false
        local width = opts.width or 80
        local height = opts.height or 24
        local top = opts.top or 600
        local scale = opts.scale or 1
        local points = opts.points or { { "CENTER", nil, "CENTER", 0, 0 } }
        local frame = {}
        function frame:IsShown() return shown end
        function frame:IsVisible() return visible and shown end
        function frame:Show() shown = true end
        function frame:Hide() shown = false end
        function frame:SetShown(v) shown = v == true end
        function frame:GetWidth() return width end
        function frame:SetWidth(w) width = w end
        function frame:GetHeight() return height end
        function frame:SetHeight(h) height = h end
        function frame:GetTop() return top end
        function frame:GetEffectiveScale() return scale end
        function frame:GetNumPoints() return #points end
        function frame:GetPoint(i)
            local p = points[i]
            if not p then return nil end
            return p[1], p[2], p[3], p[4], p[5]
        end
        function frame:ClearAllPoints() points = {} end
        function frame:SetPoint(a, b, c, d, e) points[#points + 1] = { a, b, c, d, e } end
        function frame:GetScript(name) return scripts[name] end
        function frame:SetScript(name, fn) scripts[name] = fn end
        function frame:HookScript(name, fn)
            hooks[name] = hooks[name] or {}
            hooks[name][#hooks[name] + 1] = fn
        end
        function frame:Fire(name, ...)
            if scripts[name] then scripts[name](self, ...) end
            if hooks[name] then
                for _, fn in ipairs(hooks[name]) do fn(self, ...) end
            end
        end
        function frame:RegisterEvent() end
        function frame:UnregisterEvent() end
        return frame
    end

    local function MakeText(initial)
        local f = MakeFrame({ width = 48, height = 16 })
        local text = initial or ""
        local fontPath, fontSize, fontFlags = "Fonts\\FRIZQT__.TTF", 12, ""
        function f:GetText() return text end
        function f:SetText(v) text = v or "" end
        function f:GetStringWidth() return #text * 7 end
        function f:GetUnboundedStringWidth() return #text * 7 end
        function f:SetWordWrap() end
        function f:SetJustifyH() end
        function f:GetFont() return fontPath, fontSize, fontFlags end
        function f:SetFont(p, s, fl) fontPath, fontSize, fontFlags = p, s, fl end
        return f
    end

    local env, Load = Fixture()
    local attachedOwner, detachedCount, popupShown, popupHidden, boundsCalls = nil, 0, 0, 0, 0
    local available = true
    env.wipe = function(t)
        for k in pairs(t) do t[k] = nil end
        return t
    end
    env.CreateFrame = function() return MakeFrame() end
    env.hooksecurefunc = function() end
    env.C_AddOns = { GetAddOnMetadata = function() return nil end }
    env.LycheeGroupForever = {
        API = {
            Floating = {
                IsAvailable = function() return available end,
                Attach = function(_, owner, _, _, _, restore)
                    attachedOwner = { owner = owner, restore = restore }
                    return true
                end,
                Detach = function(_, owner)
                    detachedCount = detachedCount + 1
                    if attachedOwner and attachedOwner.owner == owner then
                        local restore = attachedOwner.restore
                        attachedOwner = nil
                        if restore then restore() end
                    end
                end,
                Refresh = function() end,
                SetPopupBounds = function() boundsCalls = boundsCalls + 1 end,
                ShowPopup = function() popupShown = popupShown + 1 end,
                HidePopup = function() popupHidden = popupHidden + 1 end,
                Toggle = function() end,
                Subscribe = function() return function() end end,
            },
        },
    }

    local A = Load("Adapters/Rurutia")
    local R = A.Adapters.Rurutia

    local meetingFrame = MakeFrame({ width = 90, height = 22, top = 700 })
    local meetingIcon = MakeFrame({ width = 24, height = 24 })
    local meetingText = MakeText("MeetingStone")
    local meetingRecord = { active = true, frame = meetingFrame, icon = meetingIcon, text = meetingText }
    local view = {
        records = { meetingstone = meetingRecord },
        HideTooltip = function() end,
    }

    R:Sync(view)
    Equal(R.record, meetingRecord, "rurutia attaches active meetingstone record")
    Equal(boundsCalls >= 1, true, "initial sync computes popup bounds")

    local beforeBounds = boundsCalls
    R.view = nil
    R:RefreshPopupBounds(nil)
    Equal(boundsCalls, beforeBounds, "RefreshPopupBounds(nil) returns safely without error")

    R:RefreshPopupBounds({})
    Equal(boundsCalls, beforeBounds, "RefreshPopupBounds({}) guards missing view.records")

    R:ApplyLayout(nil)
    Equal(R.record, meetingRecord, "ApplyLayout(nil) returns safely without mutating attachment")

    meetingFrame:Fire("OnEnter")
    Equal(popupShown, 1, "hover OnEnter with nil R.view does not crash and still shows popup")

    meetingFrame:Fire("OnLeave")
    Equal(popupHidden, 1, "hover OnLeave hides popup")

    R:Sync(nil)
    Equal(R.record, nil, "Sync(nil) releases attachment when RurutiaSuite is unavailable")
    Equal(detachedCount >= 1, true, "Sync(nil) calls API:Detach")
    Equal(meetingText:GetText(), "MeetingStone", "Restore puts back original label text")

    local uiParent = MakeFrame({ width = 1920, height = 1080 })
    local qgFrame = MakeFrame({
        width = 76, height = 20, top = 700,
        points = { { "TOP", uiParent, "TOP", -475.5, -2 } },
    })
    local msFrame = MakeFrame({
        width = 77, height = 20, top = 700,
        points = { { "TOP", uiParent, "TOP", -396, -2 } },
    })
    local hbFrame = MakeFrame({
        width = 60, height = 20, top = 700,
        points = { { "TOP", uiParent, "TOP", -324.5, -2 } },
    })
    local qgRecord = { active = true, frame = qgFrame, icon = MakeFrame({ width = 23, height = 23 }), text = MakeText("Polestar") }
    local msRecord = { active = true, frame = msFrame, icon = MakeFrame({ width = 23, height = 23 }), text = MakeText("MeetingStone") }
    local hbRecord = { active = true, frame = hbFrame, icon = MakeFrame({ width = 30, height = 31 }), text = MakeText("Handbook") }
    local layoutView = {
        records = { questguide = qgRecord, meetingstone = msRecord, handbook = hbRecord },
        HideTooltip = function() end,
    }

    R:Sync(layoutView)
    local qgP, qgRel, qgRP, qgX = qgFrame:GetPoint(1)
    Equal(qgP, "TOP", "questguide moves to meetingstone original anchor point")
    Equal(qgRel, uiParent, "questguide stays anchored to UIParent")
    Equal(qgRP, "TOP", "questguide preserves relative point")
    Equal(qgX, -396, "questguide occupies meetingstone slot x when handbook is enabled")
    local msP, msRel, msRP, msX = msFrame:GetPoint(1)
    Equal(msP, "RIGHT", "lychee anchors its right edge to questguide")
    Equal(msRel, qgFrame, "lychee anchors to questguide frame")
    Equal(msRP, "LEFT", "lychee anchors to questguide left edge")
    Equal(msX, -10, "lychee keeps -10 gap left of questguide")

    hbRecord.active = false
    hbFrame:Hide()
    R:Sync(layoutView)
    local qgP2, _, _, qgX2 = qgFrame:GetPoint(1)
    Equal(qgP2, "TOP", "disabling handbook keeps questguide anchor type")
    Equal(qgX2, -396, "disabling handbook does not shift questguide left")
    local msP2, msRel2, _, msX2 = msFrame:GetPoint(1)
    Equal(msP2, "RIGHT", "disabling handbook keeps lychee anchored to questguide")
    Equal(msRel2, qgFrame, "disabling handbook keeps lychee attached to questguide")
    Equal(msX2, -10, "disabling handbook does not shift lychee left")

    qgRecord.active = false
    qgFrame:Hide()
    R:Sync(layoutView)
    local qgRestoredP, _, _, qgRestoredX = qgFrame:GetPoint(1)
    Equal(qgRestoredP, "TOP", "hiding questguide restores its original point")
    Equal(qgRestoredX, -475.5, "hiding questguide restores its original RS x coordinate")
    local msSoloP, msSoloRel, _, msSoloX = msFrame:GetPoint(1)
    Equal(msSoloP, "TOP", "hiding both neighbors restores lychee to meetingstone slot")
    Equal(msSoloRel, uiParent, "hiding both neighbors restores lychee parent anchor")
    Equal(msSoloX, -396, "hiding both neighbors keeps lychee at meetingstone x")

    hbRecord.active = true
    hbFrame:Show()
    R:Sync(layoutView)
    local msHbP, msHbRel, msHbRP, msHbX = msFrame:GetPoint(1)
    Equal(msHbP, "RIGHT", "only handbook active anchors lychee right to handbook")
    Equal(msHbRel, hbFrame, "only handbook active anchors lychee to handbook frame")
    Equal(msHbRP, "LEFT", "only handbook active anchors to handbook left edge")
    Equal(msHbX, -6, "only handbook active keeps -6 gap left of handbook")

    R:Release()
    local msEndP, _, _, msEndX = msFrame:GetPoint(1)
    Equal(msEndP, "TOP", "Release restores meetingstone original point")
    Equal(msEndX, -396, "Release restores meetingstone original x coordinate")
end
