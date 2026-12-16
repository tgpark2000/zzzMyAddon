local addonName = ...
local ns = zzzMyAddonNS
local angleurSyncFrame = CreateFrame("Frame")
angleurSyncFrame:RegisterEvent("PLAYER_ENTERING_WORLD")
angleurSyncFrame:RegisterEvent("PLAYER_LOGOUT")

local function DeepCopy(orig)
    if type(orig) ~= "table" then return orig end
    local copy = {}
    for k, v in pairs(orig) do
        copy[DeepCopy(k)] = DeepCopy(v)
    end
    return copy
end

local function OverwriteTable(target, source)
    if type(target) ~= "table" or type(source) ~= "table" then return end
    for k in pairs(target) do target[k] = nil end
    for k, v in pairs(source) do
        target[DeepCopy(k)] = DeepCopy(v)
    end
end

local isAngleurRestored = false

angleurSyncFrame:SetScript("OnEvent", function(self, event)
    if not AngleurConfig then return end

    if event == "PLAYER_ENTERING_WORLD" and not isAngleurRestored then
        isAngleurRestored = true
        if zzzMyAddon_AngleurCharBackup then
            if zzzMyAddon_AngleurCharBackup.Config and AngleurConfig then
                OverwriteTable(AngleurConfig, zzzMyAddon_AngleurCharBackup.Config)
            end
            if zzzMyAddon_AngleurCharBackup.TinyOptions and Angleur_TinyOptions then
                OverwriteTable(Angleur_TinyOptions, zzzMyAddon_AngleurCharBackup.TinyOptions)
            end
            if type(Angleur_LoadSettings) == "function" then
                pcall(Angleur_LoadSettings)
            end
        end
    elseif event == "PLAYER_LOGOUT" then
        zzzMyAddon_AngleurCharBackup = {
            Config = AngleurConfig and DeepCopy(AngleurConfig) or nil,
            TinyOptions = Angleur_TinyOptions and DeepCopy(Angleur_TinyOptions) or nil,
        }
    end
end)
