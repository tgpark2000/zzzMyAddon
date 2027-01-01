local addonName = ...
local ns = zzzMyAddonNS

local function PrintLocal(msg)
    if ns then
        ns.Print("|cffffd100[QuickMail]|r " .. msg)
    else
        DEFAULT_CHAT_FRAME:AddMessage("|cffffd100[QuickMail]|r " .. msg)
    end
end

local function GetFactionList()
    local faction = UnitFactionGroup("player") or "Neutral"
    zzzMyAddonDB = zzzMyAddonDB or {}
    zzzMyAddonDB.QuickMailByFaction = zzzMyAddonDB.QuickMailByFaction or {}
    if type(zzzMyAddonDB.QuickMail) == "table" and #zzzMyAddonDB.QuickMail > 0 then
        zzzMyAddonDB.QuickMailByFaction[faction] = zzzMyAddonDB.QuickMail
        zzzMyAddonDB.QuickMail = nil
    end
    zzzMyAddonDB.QuickMailByFaction[faction] = zzzMyAddonDB.QuickMailByFaction[faction] or {}
    return zzzMyAddonDB.QuickMailByFaction[faction]
end

local autoReg = CreateFrame("Frame")
autoReg:RegisterEvent("PLAYER_LOGIN")
autoReg:SetScript("OnEvent", function()
    local me = GetUnitName("player", false)
    if not me or me == "" then return end
    local list = GetFactionList()
    for _, v in ipairs(list) do if v == me then return end end
    table.insert(list, me)
end)

SLASH_ZZZMAIL1 = "/우편"
SlashCmdList["ZZZMAIL"] = function(raw)
    if ns.IsCombatBlocked and ns.IsCombatBlocked() then return end
    local list = GetFactionList()
    local cmd, val = strtrim(raw or ""):match("^(%S+)%s*(.-)$")
    if cmd == "등록" and val ~= "" then
        for _, v in ipairs(list) do if v == val then PrintLocal("이미 등록됨: " .. val); return end end
        table.insert(list, val)
        PrintLocal("등록됨: " .. val)
    elseif cmd == "삭제" and val ~= "" then
        for i = #list, 1, -1 do
            if list[i] == val or i == tonumber(val) then PrintLocal("삭제됨: " .. table.remove(list, i)) end
        end
    else
        PrintLocal("현재 진영 우편 목록 (/우편 등록 이름 성 | /우편 삭제 이름(번호))")
        for i, v in ipairs(list) do PrintLocal(i .. ". " .. v) end
    end
end

local mailPanel = CreateFrame("Frame", "zzzQuickMailFrame", UIParent)
mailPanel:SetPoint("TOPLEFT", MailFrame, "TOPRIGHT", 6, -28)
mailPanel:SetFrameStrata("HIGH")
mailPanel:Hide()
local btnPool = {}

local function RefreshMailButtons()
    if InCombatLockdown() or not (SendMailFrame and SendMailFrame:IsShown()) then
        mailPanel:Hide()
        return
    end

    local me = GetUnitName("player", false)
    local targets = {}
    for _, name in ipairs(GetFactionList()) do
        if name ~= me then table.insert(targets, name) end
    end
    if #targets == 0 then
        mailPanel:Hide()
        return
    end

    mailPanel:SetSize(130, #targets * 26 + 8)
    for idx, fullName in ipairs(targets) do
        local b = btnPool[idx]
        if not b then
            b = CreateFrame("Button", nil, mailPanel, "UIPanelButtonTemplate")
            b:SetSize(122, 24)
            b:SetPoint("TOP", 0, -(idx - 1) * 26 - 4)
            btnPool[idx] = b
        end
        b:SetText(fullName)
        b:SetScript("OnClick", function()
            SendMailNameEditBox:SetText(fullName)
            SendMailSubjectEditBox:SetFocus()
        end)
        b:Show()
    end
    for i = #targets + 1, #btnPool do btnPool[i]:Hide() end
    mailPanel:Show()
end

SendMailFrame:HookScript("OnShow", RefreshMailButtons)
SendMailFrame:HookScript("OnHide", function() mailPanel:Hide() end)
