local addonName, ns = ...
local function IsSecret(val)
    return issecretvalue and issecretvalue(val)
end

-- ==========================================
-- 1. 입력 범례 위치 고정 (채팅창 위)
-- ==========================================
local isMovingLegend = false
local function FixLegendPosition()
    if isMovingLegend or InCombatLockdown() then return end
    if GamepadPersistentInputLegend then
        isMovingLegend = true
        GamepadPersistentInputLegend:ClearAllPoints()
        GamepadPersistentInputLegend:SetPoint("BOTTOMLEFT", UIParent, "BOTTOMLEFT", 35, 380)
        isMovingLegend = false
    end
end

-- ==========================================
-- 2. 유닛 프레임 헬퍼 (바/이름배경 탐색, 눈금선, 체력 색상, 직업 색상)
-- ==========================================
local function GetUnitHealthBar(unit)
    if unit == "player" then
        if PlayerFrame and PlayerFrame.PlayerFrameContent
           and PlayerFrame.PlayerFrameContent.PlayerFrameContentMain
           and PlayerFrame.PlayerFrameContent.PlayerFrameContentMain.HealthBarsContainer then
            return PlayerFrame.PlayerFrameContent.PlayerFrameContentMain.HealthBarsContainer.HealthBar
        end
        return PlayerFrameHealthBar
    elseif unit == "target" then
        if TargetFrame and TargetFrame.TargetFrameContent
           and TargetFrame.TargetFrameContent.TargetFrameContentMain
           and TargetFrame.TargetFrameContent.TargetFrameContentMain.HealthBarsContainer then
            return TargetFrame.TargetFrameContent.TargetFrameContentMain.HealthBarsContainer.HealthBar
        end
        return TargetFrameHealthBar
    elseif unit == "focus" then
        if FocusFrame and FocusFrame.TargetFrameContent
           and FocusFrame.TargetFrameContent.TargetFrameContentMain
           and FocusFrame.TargetFrameContent.TargetFrameContentMain.HealthBarsContainer then
            return FocusFrame.TargetFrameContent.TargetFrameContentMain.HealthBarsContainer.HealthBar
        end
        return FocusFrameHealthBar
    end
end

local function GetUnitManaBar(unit)
    if unit == "player" then
        if PlayerFrame and PlayerFrame.PlayerFrameContent
           and PlayerFrame.PlayerFrameContent.PlayerFrameContentMain
           and PlayerFrame.PlayerFrameContent.PlayerFrameContentMain.ManaBarArea then
            return PlayerFrame.PlayerFrameContent.PlayerFrameContentMain.ManaBarArea.ManaBar
        end
        return PlayerFrameManaBar
    elseif unit == "target" then
        if TargetFrame and TargetFrame.TargetFrameContent
           and TargetFrame.TargetFrameContent.TargetFrameContentMain
           and TargetFrame.TargetFrameContent.TargetFrameContentMain.ManaBarArea then
            return TargetFrame.TargetFrameContent.TargetFrameContentMain.ManaBarArea.ManaBar
        end
        return TargetFrameManaBar
    elseif unit == "focus" then
        if FocusFrame and FocusFrame.TargetFrameContent
           and FocusFrame.TargetFrameContent.TargetFrameContentMain
           and FocusFrame.TargetFrameContent.TargetFrameContentMain.ManaBarArea then
            return FocusFrame.TargetFrameContent.TargetFrameContentMain.ManaBarArea.ManaBar
        end
        return FocusFrameManaBar
    end
end


local function GetUnitNameBackground(unit)
    if unit == "target" then
        if TargetFrame and TargetFrame.TargetFrameContent
           and TargetFrame.TargetFrameContent.TargetFrameContentMain
           and TargetFrame.TargetFrameContent.TargetFrameContentMain.ReputationColor then
            return TargetFrame.TargetFrameContent.TargetFrameContentMain.ReputationColor
        end
        return TargetFrameNameBackground
    elseif unit == "focus" then
        if FocusFrame and FocusFrame.TargetFrameContent
           and FocusFrame.TargetFrameContent.TargetFrameContentMain
           and FocusFrame.TargetFrameContent.TargetFrameContentMain.ReputationColor then
            return FocusFrame.TargetFrameContent.TargetFrameContentMain.ReputationColor
        end
        return FocusFrameNameBackground
    end
end

local function GetUnitManaBar(unit)
    if unit == "player" then
        if PlayerFrame and PlayerFrame.PlayerFrameContent
           and PlayerFrame.PlayerFrameContent.PlayerFrameContentMain
           and PlayerFrame.PlayerFrameContent.PlayerFrameContentMain.ManaBarArea then
            return PlayerFrame.PlayerFrameContent.PlayerFrameContentMain.ManaBarArea.ManaBar
        end
        return PlayerFrameManaBar
    elseif unit == "target" then
        if TargetFrame and TargetFrame.TargetFrameContent
           and TargetFrame.TargetFrameContent.TargetFrameContentMain
           and TargetFrame.TargetFrameContent.TargetFrameContentMain.ManaBarArea then
            return TargetFrame.TargetFrameContent.TargetFrameContentMain.ManaBarArea.ManaBar
        end
        return TargetFrameManaBar
    elseif unit == "focus" then
        if FocusFrame and FocusFrame.TargetFrameContent
           and FocusFrame.TargetFrameContent.TargetFrameContentMain
           and FocusFrame.TargetFrameContent.TargetFrameContentMain.ManaBarArea then
            return FocusFrame.TargetFrameContent.TargetFrameContentMain.ManaBarArea.ManaBar
        end
        return FocusFrameManaBar
    end
end

local manaBarBgPool = {}
local function EnsureManaBarBackground(unit)
    local hp = GetUnitHealthBar(unit)
    if not hp then return end

    local bg = manaBarBgPool[unit]
    if not bg then
        -- 마나바(StatusBar)보다는 아래, 프레임 반투명 배경보다는 위에 오도록 BACKGROUND 레이어 사용
        bg = hp:GetParent():CreateTexture(nil, "BACKGROUND", nil, 1)
        bg:SetPoint("TOPLEFT", hp, "BOTTOMLEFT", 3, 0)
        bg:SetPoint("TOPRIGHT", hp, "BOTTOMRIGHT", -2, 0)
        bg:SetHeight(8)
        manaBarBgPool[unit] = bg
    end
    bg:SetColorTexture(0.02, 0.02, 0.02, 0.50)
    bg:Show()
end


-- 2-1. 플레이어 최대 기력/분노/마나 눈금선
local playerPowerTicks = {}
local lastPlayerPowerKey = ""

local function UpdatePlayerPowerTicks()
    local powerType = UnitPowerType("player")
    if powerType ~= 0 and powerType ~= 1 and powerType ~= 3 then return end -- 0: 마나, 1: 분노, 3: 기력

    local bar
    if PlayerFrame and PlayerFrame.PlayerFrameContent
       and PlayerFrame.PlayerFrameContent.PlayerFrameContentMain
       and PlayerFrame.PlayerFrameContent.PlayerFrameContentMain.ManaBarArea then
        bar = PlayerFrame.PlayerFrameContent.PlayerFrameContentMain.ManaBarArea.ManaBar
    else
        bar = PlayerFrameManaBar
    end
    if not bar then return end

    local maxPower = UnitPowerMax("player", powerType)
    local key = powerType .. "_" .. maxPower
    if maxPower <= 0 or lastPlayerPowerKey == key then return end
    lastPlayerPowerKey = key

    local width = bar:GetWidth()
    local height = bar:GetHeight()
    if IsSecret(width) or width <= 0 then width = 124 end
    if IsSecret(height) or height <= 0 then height = 10 end

    for _, t in ipairs(playerPowerTicks) do
        t:Hide()
    end

    local index = 1
    local step = (powerType == 0) and (maxPower * 0.2) or 20
    for val = step, maxPower - 1, step do
        local tick = playerPowerTicks[index]
        if not tick then
            tick = bar:CreateTexture(nil, "OVERLAY", nil, 7)
            tick:SetColorTexture(0, 0, 0, 0.9)
            playerPowerTicks[index] = tick
        end

        local ratio = val / maxPower
        local xOffset = (ratio - 0.5) * width -- 바 정중앙(CENTER) 기준 상대 좌표

        tick:ClearAllPoints()
        if PixelUtil and PixelUtil.SetSize and PixelUtil.SetPoint then
            PixelUtil.SetSize(tick, 1.5, height * 0.45)
            PixelUtil.SetPoint(tick, "CENTER", bar, "CENTER", xOffset, 0)
        else
            tick:SetSize(2, math.floor(height * 0.45 + 0.5))
            tick:SetPoint("CENTER", bar, "CENTER", math.floor(xOffset + 0.5), 0)
        end
        tick:Show()

        index = index + 1
    end
end

-- 2-2. 대상(target) 및 주시 대상(focus) 생명력 10% 단위 눈금선 (회색, 사망 시 숨김)
local unitHealthTicks = { target = {}, focus = {} }
local lastUnitBarSize = { target = "", focus = "" }

local function UpdateUnitHealthTicks(unit)
    local bar = GetUnitHealthBar(unit)
    if not bar then return end

    local ticks = unitHealthTicks[unit]

    -- 대상이 없거나 죽음/유령 상태이면 눈금 숨김
    if not UnitExists(unit) or UnitIsDeadOrGhost(unit) then
        for _, t in ipairs(ticks) do
            t:Hide()
        end
        return
    end

    local width = bar:GetWidth()
    local height = bar:GetHeight()
    if IsSecret(width) or IsSecret(height) then
        local cachedW, cachedH = lastUnitBarSize[unit]:match("^([%d%.]+)_([%d%.]+)$")
        width = tonumber(cachedW) or 126
        height = tonumber(cachedH) or 20
    else
        if width <= 0 then width = 119 end
        if height <= 0 then height = 12 end
    end


    local sizeKey = string.format("%.1f_%.1f", width, height)
    if lastUnitBarSize[unit] == sizeKey then
        for _, t in ipairs(ticks) do
            t:Show()
        end
        return
    end
    lastUnitBarSize[unit] = sizeKey

    for _, t in ipairs(ticks) do
        t:Hide()
    end

    local index = 1
    for pct = 10, 90, 10 do
        local tick = ticks[index]
        if not tick then
            tick = bar:CreateTexture(nil, "OVERLAY", nil, 7)
            ticks[index] = tick
        end
        tick:SetColorTexture(0.65, 0.65, 0.65, 0.9)

        local xOffset = (pct / 100) * width
        local tickHeight = (pct == 50 or pct == 20) and (height * 0.7) or (height * 0.4)
        tick:ClearAllPoints()
        tick:SetSize(1.2, tickHeight)
        tick:SetPoint("LEFT", bar, "LEFT", xOffset, 0)
        tick:Show()
        index = index + 1
    end
end


-- 2-3. 이름 배경 직업 색상 적용 (target, focus 보안 프레임 무접촉 버전)
local playerBgPool = {}
local function UpdateNameBackgroundColor(targetId)
    local hp = UnitExists(targetId) and GetUnitHealthBar(targetId)
    if not hp then return end
    local bgLayer = playerBgPool[targetId] or hp:GetParent():CreateTexture(nil, "ARTWORK", nil, 1)
    playerBgPool[targetId] = bgLayer
    bgLayer:SetColorTexture(1, 1, 1, 0.85)
    bgLayer:SetPoint("TOPLEFT", hp, 3, 15)
    bgLayer:SetPoint("BOTTOMRIGHT", hp, "TOPRIGHT", -3, 0)
    if UnitIsPlayer(targetId) then
        local _, job = UnitClass(targetId); local rgb = job and RAID_CLASS_COLORS[job]
        if rgb then
            local dim = 0.50 -- 숫자를 낮출수록 어두워짐 (0.45 ~ 0.65 권장)
            bgLayer:SetVertexColor(rgb.r * dim, rgb.g * dim, rgb.b * dim, 0.85)
            bgLayer:Show()
            return
        end
    end
    bgLayer:Hide()
end



-- 2-4. HP 바 어두운 배경 + 구간별 고대비 색상 변경
local healthBarBgPool = {}
local function EnsureHealthBarBackground(unit, bar)
    if not bar then return end
    local bg = healthBarBgPool[unit]
    if not bg then
        bg = bar:CreateTexture(nil, "BACKGROUND", nil, -8)
        bg:SetPoint("TOPLEFT", bar, "TOPLEFT", 3, -3)
        bg:SetPoint("BOTTOMRIGHT", bar, "BOTTOMRIGHT", -3, 3)
        healthBarBgPool[unit] = bg
    end
    bg:SetColorTexture(0.02, 0.02, 0.02, 0.50) -- 바닥색이 비치지 않도록 완전 불투명한 짙은 검정
    bg:Show()
end

local healthColorCurve = nil

local function GetHealthColorCurve()
    if not healthColorCurve and C_CurveUtil and C_CurveUtil.CreateColorCurve then
        local curve = C_CurveUtil.CreateColorCurve()
        curve:SetType(Enum.LuaCurveType.Step)
        curve:AddPoint(0.00, CreateColor(1.00, 0.08, 0.12, 1.0)) -- 0% ~ 20%: 순수 고채도 빨강 (갈색기 제거)
        curve:AddPoint(0.20, CreateColor(1.00, 0.42, 0.00, 1.0)) -- 20% ~ 40%: 진한 네온 오렌지 (황토색 바닥과 분리)
        curve:AddPoint(0.40, CreateColor(1.00, 0.95, 0.00, 1.0)) -- 40% ~ 60%: 순수 레몬 노랑
        curve:AddPoint(0.60, CreateColor(0.45, 1.00, 0.05, 1.0)) -- 60% ~ 80%: 밝은 형광 연두
        curve:AddPoint(0.80, CreateColor(0.05, 1.00, 0.15, 1.0)) -- 80% ~ 100%: 밝은 형광 초록
        healthColorCurve = curve
    end
    return healthColorCurve
end


local hookedHealthBars = {}
local ApplyCurveColorToBar

local function bindTexColor(unit, bar, tex)
    if not tex or tex._guard then return end
    tex._guard = true
    hooksecurefunc(tex, "SetVertexColor", function(t)
        if not t._lock then
            t._lock = true
            ApplyCurveColorToBar(unit, bar)
            t._lock = nil
        end
    end)
end

ApplyCurveColorToBar = function(unit, bar)
    if not (unit and bar and UnitExists(unit)) then return end
    local curve = GetHealthColorCurve()
    local c = curve and UnitHealthPercent and UnitHealthPercent(unit, true, curve)
    local t = c and bar:GetStatusBarTexture()
    if t then
        bindTexColor(unit, bar, t)
        t._lock = true
        t:SetDesaturated(true)
        t:SetVertexColor(c:GetRGBA())
        t._lock = nil
    end
end

local function HideDamageOverlay(b)
    for _, key in ipairs({"AnimatedHealthLoss", "TempMaxHealthLoss", "MyHealPredictionBar"}) do
        local sub = b[key]
        if sub then sub:SetAlpha(0) end
    end
end

local function UpdateUnitHealthColor(unit)
    local bar = GetUnitHealthBar(unit)
    if not bar then return end
    EnsureHealthBarBackground(unit, bar)
    if unit == "player" then HideDamageOverlay(bar) end

    if not hookedHealthBars[bar] then
        hookedHealthBars[bar] = true
        bar:HookScript("OnValueChanged", function(self)
            ApplyCurveColorToBar(unit, self)
        end)
    end

    ApplyCurveColorToBar(unit, bar)
end

-- ==========================================
-- 3. 패드/키보드 모드 전환 및 팝업 등록
-- ==========================================
local function ApplyPadSetting(enable, doReload)
    local fullName = GetUnitName("player", false)
    if zzzMyAddonDB and fullName then
        zzzMyAddonDB[fullName] = enable
    end

    if Settings and Settings.GetSetting then
        local s = Settings.GetSetting("GAMEPAD_INTERFACE_TOGGLE")
        if s then
            if s:GetValue() ~= enable then
                s:SetValue(enable)
                if doReload then
                    ReloadUI()
                end
            else
                local modeText = enable and "패드 모드(true/on)" or "키보드 모드(false/off)"
                ns.Print("[" .. fullName .. "] 캐릭터 설정이 이미 " .. modeText .. "입니다.")
            end
        end
    end
end

function pad(msg)
    if ns.IsCombatBlocked and ns.IsCombatBlocked() then return end
    msg = strtrim(string.lower(msg or ""))

    if msg == "true" or msg == "on" or msg == "1" or msg == "켜기" then
        ApplyPadSetting(true, true)
    elseif msg == "false" or msg == "off" or msg == "0" or msg == "끄기" then
        ApplyPadSetting(false, true)
    elseif msg == "" then
        if Settings and Settings.GetSetting then
            local s = Settings.GetSetting("GAMEPAD_INTERFACE_TOGGLE")
            if s then
                local nextVal = not s:GetValue()
                ApplyPadSetting(nextVal, true)
            end
        end
    else
        print("|cffffcc00[zzzMyAddon]|r 사용법: /pad (모드 전환) 또는 /pad true(on) / /pad false(off)")
    end
end

SLASH_MYGAMEPADTOGGLE1 = "/pad"
SLASH_MYGAMEPADTOGGLE2 = "/패드"
SlashCmdList["MYGAMEPADTOGGLE"] = pad

local OKAY_KEY_1 = "NUMPAD1"
local OKAY_KEY_2 = "NUMPAD7"
local CANCEL_KEY_1 = "NUMPAD3"
local CANCEL_KEY_2 = "NUMPAD9"

local popBox
local function ShowPadPopup(mode)
    if not popBox then
        popBox = CreateFrame("Frame", nil, UIParent)
        popBox:SetSize(320, 120)
        popBox:SetPoint("CENTER", UIParent, "CENTER", 0, 150)
        popBox:SetFrameStrata("DIALOG")

        local bg = popBox:CreateTexture(nil, "BACKGROUND")
        bg:SetAllPoints(popBox)
        bg:SetColorTexture(0.05, 0.05, 0.08, 0.92)

        local txt = popBox:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        txt:SetPoint("TOP", popBox, "TOP", 0, -20)
        txt:SetText("조작 모드 변경을 위해 리로드할까요?\n|cffaaaaaa(백버튼 또는 클릭으로 확인)|r")

        popBox.b1 = CreateFrame("Button", "zzzMyAddonReloadYesBtn", popBox, "UIPanelButtonTemplate, SecureActionButtonTemplate")
        popBox.b1:SetSize(110, 28)
        popBox.b1:SetPoint("BOTTOMLEFT", popBox, "BOTTOMLEFT", 35, 16)
        popBox.b1:SetText("예 (리로드)")
        popBox.b1:RegisterForClicks("AnyUp", "AnyDown")
        popBox.b1:SetAttribute("type", "macro")
        popBox.b1:HookScript("OnClick", function() popBox:Hide() end)

        local b2 = CreateFrame("Button", "zzzMyAddonReloadNoBtn", popBox, "UIPanelButtonTemplate")
        b2:SetSize(110, 28)
        b2:SetPoint("BOTTOMRIGHT", popBox, "BOTTOMRIGHT", -35, 16)
        b2:SetText("나중에")
        b2:SetScript("OnClick", function() popBox:Hide() end)

        popBox:SetScript("OnHide", function(self)
            if not InCombatLockdown() then ClearOverrideBindings(self) end
        end)
    end
    popBox.b1:SetAttribute("macrotext", mode and "/pad true" or "/pad false")
    if not InCombatLockdown() then
        SetOverrideBindingClick(popBox, true, OKAY_KEY_1, "zzzMyAddonReloadYesBtn")
        SetOverrideBindingClick(popBox, true, OKAY_KEY_2, "zzzMyAddonReloadYesBtn")
        SetOverrideBindingClick(popBox, true, CANCEL_KEY_1, "zzzMyAddonReloadNoBtn")
        SetOverrideBindingClick(popBox, true, CANCEL_KEY_2, "zzzMyAddonReloadNoBtn")
    end
    popBox:Show()
end

local reloadPopupFrame = nil
local function ShowCustomReloadPopup(targetMode)
    if not reloadPopupFrame then
        local p = CreateFrame("Frame", "zzzMyAddonReloadPopup", UIParent, "BackdropTemplate")
        p:SetSize(320, 120)
        p:SetPoint("CENTER", UIParent, "CENTER", 0, 120)
        p:SetFrameStrata("DIALOG")
        p:SetBackdrop({ bgFile = "Interface\\DialogFrame\\UI-DialogBox-Background", edgeFile = "Interface\\DialogFrame\\UI-DialogBox-Border", tile = true, tileSize = 32, edgeSize = 32, insets = { left = 8, right = 8, top = 8, bottom = 8 } })
        p.msg = p:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        p.msg:SetPoint("TOP", 0, -22)
        p.msg:SetText("설정된 조작 모드로 전환하려면\nUI 리로드가 필요합니다.")

        local yesBtn = CreateFrame("Button", nil, p, "UIPanelButtonTemplate")
        yesBtn:SetSize(110, 28)
        yesBtn:SetPoint("BOTTOMLEFT", 35, 18)
        yesBtn:SetText("예 (리로드)")
        yesBtn:SetScript("OnClick", function()
            p:Hide()
            if p.targetMode ~= nil then ApplyPadSetting(p.targetMode, true) end
        end)

        local noBtn = CreateFrame("Button", nil, p, "UIPanelButtonTemplate")
        noBtn:SetSize(110, 28)
        noBtn:SetPoint("BOTTOMRIGHT", -35, 18)
        noBtn:SetText("나중에")
        noBtn:SetScript("OnClick", function() p:Hide() end)

        reloadPopupFrame = p
    end
    reloadPopupFrame.targetMode = targetMode
    reloadPopupFrame:Show()
end

StaticPopupDialogs["ZZZMYADDON_NEW_CHAR_PROMPT"] = {
    text = "새로운 캐릭터 [%s]이(가) 발견되었습니다.\n이 캐릭터에 패드 모드를 적용할까요?",
    button1 = "패드 모드 (on)",
    button2 = "키보드 모드 (off)",
    OnAccept = function()
        ApplyPadSetting(true, true)
    end,
    OnCancel = function(_, _, reason)
        if reason == "clicked" then
            ApplyPadSetting(false, true)
        end
    end,
    timeout = 0,
    whileDead = true,
    hideOnEscape = true,
    preferredIndex = 3,
}

-- ==========================================
-- 4. 이벤트 등록
-- ==========================================
local pendingPadPopup = nil
local pendingNewChar = nil
local f = CreateFrame("Frame")
f:RegisterEvent("ADDON_LOADED")
f:RegisterEvent("PLAYER_ENTERING_WORLD")
f:RegisterEvent("PLAYER_REGEN_ENABLED")
local function CheckAndShowPadPrompt()
    local fullName = GetUnitName("player", false)
    if not fullName or not zzzMyAddonDB then return end
    if InCombatLockdown() then
        if zzzMyAddonDB[fullName] == nil then pendingNewChar = fullName; return end
        local wantPad = (zzzMyAddonDB[fullName] == true)
        local opt = Settings and Settings.GetSetting("GAMEPAD_INTERFACE_TOGGLE")
        local curPad = opt and (opt:GetValue() == true or opt:GetValue() == 1)
        if opt and curPad ~= wantPad then pendingPadPopup = wantPad end
        return
    end
    if zzzMyAddonDB[fullName] == nil then StaticPopup_Show("ZZZMYADDON_NEW_CHAR_PROMPT", fullName); return end

    local wantPad = (zzzMyAddonDB[fullName] == true)
    local opt = Settings and Settings.GetSetting("GAMEPAD_INTERFACE_TOGGLE")
    local curPad = opt and (opt:GetValue() == true or opt:GetValue() == 1)
    if opt and curPad ~= wantPad then ShowPadPopup(wantPad) end
end

f:RegisterUnitEvent("UNIT_MAXPOWER", "player")
f:RegisterUnitEvent("UNIT_DISPLAYPOWER", "player")
f:RegisterEvent("PLAYER_TARGET_CHANGED")
f:RegisterEvent("PLAYER_FOCUS_CHANGED")
f:RegisterEvent("UNIT_HEALTH")
f:RegisterEvent("UNIT_MAXHEALTH")
f:RegisterUnitEvent("UNIT_FACTION", "target", "focus")

f:SetScript("OnEvent", function(_, event, arg1)

    if event == "PLAYER_ENTERING_WORLD" then
        C_Timer.After(1.0, function()
            FixLegendPosition()

            UpdatePlayerPowerTicks()
            UpdateUnitHealthTicks("target")
            UpdateUnitHealthTicks("focus")
            UpdateUnitHealthColor("player")
            UpdateNameBackgroundColor("target")
            UpdateUnitHealthColor("target")
            UpdateNameBackgroundColor("focus")
            UpdateUnitHealthColor("focus")
            EnsureManaBarBackground("player")
            EnsureManaBarBackground("target")
            EnsureManaBarBackground("focus")
            CheckAndShowPadPrompt()
        end)
    end

    if event == "PLAYER_REGEN_ENABLED" then
        if pendingNewChar then
            local name = pendingNewChar; pendingNewChar = nil
            StaticPopup_Show("ZZZMYADDON_NEW_CHAR_PROMPT", name)
        elseif pendingPadPopup ~= nil then
            local mode = pendingPadPopup; pendingPadPopup = nil
            ShowPadPopup(mode)
        end
        return
    end
    
    if event == "ADDON_LOADED" and arg1 == addonName then
        zzzMyAddonDB = zzzMyAddonDB or {}
        return
    end

    if event == "UNIT_MAXPOWER" or event == "UNIT_DISPLAYPOWER" then
        UpdatePlayerPowerTicks()
        return
    end

    if event == "PLAYER_TARGET_CHANGED" then
        UpdateUnitHealthTicks("target")
        UpdateNameBackgroundColor("target")
        UpdateUnitHealthColor("target")
        EnsureManaBarBackground("target")
        return
    end

    if event == "PLAYER_FOCUS_CHANGED" then
        UpdateUnitHealthTicks("focus")
        UpdateNameBackgroundColor("focus")
        UpdateUnitHealthColor("focus")
        EnsureManaBarBackground("focus")
        return
    end

    if event == "UNIT_HEALTH" or event == "UNIT_MAXHEALTH" then
        if arg1 == "player" or arg1 == "target" or arg1 == "focus" then
            UpdateUnitHealthColor(arg1)
        end
        return
    end


    if event == "UNIT_FACTION" then
        if arg1 == "target" or arg1 == "focus" then
            UpdateNameBackgroundColor(arg1)
        end
        return
    end

end)

local combatGuard = CreateFrame("Frame")
combatGuard:RegisterEvent("PLAYER_REGEN_DISABLED")
combatGuard:SetScript("OnEvent", function()
    if ChatFrame1EditBox and ChatFrame1EditBox:IsShown() then
        ChatFrame1EditBox:ClearFocus()
    end
end)


-- ==========================================
-- 5. 비행 지도 오픈 시 패드 커서를 현재 위치(녹색 거점)로 이동 (모든 대륙 공통)
-- ==========================================
local swappedData = nil

local function ClearTaxiRouteLines()
    for i = 1, 40 do
        local route = _G["TaxiRoute" .. i]
        if route then route:Hide() end
    end
end

local function RestoreSwappedTaxiButtons()
    if not swappedData then return end
    local bTarget, bCur = swappedData.bTarget, swappedData.bCur

    if bTarget and swappedData.pTarget then
        bTarget:ClearAllPoints()
        bTarget:SetPoint(unpack(swappedData.pTarget))
        bTarget:SetID(swappedData.idTarget)
        bTarget._isFakeCur = nil
        if swappedData.tTarget then bTarget:SetNormalTexture(swappedData.tTarget) end
        if swappedData.enTarget then bTarget:Enable() else bTarget:Disable() end
    end
    if bCur and swappedData.pCur then
        bCur:ClearAllPoints()
        bCur:SetPoint(unpack(swappedData.pCur))
        bCur:SetID(swappedData.idCur)
        if swappedData.tCur then bCur:SetNormalTexture(swappedData.tCur) end
        if swappedData.enCur then bCur:Enable() else bCur:Disable() end
    end
    swappedData = nil
end

local function SwapFirstAndCurrentTaxiNode()
    if not (ns.IsGamepadActive and ns.IsGamepadActive()) or InCombatLockdown() then return end
    if not (TaxiFrame and TaxiFrame:IsShown()) then return end
    if swappedData then return end

    local numNodes = NumTaxiNodes and NumTaxiNodes() or 0
    if numNodes == 0 then return end

    local bFirst = nil
    local bCur = nil
    local curIndex = nil

    -- 1번 인덱스부터 순회하여 패드 커서가 가장 먼저 잡는 '첫 번째 활성 버튼(bFirst)'과 '현재 위치(bCur)' 탐색
    local padFocus, firstEnable, topEnable, maxY = nil, nil, nil, -999999
    local tipOwner = GameTooltip and GameTooltip:IsShown() and GameTooltip:GetOwner()
    for i = 1, numNodes do
        local btn = _G["TaxiButton" .. i]
        if btn and btn:IsShown() then
            if not btn._blockClick then
                btn._blockClick = true
                local oldClick = btn:GetScript("OnClick")
                btn:SetScript("OnClick", function(s, ...)
                    if not s._isFakeCur and oldClick then oldClick(s, ...) end
                end)
            end
            if TaxiNodeGetType(i) == "CURRENT" then bCur, curIndex = btn, i end
            if btn:IsEnabled() then
                if not firstEnable then firstEnable = btn end
                if btn == tipOwner or btn:IsMouseOver() then padFocus = btn end
                local _, _, _, _, y = btn:GetPoint(1)
                if y and y > maxY then maxY, topEnable = y, btn end
            end
        end
    end
    bFirst = padFocus or topEnable or firstEnable

    -- 첫 번째 활성 버튼(bFirst, 예: 스톰윈드)과 현재 위치 버튼(bCur, 예: 사우스쇼어)을 스왑
    if bFirst and bCur and bFirst ~= bCur then
        local pTarget = { bFirst:GetPoint(1) }
        local pCur = { bCur:GetPoint(1) }

        if pTarget[1] and pCur[1] then
            local texTarget = bFirst:GetNormalTexture() and bFirst:GetNormalTexture():GetTexture()
            local texCur = bCur:GetNormalTexture() and bCur:GetNormalTexture():GetTexture()

            swappedData = {
                bTarget = bFirst,
                bCur = bCur,
                pTarget = pTarget,
                pCur = pCur,
                idTarget = bFirst:GetID(),
                idCur = bCur:GetID(),
                tTarget = texTarget,
                tCur = texCur,
                enTarget = bFirst:IsEnabled(),
                enCur = bCur:IsEnabled(),
            }

            -- 1) 위치 및 ID 스왑
            bFirst:ClearAllPoints()
            bFirst:SetPoint(unpack(pCur))
            bFirst:SetID(swappedData.idCur)

            bCur:ClearAllPoints()
            bCur:SetPoint(unpack(pTarget))
            bCur:SetID(swappedData.idTarget)

            -- 2) 아이콘 텍스처 스왑
            bFirst:SetNormalTexture(texCur or "Interface\\TaxiFrame\\UI-Taxi-Icon-Green")
            bCur:SetNormalTexture(texTarget or "Interface\\TaxiFrame\\UI-Taxi-Icon-White")

            -- 3) 경로선 및 기존 툴팁 정리
            ClearTaxiRouteLines()
            if GameTooltip then GameTooltip:Hide() end

            -- 4) 패드 포커스가 다른 곳으로 튀지 않도록 bFirst는 활성 상태 유지(클릭만 차단)
            bFirst._isFakeCur = true
            bFirst:Enable()
            if swappedData.enTarget then bCur:Enable() else bCur:Disable() end

            -- 5) 현재 위치 툴팁 표시
            if TaxiNodeName and curIndex and GameTooltip then
                GameTooltip:SetOwner(bFirst, "ANCHOR_RIGHT")
                GameTooltip:AddLine(TaxiNodeName(curIndex), "", 1.0, 1.0, 1.0)
                GameTooltip:AddLine(TAXINODETYPE_CURRENT or "(현재 위치)", 0.2, 1.0, 0.2)
                GameTooltip:Show()
            end
        end
    end
end

if TaxiFrame then
    TaxiFrame:HookScript("OnShow", function()
        swappedData = nil

        -- X버튼을 0.25초 숨겨서 패드 커서가 지도 내부 첫 번째 활성 버튼(bFirst)으로 내려오게 유도
        local xBtn = TaxiFrame.CloseButton or TaxiCloseButton
        if xBtn and xBtn:IsShown() then
            xBtn:Hide()
            C_Timer.After(0.25, function()
                if TaxiFrame and TaxiFrame:IsShown() then xBtn:Show() end
            end)
        end

        C_Timer.After(0.08, SwapFirstAndCurrentTaxiNode)
    end)

    TaxiFrame:HookScript("OnHide", function()
        RestoreSwappedTaxiButtons()
    end)
end

-- ==========================================
-- 6. 은행 창 오픈 시 패드 커서가 X버튼/검색창을 건너뛰고 정리 버튼으로 이동
-- ==========================================
if BankFrame then
    BankFrame:HookScript("OnShow", function()
        if not (ns.IsGamepadActive and ns.IsGamepadActive()) or InCombatLockdown() then return end

        local xBtn = BankFrame.CloseButton or BankCloseButton
        local searchBox = BankItemSearchBox or (BankFrame and BankFrame.SearchBox)

        local hideX = xBtn and xBtn:IsShown()
        local hideSearch = searchBox and searchBox:IsShown()

        if hideX then xBtn:Hide() end
        if hideSearch then searchBox:Hide() end

        if hideX or hideSearch then
            C_Timer.After(0.25, function()
                if BankFrame and BankFrame:IsShown() then
                    if hideX and xBtn then xBtn:Show() end
                    if hideSearch and searchBox then searchBox:Show() end
                end
            end)
        end
    end)
end

-- ==========================================
-- 7. 퀘스트 창 우측 상단 Spoken 버튼 패드 포커스 차단 (패드 모드 시 숨김)
-- ==========================================
local function HideQuestFrameExtraButtons()
    if not (ns.IsGamepadActive and ns.IsGamepadActive()) or InCombatLockdown() then return end
    if not (QuestFrame and QuestFrame:IsShown()) then return end

    for _, child in ipairs({ QuestFrame:GetChildren() }) do
        if child:IsObjectType("Button") and not child:GetName() then
            child:Hide()
            if not child._zzzHideHooked then
                child._zzzHideHooked = true
                child:HookScript("OnShow", function(self)
                    if ns.IsGamepadActive and ns.IsGamepadActive() and not InCombatLockdown() then
                        self:Hide()
                    end
                end)
            end
        end
    end
end

if QuestFrame then
    QuestFrame:HookScript("OnShow", function()
        C_Timer.After(0.05, HideQuestFrameExtraButtons)
        C_Timer.After(0.2, HideQuestFrameExtraButtons)
    end)
    QuestFrame:HookScript("OnEvent", function()
        C_Timer.After(0.05, HideQuestFrameExtraButtons)
    end)
end
