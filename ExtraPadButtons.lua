local addonName, ns = ...

local DEFAULT_KEYS = { "NUMPAD7", "NUMPAD1", "NUMPAD9", "NUMPAD3" }
local POSITIONS = {
    { x = -175, y = 24 },
    { x = -175, y = -24 },
    { x = 175,  y = 24 },
    { x = 175,  y = -24 },
}
local SLOT_SCALE_PERCENT = 90 -- [조정 가능] 기본 크기(42px) 대비 비율 (%) : 예) 85 = 85%, 100 = 100%

local currentPage = 1
local buttons = {}
local keyOwner = CreateFrame("Frame", "zzzExtraPadKeyOwner", UIParent)

local function InitDB()
    if type(zzzMyAddonExtraDB) ~= "table" then zzzMyAddonExtraDB = {} end
    if type(zzzMyAddonExtraDB.keys) ~= "table" then zzzMyAddonExtraDB.keys = {} end
    for s = 1, 4 do
        if not zzzMyAddonExtraDB.keys[s] then zzzMyAddonExtraDB.keys[s] = DEFAULT_KEYS[s] end
    end
    if type(zzzMyAddonExtraDB.pages) ~= "table" then zzzMyAddonExtraDB.pages = {} end
    for p = 1, 4 do
        if type(zzzMyAddonExtraDB.pages[p]) ~= "table" then zzzMyAddonExtraDB.pages[p] = {} end
        for s = 1, 4 do
            if type(zzzMyAddonExtraDB.pages[p][s]) ~= "table" then zzzMyAddonExtraDB.pages[p][s] = {} end
        end
    end
end

local function GetSafeSpellInfo(idOrName)
    if C_Spell and C_Spell.GetSpellInfo then
        local info = C_Spell.GetSpellInfo(idOrName)
        if info then return info.name, info.iconID end
    end
    if GetSpellInfo then
        local name, _, icon = GetSpellInfo(idOrName)
        return name, icon
    end
    return tostring(idOrName), nil
end

local function UpdateCooldown(btn)
    local data = zzzMyAddonExtraDB.pages[currentPage][btn.slotIndex]
    if not data or not data.type or not data.id then btn.cooldown:Hide(); return end

    -- 전투 중 비밀 값(Secret Value) 오류 방지: C_Spell.GetSpellCooldownDuration 지원 시 우선 사용
    if data.type == "spell" and C_Spell and C_Spell.GetSpellCooldownDuration and btn.cooldown.SetCooldownFromDurationObject then
        local durObj = C_Spell.GetSpellCooldownDuration(data.id)
        if durObj then
            btn.cooldown:SetCooldownFromDurationObject(durObj)
            btn.cooldown:Show()
            return
        end
    end

    local start, duration, enable = 0, 0, 0
    if data.type == "spell" then
        if C_Spell and C_Spell.GetSpellCooldown then
            local cd = C_Spell.GetSpellCooldown(data.id)
            if cd then start, duration, enable = cd.startTime, cd.duration, cd.isEnabled and 1 or 0 end
        elseif GetSpellCooldown then
            start, duration, enable = GetSpellCooldown(data.id)
        end
    elseif data.type == "item" then
        local fn = (C_Item and C_Item.GetItemCooldown) or GetItemCooldown
        if fn then start, duration, enable = fn(data.id) end
    end

    -- 비밀 숫자(secret number)인 경우 Tainted 오류 방지를 위해 호출 생략
    if issecretvalue and (issecretvalue(start) or issecretvalue(duration)) then
        return
    end

    if start and duration and duration > 0 and enable == 1 then
        btn.cooldown:SetCooldown(start, duration)
        btn.cooldown:Show()
    else
        btn.cooldown:Hide()
    end
end



local function UpdateButtonUsability(btn)
    local data = zzzMyAddonExtraDB.pages[currentPage][btn.slotIndex]
    if not data or not data.type or not data.id then
        btn.icon:SetVertexColor(1, 1, 1)
        return
    end

    -- 일반 스킬이거나, 매크로일 경우 매크로가 현재 가리키는 주문(GetMacroSpell) 추출
    local spellRef = nil
    if data.type == "spell" then
        spellRef = data.name or data.id
    elseif data.type == "macro" and GetMacroSpell then
        spellRef = GetMacroSpell(data.id)
    end

    if spellRef then
        local inRange = nil
        if C_Spell and C_Spell.IsSpellInRange then
            inRange = C_Spell.IsSpellInRange(spellRef, "target")
        elseif IsSpellInRange then
            local r = IsSpellInRange(spellRef, "target")
            if r == 1 then inRange = true elseif r == 0 then inRange = false end
        end

        local isUsable, notEnoughMana = true, false
        if C_Spell and C_Spell.IsSpellUsable then
            isUsable, notEnoughMana = C_Spell.IsSpellUsable(spellRef)
        elseif IsUsableSpell then
            isUsable, notEnoughMana = IsUsableSpell(spellRef)
        end

        if issecretvalue and (issecretvalue(inRange) or issecretvalue(isUsable)) then
            btn.icon:SetVertexColor(1.0, 1.0, 1.0)
            return
        end


        if inRange == false or not isUsable then
            if notEnoughMana then
                btn.icon:SetVertexColor(0.3, 0.3, 1.0)
            else
                btn.icon:SetVertexColor(1.0, 0.25, 0.25)
            end
        else
            btn.icon:SetVertexColor(1.0, 1.0, 1.0)
        end
    else
        btn.icon:SetVertexColor(1.0, 1.0, 1.0)
    end
end



-- 화면 아이콘, 매크로 이름, 쿨다운, 색상만 갱신 (전투 중에도 안전하게 100% 작동)
local function UpdateButtonVisuals(btn)
    InitDB()
    local data = zzzMyAddonExtraDB.pages[currentPage][btn.slotIndex]
    if btn.macroName then btn.macroName:SetText("") end

    if data and data.type and data.id then
        if data.type == "spell" then
            local _, icon = GetSafeSpellInfo(data.id)
            btn.icon:SetTexture(icon)
        elseif data.type == "macro" then
            local mName, tex = GetMacroInfo(data.id)
            btn.icon:SetTexture(tex)
            if btn.macroName then btn.macroName:SetText(mName or "") end
        elseif data.type == "item" then
            local tex = (C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(data.id)) or (GetItemIcon and GetItemIcon(data.id))
            btn.icon:SetTexture(tex)
        end
    else
        btn.icon:SetTexture(nil)
    end
    UpdateCooldown(btn)
    UpdateButtonUsability(btn)
end

-- 비전투 시점에 1~4페이지 모든 스킬을 버튼 보안 속성에 미리 세팅
local function ApplyButton(btn)
    UpdateButtonVisuals(btn)
    if InCombatLockdown() then return end

    InitDB()
    local slot = btn.slotIndex
    for p = 1, 4 do
        local data = zzzMyAddonExtraDB.pages[p][slot]
        btn:SetAttribute("type-p" .. p, nil)
        btn:SetAttribute("spell-p" .. p, nil)
        btn:SetAttribute("macro-p" .. p, nil)
        btn:SetAttribute("item-p" .. p, nil)

        if data and data.type and data.id then
            btn:SetAttribute("type-p" .. p, data.type)
            if data.type == "spell" then
                local name = data.name or GetSafeSpellInfo(data.id)
                btn:SetAttribute("spell-p" .. p, name or data.id)
            elseif data.type == "macro" then
                btn:SetAttribute("macro-p" .. p, data.id)
            elseif data.type == "item" then
                btn:SetAttribute("item-p" .. p, "item:" .. data.id)
            end
        end
    end

    -- 현재 페이지 속성 즉시 동기화
    local curData = zzzMyAddonExtraDB.pages[currentPage][slot]
    btn:SetAttribute("type", curData and curData.type or nil)
    btn:SetAttribute("spell", (curData and curData.type == "spell") and (curData.name or GetSafeSpellInfo(curData.id) or curData.id) or nil)
    btn:SetAttribute("macro", (curData and curData.type == "macro") and curData.id or nil)
    btn:SetAttribute("item", (curData and curData.type == "item") and ("item:" .. curData.id) or nil)
end


local function HandleReceiveDrag(btn)
    if InCombatLockdown() then return end
    local cType, id1, id2, id3, id4 = GetCursorInfo()
    if not cType then return end

    InitDB()
    local data = zzzMyAddonExtraDB.pages[currentPage][btn.slotIndex]
    if cType == "spell" then
        local spellID = id3 or id4
        local spellName = GetSafeSpellInfo(spellID)
        data.type, data.id, data.name = "spell", spellID, spellName
    elseif cType == "macro" or cType == "item" then
        data.type, data.id, data.name = cType, id1, nil
    else
        return
    end
    ClearCursor()
    -- [핵심 수정] 등록 직후 클릭 이벤트가 겹쳐 스킬이 바로 시전되지 않도록 0.05초 뒤에 속성 적용
    btn:SetAttribute("type", nil)
    C_Timer.After(0.05, function()
        if not InCombatLockdown() then
            ApplyButton(btn)
        end
    end)
end

local function ApplyKeyBindings()
    if InCombatLockdown() then return end
    ClearOverrideBindings(keyOwner)
    if not (ns.IsGamepadActive and ns.IsGamepadActive()) then return end

    local mods = { "", "SHIFT-", "CTRL-", "CTRL-SHIFT-", "SHIFT-CTRL-" }
    for i = 1, 4 do
        local key = zzzMyAddonExtraDB.keys[i]
        if key and key ~= "" and buttons[i] then
            for _, mod in ipairs(mods) do
                SetOverrideBindingClick(keyOwner, true, mod .. key, buttons[i]:GetName(), "LeftButton")
            end
        end
    end
end


local container = CreateFrame("Frame", "zzzExtraPadContainer", UIParent)
container:SetAllPoints(UIParent)
container:SetFrameStrata("LOW")

local function CreateExtraSlot(index)
    local pos = POSITIONS[index]
    local btn = CreateFrame("Button", "zzzExtraPadButton" .. index, container, "SecureActionButtonTemplate,SecureHandlerStateTemplate,BackdropTemplate")
    local scale = (SLOT_SCALE_PERCENT or 100) / 100
    btn:SetSize(42, 42)
    btn:SetScale(scale)
    btn:SetPoint("BOTTOM", UIParent, "BOTTOM", pos.x / scale, (135 + pos.y) / scale)
    btn:EnableMouse(true)
    btn:RegisterForClicks("AnyDown", "AnyUp")
    btn:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1.5 })
    btn:SetBackdropColor(0.05, 0.05, 0.05, 0.75)
    btn:SetBackdropBorderColor(0.45, 0.45, 0.45, 0.9)

    btn.icon = btn:CreateTexture(nil, "ARTWORK")
    btn.icon:SetPoint("TOPLEFT", 2, -2); btn.icon:SetPoint("BOTTOMRIGHT", -2, 2); btn.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)
    btn.cooldown = CreateFrame("Cooldown", nil, btn, "CooldownFrameTemplate")
    btn.cooldown:SetAllPoints(btn.icon)
    btn.flash = btn:CreateTexture(nil, "OVERLAY")
    btn.flash:SetAllPoints(btn.icon); btn.flash:SetColorTexture(1, 1, 1, 0.65); btn.flash:Hide()
    btn.macroName = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmallOutline")
    btn.macroName:SetPoint("BOTTOMLEFT", 2, 2)
    btn.macroName:SetPoint("BOTTOMRIGHT", -2, 2)
    btn.macroName:SetJustifyH("CENTER")
    btn.macroName:SetWordWrap(false)
    btn.slotIndex = index

    -- 전투 중에도 LT(Shift) / RT(Ctrl) 조합에 따라 실제 발동 스킬이 즉시 전환되는 보안 핸들러
    btn:SetAttribute("_onstate-page", [[
        local p = newstate
        local t = self:GetAttribute("type-" .. p)
        self:SetAttribute("type", t)
        self:SetAttribute("spell", self:GetAttribute("spell-" .. p))
        self:SetAttribute("macro", self:GetAttribute("macro-" .. p))
        self:SetAttribute("item", self:GetAttribute("item-" .. p))
    ]])
    RegisterStateDriver(btn, "page", "[mod:shift,mod:ctrl] p4; [mod:shift] p2; [mod:ctrl] p3; p1")


    -- [핵심 수정] 홀짝 카운터 제거: 버튼을 누르는 순간(down)마다 100% 즉시 실행
    SecureHandlerWrapScript(btn, "OnClick", btn, [[
        if not down then return false end
    ]])




    btn:SetScript("PreClick", function(self, _, down)
        if GetCursorInfo() then HandleReceiveDrag(self) return end
        if down then
            self.flash:Show()
            C_Timer.After(0.15, function() self.flash:Hide() end)
            C_Timer.After(0.2, function()
                if not InCombatLockdown() then
                    self:SetAttribute("pressCount", 0)
                end
            end)
        end
    end)


    btn:HookScript("OnMouseUp", function(self, mb)
        if mb == "RightButton" and IsShiftKeyDown() and not InCombatLockdown() then
            zzzMyAddonExtraDB.pages[currentPage][index] = {}; ApplyButton(self)
        end
    end)
    return btn
end

local hoveredSlot = nil
local function ShowSlotTooltip(btn)
    InitDB()
    local data = zzzMyAddonExtraDB.pages[currentPage][btn.slotIndex]
    if not data or not data.type or not data.id then
        if GameTooltip:IsOwned(btn) then GameTooltip:Hide() end
        return
    end
    if GameTooltip_SetDefaultAnchor then GameTooltip_SetDefaultAnchor(GameTooltip, btn)
    else GameTooltip:SetOwner(btn, "ANCHOR_NONE"); GameTooltip:SetPoint("BOTTOMRIGHT", UIParent, "BOTTOMRIGHT", -13, 130) end

    if data.type == "spell" then
        if GameTooltip.SetSpellByID then GameTooltip:SetSpellByID(data.id)
        else GameTooltip:SetText(data.name or GetSafeSpellInfo(data.id) or tostring(data.id), 1, 1, 1) end
    elseif data.type == "macro" then
        local mName, _, mBody = GetMacroInfo(data.id)
        if mName then
            GameTooltip:AddLine(mName, 1, 1, 1)
            if mBody and mBody ~= "" then GameTooltip:AddLine(mBody, 0.8, 0.8, 0.8, true) end
        end
    elseif data.type == "item" then
        if GameTooltip.SetItemByID then GameTooltip:SetItemByID(data.id)
        else GameTooltip:SetHyperlink("item:" .. data.id) end
    end
    GameTooltip:Show()
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN"); ev:RegisterEvent("PLAYER_REGEN_ENABLED"); ev:RegisterEvent("SPELL_UPDATE_COOLDOWN")
ev:SetScript("OnEvent", function(_, event)
    if event == "PLAYER_LOGIN" then
        InitDB(); for i = 1, 4 do buttons[i] = CreateExtraSlot(i); ApplyButton(buttons[i]) end; ApplyKeyBindings()
    elseif event == "SPELL_UPDATE_COOLDOWN" then
        for i = 1, 4 do if buttons[i] then UpdateCooldown(buttons[i]) end end
    elseif event == "PLAYER_REGEN_ENABLED" then
        for i = 1, 4 do if buttons[i] then ApplyButton(buttons[i]) end end; ApplyKeyBindings()
    end
end)

ev:SetScript("OnUpdate", function()
    local inCombat = InCombatLockdown()

    -- 1) 비전투 상태일 때만 컨테이너 표시/숨김 제어
    if not inCombat then
        local isAssigning = (GamepadActionBarEditFrame and GamepadActionBarEditFrame:IsVisible())
            or (GamepadActionBarEditFramePageUnitTopCenteredAnchorTopBarActionButton2 and GamepadActionBarEditFramePageUnitTopCenteredAnchorTopBarActionButton2:IsVisible())
            or (QuickKeybindFrame and QuickKeybindFrame:IsVisible())
        local shouldShow = (ns.IsGamepadActive and ns.IsGamepadActive()) and not isAssigning

        if shouldShow and not container:IsShown() then
            container:Show()
        elseif not shouldShow and container:IsShown() then
            container:Hide()
        end
    end

    -- 2) LT / RT / LT+RT 트리거 상태 감지 및 화면 아이콘 실시간 전환 (전투 중에도 즉시 반영)
    local lt = IsShiftKeyDown() or (IsKeyDown and IsKeyDown("PADLTRIGGER"))
    local rt = IsControlKeyDown() or (IsKeyDown and IsKeyDown("PADRTRIGGER"))
    local newPage = (lt and rt and 4) or (lt and 2) or (rt and 3) or 1
    local pageChanged = (newPage ~= currentPage)
    if pageChanged then
        currentPage = newPage
        for i = 1, 4 do if buttons[i] then UpdateButtonVisuals(buttons[i]) end end
    end

    -- 3) 마우스 오버 툴팁은 비전투 상태에서만 안전하게 표시 (전투 중 Taint 오류 방지)
    if not inCombat then
        local currentHover = nil
        if container:IsShown() then
            for i = 1, 4 do
                if buttons[i] and buttons[i]:IsMouseOver() then currentHover = buttons[i]; break end
            end
        end
        if currentHover ~= hoveredSlot or (currentHover and pageChanged) then
            hoveredSlot = currentHover
            if hoveredSlot then ShowSlotTooltip(hoveredSlot) else GameTooltip:Hide() end
        end
    end

    -- 4) 사용 가능 여부(붉은색/파란색) 표시 (텍스처 색상 변경은 전투 중에도 안전)
    if container:IsShown() then
        for i = 1, 4 do if buttons[i] then UpdateButtonUsability(buttons[i]) end end
    end
end)

