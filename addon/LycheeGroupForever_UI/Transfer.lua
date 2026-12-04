local A = _G.LycheeGroupForever
local UI = A.UI
local Transfer = {}
UI.Transfer = Transfer

local prefix = "LGFT-"
local maxThemeLength = 512 * 1024

local function ThemeText(themeID)
    local definition, err = A.API.Theme:Export(themeID)
    if not definition then return nil, err end
    local encoded = C_EncodingUtil.EncodeBase64(C_EncodingUtil.SerializeCBOR(definition))
    if encoded then return prefix .. encoded end
end

local function ImportTheme(text, activate)
    text = text:match("^%s*(.-)%s*$")
    if #text > maxThemeLength or text:sub(1, #prefix) ~= prefix then return nil, UI:T("invalidData") end
    local encoded = C_EncodingUtil.DecodeBase64(text:sub(#prefix + 1))
    local definition = encoded and C_EncodingUtil.DeserializeCBOR(encoded)
    if type(definition) ~= "table" then return nil, UI:T("invalidData") end
    return A.API.Theme:Import(definition, { activate = activate == true })
end

local function Export(opts)
    if opts.text ~= nil then return opts.text end
    if opts.kind == "theme" then return ThemeText(opts.themeID) end
    local notes, err = A.Loader:EnsureModule("notes")
    if not notes then return nil, err end
    return notes:Export()
end

local function Import(opts, text)
    if opts.onImport then return opts.onImport(text, opts) end
    if opts.kind == "theme" then return ImportTheme(text, opts.activate) end
    local notes, err = A.Loader:EnsureModule("notes")
    if not notes then return nil, err end
    return notes:Import(text, opts.importMode or "merge")
end

local function Title(opts, importing)
    if opts.title then return opts.title end
    if opts.kind == "theme" then return UI:T(importing and "importTheme" or "exportTheme") end
    return UI:T(importing and "importNotes" or "exportNotes")
end

local function Build(host)
    local ctx, overlays = host:GetContext(), host.overlays
    local C = ctx.C
    local modal = C.Modal(host.frame, 584, 356, "", function() overlays:Close("transfer", "dismissed") end)
    local body = modal.content
    local input = C.Edit(body, 536, 160, true, false, "modal")
    local help = C.Text(body, "", "font14", "muted")
    help:SetPoint("TOPLEFT")
    help:SetPoint("TOPRIGHT")
    help:SetJustifyH("LEFT")
    local status = C.Text(body, "", "font14", "muted")
    status:SetPoint("LEFT", body, "BOTTOMLEFT", 0, 20)
    status:SetJustifyH("LEFT")
    local button = C.Button(body, "", 132, function()
        if not modal.importing then
            input.box:SetFocus()
            input.box:HighlightText()
            return
        end
        local ok, result, err = pcall(Import, modal.options, input.box:GetText())
        if not ok or result == nil or result == false then
            ctx:SetText(status, ok and (err or UI:T("transferFailed")) or UI:T("invalidData"))
            ctx:Color(status, ctx.Theme.warning)
            return
        end
        local imported = modal.options.kind == "theme" and UI:T("themeImportResult") or UI:T("importResult", tonumber(result) or 0)
        if type(result) == "table" then
            local count = 0
            for _ in pairs(result) do count = count + 1 end
            imported = UI:T("importResult", count)
        end
        ctx:SetText(status, type(err) == "string" and err or imported)
        ctx:Color(status, ctx.Theme.good)
        if modal.options.onImported then modal.options.onImported(result) end
    end, { variant = "primary" })
    button:SetPoint("BOTTOMRIGHT")
    input:SetPoint("TOPLEFT", help, "BOTTOMLEFT", 0, -12)
    input:SetPoint("BOTTOMRIGHT", button, "TOPRIGHT", 0, 12)
    status:SetPoint("RIGHT", button, "LEFT", -12, 0)
    status:SetWordWrap(true)

    input.box:HookScript("OnTextChanged", function(box, userInput)
        if userInput and modal.readOnlyText ~= nil and box:GetText() ~= modal.readOnlyText then
            box:SetText(modal.readOnlyText)
            box:HighlightText()
        end
    end)
    function modal:Reflow()
        self:SetSize(math.min(584, host.frame:GetWidth() - 24), 356 + math.max(0, ctx.fontScale - 1) * 120)
        self.title:SetWidth(self:GetWidth() - ctx.Theme.modalTitleReserve)
        if self.options then
            ctx:SetText(self.title, Title(self.options, self.importing))
            ctx:SetText(help, self.options.help or UI:T(self.importing
                and (self.options.kind == "theme" and "themeImportHelp" or "importHelp") or "copyHint"))
            help:SetHeight(math.max(ctx:GetLineHeight("line20"), help:GetStringHeight()))
            ctx:SetText(button.label, UI:T(self.importing and "import" or "selectAll"))
        end
    end
    modal.input, modal.status = input, status
    overlays:Register("transfer", modal, {
        modal = true, escape = true, reflow = function() modal:Reflow() end,
        onClose = function(reason)
            local opts = modal.options
            modal.options, modal.readOnlyText = nil, nil
            input.box:ClearFocus()
            input.box:SetText("")
            if opts and opts.onClose then opts.onClose(reason) end
        end,
    })
    host.transferModal = modal
    return modal
end

function Transfer:Open(host, opts)
    opts = opts or {}
    if not host:IsOpen() then return false end
    local importing = opts.mode == "import"
    local ok, content, err = true, opts.text or "", nil
    if not importing then ok, content, err = pcall(Export, opts) end
    if not ok or type(content) ~= "string" then
        local reason = ok and err or UI:T("transferFailed")
        host:ShowNotice(reason or UI:T("transferFailed"))
        return false, reason
    end
    host:HideTooltip(true)
    host:GetContext():CloseMenu()
    local modal = host.transferModal or Build(host)
    host.overlays:Close("transfer", "replace")
    modal.options, modal.importing, modal.readOnlyText = opts, importing, not importing and content or nil
    modal.input.box:SetText(content)
    UI:SetText(modal.status, "")
    host.overlays:Show("transfer")
    modal.input.box:SetFocus()
    if not importing then modal.input.box:HighlightText() end
    host:GetMotion():Alpha(modal, 1, .16, 0)
    return modal
end
