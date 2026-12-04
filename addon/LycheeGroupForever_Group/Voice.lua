local _, G = ...
local C = _G.LycheeGroupForever.Platform.Compat
local V = {}
G.Voice = V

local fields = { "None", "Legacy", "Discord", "Custom" }

function V:Normalize(mode)
    mode = C.CleanValue(mode)
    local modes = Enum.LFGEntryVoiceMode
    for _, field in ipairs(fields) do
        if modes[field] ~= nil and mode == modes[field] then return mode end
    end
end

function V:IsDiscordEnabled()
    return C_Discord and C_Discord.IsVoiceEnabled
        and C.CleanValue(C_Discord.IsVoiceEnabled()) == true or false
end

function V:GetOptions()
    local modes = Enum.LFGEntryVoiceMode
    local options = {}
    for _, field in ipairs(fields) do
        if modes[field] ~= nil then
            options[#options + 1] = {
                mode = modes[field], label = G:T("voice" .. field),
                enabled = field ~= "Discord" or self:IsDiscordEnabled(),
            }
        end
    end
    return options
end

function V:GetActiveMode()
    local modes, providers = Enum.LFGEntryVoiceMode, Enum.VoiceProviderID
    local channel = C.CleanValue(C_VoiceChat.GetActiveChannelID())
    if type(channel) ~= "number" or channel <= 0 then return modes.None end
    local provider = C.CleanValue(C_VoiceChat.GetActiveVoiceProviderID())
    if provider == providers.Discord then return modes.Discord end
    if provider == providers.Legacy then return modes.Legacy end
    return modes.None
end

function V:Prepare(mode)
    if mode == nil then return true end
    mode = self:Normalize(mode)
    if mode == nil then return false, G:T("voiceUnavailable") end
    local modes, providers = Enum.LFGEntryVoiceMode, Enum.VoiceProviderID
    if mode == modes.Discord and not self:IsDiscordEnabled() then return false, G:T("voiceUnavailable") end
    local provider = mode == modes.Discord and providers.Discord or mode == modes.Legacy and providers.Legacy
    if not provider then return true end
    local read, previous = pcall(GetCVar, "voiceProvider")
    previous = C.CleanValue(previous)
    if not read or previous == nil then return false, G:T("voiceSwitchFailed") end
    if tonumber(previous) == provider then return true end
    local set, accepted = pcall(SetCVar, "voiceProvider", provider)
    if not set or C.CleanValue(accepted) == false then
        pcall(SetCVar, "voiceProvider", previous)
        return false, G:T("voiceSwitchFailed")
    end
    return true, previous
end

function V:Restore(previous)
    if previous ~= nil then pcall(SetCVar, "voiceProvider", previous) end
end
