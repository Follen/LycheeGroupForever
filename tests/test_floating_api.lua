return function(Equal, Fixture)
    local function MakeFrame()
        local hooks = {}
        local frame = {}
        function frame:HookScript(name, fn)
            hooks[name] = hooks[name] or {}
            hooks[name][#hooks[name] + 1] = fn
        end
        function frame:Fire(name, ...)
            if hooks[name] then
                for _, fn in ipairs(hooks[name]) do fn(self, ...) end
            end
        end
        function frame:RegisterEvent() end
        function frame:UnregisterEvent() end
        function frame:SetScript() end
        return frame
    end

    local env, Load = Fixture()
    local settings = { floating = true, floatingCompatibility = true }
    local hostState = { host = nil, size = nil, label = nil, shows = 0, hides = 0, dismisses = 0 }
    local summary = { text = "Find", count = 0, recruiting = false, idle = true, attention = false, page = "find" }
    env.CreateFrame = function() return MakeFrame() end
    env.geterrorhandler = function() return function(err) error(err) end end
    env.LycheeGroupForever = {
        GetSetting = function(_, key) return settings[key] end,
        Media = function(file) return file end,
        Floating = {
            GetSummary = function() return summary end,
            SetHost = function(self, host, size, label)
                self.host = host
                hostState.host, hostState.size, hostState.label = host, size, label
            end,
            SetPopupBounds = function(self, frames) self.popupBounds = frames end,
            ShowPanel = function(self, owner, anchor)
                hostState.shows = hostState.shows + 1
                hostState.lastAnchor = anchor
                self.popupOwner = owner
                return true
            end,
            ScheduleHide = function() hostState.hides = hostState.hides + 1 end,
            Dismiss = function(self)
                hostState.dismisses = hostState.dismisses + 1
                self.popupOwner = nil
            end,
            Toggle = function() return true end,
        },
    }
    env.LibStub = { GetLibrary = function() return { GetDataObjectByName = function() return {} end } end }

    local A = Load("API", "Adapters/DataBroker")
    local API = A.API.Floating
    local broker = A.Adapters.DataBroker

    Equal(API:IsAvailable(), true, "floating API available when both settings enabled")
    Equal(API:IsAttached(), false, "no external mount initially")

    local ownerA, ownerB = {}, {}
    local hostFrame, labelObj = MakeFrame(), {}
    local released = 0
    local ok, err = API:Attach(ownerA, hostFrame, 24, labelObj, function() released = released + 1 end)
    Equal(ok, true, "external addon can attach via API:Attach")
    Equal(err, nil)
    Equal(API:IsAttached(), true, "IsAttached reflects active mount")
    Equal(hostState.host, hostFrame)
    Equal(hostState.size, 24)
    Equal(hostState.label, labelObj)

    local okB, errB = API:Attach(ownerB, MakeFrame(), 24, {}, function() end)
    Equal(okB, false, "second owner cannot steal active mount")
    Equal(errB, "occupied")

    Equal(API:Detach(ownerB), false, "foreign owner cannot detach mount")
    Equal(API:IsAttached(), true)

    Equal(API:ShowPopup(ownerA), true, "attached owner can open popup without explicit anchor")
    Equal(A.Floating.popupOwner, ownerA)
    Equal(API:HidePopup(ownerB), false, "foreign owner cannot hide another owner's popup")
    Equal(API:HidePopup(ownerA), true, "popup owner can schedule hide")
    Equal(hostState.hides, 1)

    settings.floatingCompatibility = false
    A.Floating:PublishStatus()
    Equal(API:IsAttached(), false, "disabling external integration detaches active mount")
    Equal(released, 1, "detach invokes owner release callback")
    Equal(A.Floating.popupOwner, nil, "disabling external integration dismisses open popup")

    local okDisabled, errDisabled = API:Attach(ownerA, hostFrame, 24, labelObj, function() end)
    Equal(okDisabled, false, "Attach rejects while unavailable")
    Equal(errDisabled, "unavailable")

    settings.floatingCompatibility = true
    local brokerFrame = MakeFrame()
    Equal(broker:Initialize(), true)
    local beforeShows = hostState.shows
    broker.object.OnEnter(brokerFrame)
    Equal(hostState.shows, beforeShows + 1, "DataBroker hover opens popup when available")
    Equal(A.Floating.popupOwner, brokerFrame)
    Equal(hostState.lastAnchor, brokerFrame)

    brokerFrame:Fire("OnHide")
    Equal(A.Floating.popupOwner, nil, "hiding broker frame dismisses popup immediately")

    broker.object.OnEnter(brokerFrame)
    Equal(hostState.shows, beforeShows + 2)
    settings.floatingCompatibility = false
    A.Floating:PublishStatus()
    Equal(A.Floating.popupOwner, nil, "disabling toolbar closes an open broker popup")
    broker.object.OnEnter(brokerFrame)
    Equal(hostState.shows, beforeShows + 2, "disabled toolbar ignores broker hover")

    settings.floatingCompatibility, settings.floating = true, false
    broker.object.OnEnter(brokerFrame)
    Equal(hostState.shows, beforeShows + 2, "disabled floating ignores broker hover")
end
