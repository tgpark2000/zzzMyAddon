local addonName = ...
local ns = zzzMyAddonNS
local DEFAULT_KEYS = { "NUMPAD7", "NUMPAD1", "NUMPAD9", "NUMPAD3" }
ns.DEFAULT_KEYS = DEFAULT_KEYS
local POSITIONS = { { x = -175, y = 24 }, { x = -175, y = -24 }, { x = 175, y = 24 }, { x = 175, y = -24 } }
local SLOT_SCALE_PERCENT = 90
local VALID_PAGES = { 101,102,103,104,105,106,107, 201,202,203,204,205,206,207, 301,302,303,304,305,306,307 }
ns.VALID_PAGES = VALID_PAGES
local currentPage, lockedPage, lockStartTime, buttons = 101, nil, 0, {}
local lastClickedSlot, lastClickedTime = nil, 0
local keyOwner = CreateFrame("Frame", "zzzExtraPadKeyOwner", UIParent)
local function IsSecret(val) return issecretvalue and issecretvalue(val) end
local function GetSpec() return (GetActiveTalentGroup and GetActiveTalentGroup() == 2) and 2 or 1 end
local function GetBar()
    local b = GamepadMainActionBarFramePageUnitLeftCenteredAnchorLeftBarActionButton1
    local act = b and b.action
    if act == 213 then return 2 elseif act == 241 then return 3 end
    return 1
end


local function GetActivePages()
    zzzMyAddonExtraDB = zzzMyAddonExtraDB or {}
    zzzMyAddonExtraDB.specs = zzzMyAddonExtraDB.specs or {}
    local sp = GetSpec()
    zzzMyAddonExtraDB.specs[sp] = zzzMyAddonExtraDB.specs[sp] or {}
    zzzMyAddonExtraDB.specs[sp][currentPage] = zzzMyAddonExtraDB.specs[sp][currentPage] or { {}, {}, {}, {} }
    return zzzMyAddonExtraDB.specs[sp]
end

ns.GetActiveExtraPages = GetActivePages

local function InitDB()
    if type(zzzMyAddonExtraDB) ~= "table" then zzzMyAddonExtraDB = {} end
    if type(zzzMyAddonExtraDB.keys) ~= "table" then zzzMyAddonExtraDB.keys = {} end
    for s = 1, 4 do if not zzzMyAddonExtraDB.keys[s] then zzzMyAddonExtraDB.keys[s] = DEFAULT_KEYS[s] end end
    if type(zzzMyAddonExtraDB.specs) ~= "table" then zzzMyAddonExtraDB.specs = {} end
    for sp = 1, 2 do
        if type(zzzMyAddonExtraDB.specs[sp]) ~= "table" then zzzMyAddonExtraDB.specs[sp] = {} end
        for _, p in ipairs(VALID_PAGES) do
            if type(zzzMyAddonExtraDB.specs[sp][p]) ~= "table" then zzzMyAddonExtraDB.specs[sp][p] = {} end
            for s = 1, 4 do if type(zzzMyAddonExtraDB.specs[sp][p][s]) ~= "table" then zzzMyAddonExtraDB.specs[sp][p][s] = {} end end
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
    local d = GetActivePages()[currentPage][btn.slotIndex]
    if not d or not d.type or not d.id then btn.cooldown:Hide(); return end

    local t, targetId = d.type, d.id
    if t == "macro" then
        local sp = GetMacroSpell and GetMacroSpell(d.id)
        local _, link = GetMacroItem and GetMacroItem(d.id)
        if sp then t, targetId = "spell", sp
        elseif link then t, targetId = "item", link
        else btn.cooldown:Hide(); return end
    end

    if t == "spell" and C_Spell and C_Spell.GetSpellCooldownDuration and btn.cooldown.SetCooldownFromDurationObject then
        local obj = C_Spell.GetSpellCooldownDuration(targetId)
        if obj then btn.cooldown:SetCooldownFromDurationObject(obj); btn.cooldown:Show(); return end
    end

    local s, dur, en = 0, 0, 0
    if t == "spell" then
        local info = C_Spell and C_Spell.GetSpellCooldown and C_Spell.GetSpellCooldown(targetId)
        if info then
            s, dur, en = info.startTime, info.duration, info.isEnabled
        elseif GetSpellCooldown then
            s, dur, en = GetSpellCooldown(targetId)
        end
    elseif t == "item" then
        local fn = (C_Item and C_Item.GetItemCooldown) or GetItemCooldown
        if fn then s, dur, en = fn(targetId) end
    end

    if IsSecret(s) or IsSecret(dur) or IsSecret(en) then return end
    local enabled = (en == 1 or en == true)
    if s and dur and dur > 0 and enabled then
        btn.cooldown:SetCooldown(s, dur)
        btn.cooldown:Show()
    else
        btn.cooldown:Hide()
    end
end

local function UpdateButtonUsability(btn)
    local data = GetActivePages()[currentPage][btn.slotIndex]
    if not data or not data.type or not data.id then
        btn.icon:SetVertexColor(1, 1, 1)
        return
    end

    local spellRef = nil
    if data.type == "spell" then
        spellRef = data.name or data.id
    elseif data.type == "macro" and GetMacroSpell then
        spellRef = GetMacroSpell(data.id)
        local _, tex = GetMacroInfo(data.id)
        if spellRef then
            local _, spIcon = GetSafeSpellInfo(spellRef)
            tex = spIcon or tex
        else
            local _, link = GetMacroItem and GetMacroItem(data.id)
            if link then
                local itemIcon = (C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(link)) or (GetItemIcon and GetItemIcon(link))
                tex = itemIcon or tex
            end
        end
        if tex and btn.icon:GetTexture() ~= tex then
            btn.icon:SetTexture(tex)
            UpdateCooldown(btn)
        end
    end

    if spellRef then
        local inRange = nil
        if C_Spell and C_Spell.IsSpellInRange then
            inRange = C_Spell.IsSpellInRange(spellRef, "target")
        elseif IsSpellInRange then
            local r = IsSpellInRange(spellRef, "target")
            if not IsSecret(r) then
                if r == 1 then inRange = true elseif r == 0 then inRange = false end
            end
        end

        local isUsable, notEnoughMana = true, false
        if C_Spell and C_Spell.IsSpellUsable then
            isUsable, notEnoughMana = C_Spell.IsSpellUsable(spellRef)
        elseif IsUsableSpell then
            isUsable, notEnoughMana = IsUsableSpell(spellRef)
        end

        -- 파티/공격대 전투 중 Secret Value 반환 시 에러 방지
        if IsSecret(inRange) or IsSecret(isUsable) or IsSecret(notEnoughMana) then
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

-- 재료가 0개일 때도 빨간색 '0'을 표시할 스킬 목록 (필요 시 스킬명 추가 가능)
-- 스킬 ID(숫자)와 스킬 이름(문자열) 모두 인식 가능
local REAGENT_SPELLS = {
    -- 도적: 소멸 (1~2레벨), 실명
    [1856] = true, [1857] = true, ["소멸"] = true,
    [2094] = true, ["실명"] = true,
    -- 기타 재료 스킬 (ID 또는 이름으로 자유롭게 추가)
    ["영혼의 불꽃"] = true,
    ["어둠의 저주"] = true,
    ["기원의 촛불"] = true,
    ["신비한 총명함"] = true,
    ["야생의 선물"] = true,
    ["환생"] = true,
    ["윤회"] = true,
}


local function UpdateButtonCount(btn)
    if not btn.countText then return end
    local data = GetActivePages()[currentPage][btn.slotIndex]
    if not data or not data.type or not data.id then
        btn.countText:SetText("")
        return
    end

    local count = nil
    local spellName = nil

    if data.type == "spell" then
        spellName = data.name or GetSafeSpellInfo(data.id)
        local ref = spellName or data.id
        if C_Spell and C_Spell.GetSpellCastCount then
            count = C_Spell.GetSpellCastCount(ref)
        elseif GetSpellCount then
            count = GetSpellCount(ref)
        end
    elseif data.type == "macro" then
        local sp = GetMacroSpell and GetMacroSpell(data.id)
        local _, link = GetMacroItem and GetMacroItem(data.id)
        if sp then
            spellName = GetSafeSpellInfo(sp) or sp
            if C_Spell and C_Spell.GetSpellCastCount then
                count = C_Spell.GetSpellCastCount(sp)
            elseif GetSpellCount then
                count = GetSpellCount(sp)
            end
        elseif link then
            local fn = (C_Item and C_Item.GetItemCount) or GetItemCount
            if fn then count = fn(link) end
        end
    elseif data.type == "item" then
        local fn = (C_Item and C_Item.GetItemCount) or GetItemCount
        if fn then count = fn(data.id) end
    end

    if IsSecret(count) then
        btn.countText:SetText("")
        return
    end

    if type(count) == "number" then
        if count > 0 then
            btn.countText:SetTextColor(1, 1, 1) -- 1개 이상일 때는 기본 흰색
            if data.type == "item" then
                btn.countText:SetText(count > 1 and tostring(count) or "")
            else
                btn.countText:SetText(tostring(count))
            end
        elseif (data.id and REAGENT_SPELLS[data.id]) or (spellName and REAGENT_SPELLS[spellName]) then
            btn.countText:SetTextColor(1, 0.2, 0.2)
            btn.countText:SetText("0")
        else
            btn.countText:SetText("")
        end
    else
        btn.countText:SetText("")
    end
end


local function UpdateButtonVisuals(btn)
    InitDB()
    local data = GetActivePages()[currentPage][btn.slotIndex]
    if btn.macroName then btn.macroName:SetText("") end

    if data and data.type and data.id then
        if data.type == "spell" then
            local sName, icon = GetSafeSpellInfo(data.id)
            btn.icon:SetTexture(icon)
            if btn.macroName then btn.macroName:SetText(data.name or sName or "") end
        elseif data.type == "macro" then
            local mName, tex = GetMacroInfo(data.id)
            local sp = GetMacroSpell and GetMacroSpell(data.id)
            local _, link = GetMacroItem and GetMacroItem(data.id)
            if sp then
                local _, spIcon = GetSafeSpellInfo(sp)
                tex = spIcon or tex
            elseif link then
                local itemIcon = (C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(link)) or (GetItemIcon and GetItemIcon(link))
                tex = itemIcon or tex
            end
            btn.icon:SetTexture(tex)
            if btn.macroName then btn.macroName:SetText(mName or "") end
        elseif data.type == "item" then
            local tex = (C_Item and C_Item.GetItemIconByID and C_Item.GetItemIconByID(data.id)) or (GetItemIcon and GetItemIcon(data.id))
            local iName = (C_Item and C_Item.GetItemNameByID and C_Item.GetItemNameByID(data.id)) or (GetItemInfo and GetItemInfo(data.id))
            btn.icon:SetTexture(tex)
            if btn.macroName then btn.macroName:SetText(iName or "") end
        elseif data.type == "pet" and C_PetJournal then
            local _, _, _, _, _, _, _, _, pIcon = C_PetJournal.GetPetInfoByPetID(data.id)
            btn.icon:SetTexture(pIcon)
            if btn.macroName then btn.macroName:SetText(data.name or "") end
        elseif data.type == "equipset" and C_EquipmentSet then
            local setID = C_EquipmentSet.GetEquipmentSetID(data.name)
            local _, setIcon = setID and C_EquipmentSet.GetEquipmentSetInfo(setID)
            btn.icon:SetTexture(setIcon)
            if btn.macroName then btn.macroName:SetText(data.name or "") end
        end
    else
        btn.icon:SetTexture(nil)
    end
    UpdateCooldown(btn)
    UpdateButtonUsability(btn)
    UpdateButtonCount(btn)
end

local function ApplyButton(btn)
    UpdateButtonVisuals(btn)
    if InCombatLockdown() or not btn.actions then return end
    InitDB()
    local slot = btn.slotIndex
    for _, p in ipairs(VALID_PAGES) do
        local a = btn.actions[p]
        local d = GetActivePages()[p][slot]
        a:SetAttribute("type", nil)
        a:SetAttribute("spell", nil)
        a:SetAttribute("macro", nil)
        a:SetAttribute("item", nil)
        if d and d.type and d.id then
            a:SetAttribute("type", d.type)
            if d.type == "spell" then
                a:SetAttribute("spell", d.name or GetSafeSpellInfo(d.id) or d.id)
            elseif d.type == "macro" then
                a:SetAttribute("macro", d.id)
            elseif d.type == "item" then
                a:SetAttribute("item", "item:" .. d.id)
            elseif d.type == "pet" then
                a:SetAttribute("type", "macro")
                a:SetAttribute("macrotext", "/summonpet " .. (d.name or ""))
            elseif d.type == "equipset" then
                a:SetAttribute("type", "macro")
                a:SetAttribute("macrotext", "/equipset " .. (d.name or ""))
            end
        end
    end
    local cur = GetActivePages()[currentPage][slot]
    btn:SetAttribute("type", nil)
    btn:SetAttribute("spell", nil)
    btn:SetAttribute("macro", nil)
    btn:SetAttribute("item", nil)
    btn:SetAttribute("macrotext", nil)
    if cur and cur.type and cur.id then
        if cur.type == "pet" then
            btn:SetAttribute("type", "macro")
            btn:SetAttribute("macrotext", "/summonpet " .. (cur.name or ""))
        elseif cur.type == "equipset" then
            btn:SetAttribute("type", "macro")
            btn:SetAttribute("macrotext", "/equipset " .. (cur.name or ""))
        else
            btn:SetAttribute("type", cur.type)
            if cur.type == "spell" then
                btn:SetAttribute("spell", cur.name or GetSafeSpellInfo(cur.id) or cur.id)
            elseif cur.type == "macro" then
                btn:SetAttribute("macro", cur.id)
            elseif cur.type == "item" then
                btn:SetAttribute("item", "item:" .. cur.id)
            end
        end
    end
end

local function ParseDragCursor()
    local cType, a, b, c, d = GetCursorInfo()
    if cType == "spell" then
        local spId = c or d
        return { type = "spell", id = spId, name = GetSafeSpellInfo(spId) }
    elseif cType == "item" or cType == "macro" then
        return { type = cType, id = a }
    elseif cType == "companion" then
        local _, cName, spId = GetCompanionInfo(b, a)
        return { type = "spell", id = spId, name = cName }
    elseif cType == "mount" and C_MountJournal then
        local mName, spId = C_MountJournal.GetMountInfoByID(a)
        return { type = "spell", id = spId, name = mName }
    elseif cType == "battlepet" and C_PetJournal then
        local _, pCustom, _, _, _, _, _, pSpec = C_PetJournal.GetPetInfoByPetID(a)
        return { type = "pet", id = a, name = pCustom or pSpec }
    elseif cType == "equipmentset" then
        return { type = "equipset", id = a, name = tostring(a) }
    end
    return nil
end

local function HandleReceiveDrag(btn)
    if InCombatLockdown() then return end
    local parsed = ParseDragCursor()
    if not parsed then return end
    InitDB()
    GetActivePages()[currentPage][btn.slotIndex] = parsed
    ClearCursor()
    lockedPage = nil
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

    local idxLT = C_GamePad and C_GamePad.ButtonBindingToIndex and C_GamePad.ButtonBindingToIndex("PADLTRIGGER")
    local idxRT = C_GamePad and C_GamePad.ButtonBindingToIndex and C_GamePad.ButtonBindingToIndex("PADRTRIGGER")
    local idxLB = C_GamePad and C_GamePad.ButtonBindingToIndex and C_GamePad.ButtonBindingToIndex("PADLSHOULDER")
    local idxRB = C_GamePad and C_GamePad.ButtonBindingToIndex and C_GamePad.ButtonBindingToIndex("PADRSHOULDER")

    local curBar = GetBar()
    for i = 1, 4 do
        local key = zzzMyAddonExtraDB.keys[i]
        local r = buttons[i] and buttons[i].router
        if key and key ~= "" and r then
            r:SetAttribute("geb-lt", idxLT and (idxLT + 1) or nil)
            r:SetAttribute("geb-rt", idxRT and (idxRT + 1) or nil)
            r:SetAttribute("geb-lb", idxLB and (idxLB + 1) or nil)
            r:SetAttribute("geb-rb", idxRB and (idxRB + 1) or nil)
            r:SetAttribute("geb-bar", curBar)
            SetOverrideBindingClick(keyOwner, true, key, r:GetName(), "LeftButton")
        end
    end
end

local tipBox = CreateFrame("Frame", nil, UIParent, "BackdropTemplate")
tipBox:SetSize(410, 26)
tipBox:SetFrameStrata("TOOLTIP")
tipBox:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1 })
tipBox:SetBackdropColor(0.05, 0.05, 0.05, 0.9)
tipBox:Hide()

tipBox.txt = tipBox:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
tipBox.txt:SetPoint("CENTER")
tipBox.txt:SetText("1.5초간 마우스 우클릭 상태를 유지하면 해당 등록한 스킬은 해제됩니다.")

local container = CreateFrame("Frame", "zzzExtraPadContainer", UIParent)
container:SetAllPoints(UIParent)
container:SetFrameStrata("LOW")

local function CreateExtraSlot(index)
    local pos = POSITIONS[index]
    local btn = CreateFrame("Button", "zzzExtraPadButton" .. index, container, "SecureActionButtonTemplate,BackdropTemplate")
    local scale = (SLOT_SCALE_PERCENT or 100) / 100
    local baseX = pos.x / scale
    local baseY = (135 + pos.y) / scale
    btn:SetSize(42, 42)
    btn:SetScale(scale)
    btn:SetPoint("BOTTOM", UIParent, "BOTTOM", baseX, baseY)
    btn:EnableMouse(true)
    btn:RegisterForClicks("AnyDown", "AnyUp")
    btn:SetAttribute("useOnKeyDown", true)
    btn:SetBackdrop({ bgFile = "Interface\\Buttons\\WHITE8x8", edgeFile = "Interface\\Buttons\\WHITE8x8", edgeSize = 1.5 })
    btn:SetBackdropColor(0.05, 0.05, 0.05, 0.75)
    btn:SetBackdropBorderColor(0.45, 0.45, 0.45, 0.9)

    btn.icon = btn:CreateTexture(nil, "ARTWORK")
    btn.icon:SetPoint("TOPLEFT", 2, -2)
    btn.icon:SetPoint("BOTTOMRIGHT", -2, 2)
    btn.icon:SetTexCoord(0.08, 0.92, 0.08, 0.92)

    btn.cooldown = CreateFrame("Cooldown", nil, btn, "CooldownFrameTemplate")
    btn.cooldown:SetAllPoints(btn.icon)

    btn.flash = btn:CreateTexture(nil, "OVERLAY", nil, 7)
    btn.flash:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
    btn.flash:SetBlendMode("ADD")
    btn.flash:SetPoint("CENTER")
    btn.flash:SetSize(74, 74)
    btn.flash:Hide()
    local flashOuter = btn:CreateTexture(nil, "OVERLAY", nil, 7)
    flashOuter:SetTexture("Interface\\Buttons\\UI-ActionButton-Border")
    flashOuter:SetBlendMode("ADD")
    flashOuter:SetPoint("CENTER")
    flashOuter:SetSize(80, 80)
    flashOuter:Hide()
    local flashToken = 0
    btn.PlayCastFlash = function()
        flashToken = flashToken + 1
        local myToken = flashToken
        btn.flash:SetAlpha(1); flashOuter:SetAlpha(1)
        btn.flash:Show(); flashOuter:Show()
        C_Timer.After(0.15, function() if flashToken == myToken then btn.flash:SetAlpha(0.45); flashOuter:SetAlpha(0.45) end end)
        C_Timer.After(0.30, function() if flashToken == myToken then btn.flash:Hide(); flashOuter:Hide() end end)
    end

    btn.macroName = btn:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmallOutline")
    btn.macroName:SetPoint("TOPLEFT", btn, "BOTTOMLEFT", -40, 0)
    btn.macroName:SetPoint("TOPRIGHT", btn, "BOTTOMRIGHT", 40, 0)
    btn.macroName:SetJustifyH("CENTER")
    btn.macroName:SetWordWrap(false)
    btn.macroName:SetMaxLines(1)
    btn.countText = btn:CreateFontString(nil, "OVERLAY", "NumberFontNormalSmall")
    btn.countText:SetPoint("BOTTOMRIGHT", -2, 2)
    btn.countText:SetJustifyH("RIGHT")
    btn.slotIndex = index

    btn.actions = {}
    local r = CreateFrame("Button", "zzzExtraPadRoute" .. index, UIParent, "SecureActionButtonTemplate")
    r:RegisterForClicks("AnyDown", "AnyUp")
    r:SetAttribute("useOnKeyDown", true)
    r:SetAttribute("type", "click")
    for _, p in ipairs(VALID_PAGES) do
        local a = CreateFrame("Button", "zzzExtraPadAction" .. index .. "_P" .. p, UIParent, "SecureActionButtonTemplate")
        a:RegisterForClicks("AnyDown", "AnyUp")
        a:SetAttribute("useOnKeyDown", false)
        a:Hide()
        btn.actions[p] = a
        r:SetAttribute("*clickbutton-geb" .. p, a)
    end
    r:Hide()
    btn.router = r

    local function PlayPressEffect()
        if not btn or not btn.icon then return end
        btn.icon:ClearAllPoints()
        btn.icon:SetPoint("TOPLEFT", 4, -4)
        btn.icon:SetPoint("BOTTOMRIGHT", -4, 4)
        C_Timer.After(0.12, function()
            if btn and btn.icon then
                btn.icon:ClearAllPoints()
                btn.icon:SetPoint("TOPLEFT", 2, -2)
                btn.icon:SetPoint("BOTTOMRIGHT", -2, 2)
            end
        end)
    end

    local header = CreateFrame("Frame", nil, nil, "SecureHandlerBaseTemplate")
    r:SetScript("PreClick", function(_, _, down)
        if down ~= false then
            lastClickedSlot = index
            lastClickedTime = GetTime()
            PlayPressEffect()
        end
    end)


    SecureHandlerWrapScript(r, "OnClick", header, [[
        if not down then return false end
        local state = GetGamePadState()
        local pad = state and state.buttons
        local lt, rt = self:GetAttribute("geb-lt"), self:GetAttribute("geb-rt")
        local ltDown = (pad and lt and pad[lt]) or IsShiftKeyDown()
        local rtDown = (pad and rt and pad[rt]) or IsControlKeyDown()
        local lb, rb = self:GetAttribute("geb-lb"), self:GetAttribute("geb-rb")
        local lbDown = (pad and lb and pad[lb])
        local rbDown = (pad and rb and pad[rb])
        local combo = (lbDown and rbDown and 7) or (lbDown and 5) or (rbDown and 6)
            or (ltDown and rtDown and 4) or (ltDown and 2) or (rtDown and 3) or 1
        local bar = self:GetAttribute("geb-bar") or 1
        return "geb" .. (bar * 100 + combo)
    ]])

    btn:SetScript("PreClick", function(self, _, down)
        if GetCursorInfo() then
            if not InCombatLockdown() then
                HandleReceiveDrag(self)
            end
            return
        end
        if down then PlayPressEffect() end
    end)

    local holdToken = 0
    btn:HookScript("OnMouseDown", function(self, mb)
        if not (mb and mb:find("RightButton")) or InCombatLockdown() then return end
        local targetPage = currentPage
        local slotData = GetActivePages()[targetPage][index]
        if not slotData or not slotData.type then return end


        holdToken = holdToken + 1
        local myToken = holdToken
        self:SetBackdropBorderColor(1, 0.2, 0.2, 1)
        tipBox:SetPoint("BOTTOM", self, "TOP", 0, 8)
        tipBox:Show()
        C_Timer.After(1.5, function()
            if holdToken == myToken and IsMouseButtonDown("RightButton") and not InCombatLockdown() then
                GetActivePages()[targetPage][index] = {}
                ApplyButton(self)
                self:SetBackdropBorderColor(0.45, 0.45, 0.45, 0.9)
                tipBox:Hide()
            end
        end)
    end)

    btn:HookScript("OnMouseUp", function(self, mb)
        if mb and mb:find("RightButton") then
            holdToken = holdToken + 1
            self:SetBackdropBorderColor(0.45, 0.45, 0.45, 0.9)
            tipBox:Hide()
        end
    end)

    btn:HookScript("OnLeave", function(self)
        if not IsMouseButtonDown("RightButton") then
            holdToken = holdToken + 1
            self:SetBackdropBorderColor(0.45, 0.45, 0.45, 0.9)
        end
    end)



    return btn
end

local hoveredSlot = nil
local function ShowSlotTooltip(btn)
    InitDB()
    local d = GetActivePages()[currentPage][btn.slotIndex]
    if not d or not d.type or not d.id then
        if GameTooltip:IsOwned(btn) then GameTooltip:Hide() end
        return
    end
    GameTooltip_SetDefaultAnchor(GameTooltip, btn)
    if d.type == "spell" then
        GameTooltip:SetSpellByID(d.id)
    elseif d.type == "macro" then
        local mName, _, mBody = GetMacroInfo(d.id)
        if mName then GameTooltip:SetText(mName, 1, 1, 1); GameTooltip:AddLine(mBody or "", 0.8, 0.8, 0.8, true) end
    elseif d.type == "item" then
        GameTooltip:SetItemByID(d.id)
    elseif d.type == "pet" and C_PetJournal then
        local _, cName, _, _, _, _, _, sName, _, _, _, desc = C_PetJournal.GetPetInfoByPetID(d.id)
        GameTooltip:SetText(cName or sName or d.name or "", 1, 1, 1)
        if desc and desc ~= "" then GameTooltip:AddLine(desc, 0.8, 0.8, 0.8, true) end
    elseif d.type == "equipset" then
        GameTooltip:SetText("장비 세트: " .. (d.name or ""), 1, 0.82, 0)
        if GameTooltip.SetEquipmentSet then GameTooltip:SetEquipmentSet(d.name) end
    end
    GameTooltip:Show()
end


local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:RegisterEvent("PLAYER_REGEN_ENABLED")
ev:RegisterEvent("SPELL_UPDATE_COOLDOWN")
ev:RegisterEvent("BAG_UPDATE_DELAYED")
ev:RegisterEvent("ACTIONBAR_PAGE_CHANGED")
ev:RegisterEvent("ACTIVE_TALENT_GROUP_CHANGED")
ev:RegisterUnitEvent("UNIT_SPELLCAST_SUCCEEDED", "player")

local lastBar = 1
local function RefreshSpecAndBar()
    C_Timer.After(0.05, function()
        if not InCombatLockdown() then
            for i = 1, 4 do 
                if buttons[i] then 
                    ApplyButton(buttons[i]) 
                    if buttons[i].router then buttons[i].router:SetAttribute("geb-bar", GetBar()) end
                end
            end
            ApplyKeyBindings()
        end
    end)
end


ev:SetScript("OnEvent", function(_, event, ...)
    if event == "PLAYER_LOGIN" then
        InitDB()
        for i = 1, 4 do
            buttons[i] = CreateExtraSlot(i)
            ApplyButton(buttons[i])
        end
        ApplyKeyBindings()
    elseif event == "SPELL_UPDATE_COOLDOWN" then
        for i = 1, 4 do
            if buttons[i] then UpdateCooldown(buttons[i]) end
        end
    elseif event == "BAG_UPDATE_DELAYED" then
        for i = 1, 4 do
            if buttons[i] then UpdateButtonCount(buttons[i]) end
        end
    elseif event == "ACTIONBAR_PAGE_CHANGED" or event == "ACTIVE_TALENT_GROUP_CHANGED" then
        RefreshSpecAndBar()
    elseif event == "PLAYER_REGEN_ENABLED" then
        for i = 1, 4 do
            if buttons[i] then ApplyButton(buttons[i]) end
        end
        ApplyKeyBindings()
    elseif event == "UNIT_SPELLCAST_SUCCEEDED" then
        local unit, _, spellID = ...
        if unit ~= "player" then return end
        local spName = spellID and GetSafeSpellInfo(spellID)
        if lastClickedSlot and (GetTime() - lastClickedTime) < 1.5 and buttons[lastClickedSlot] then
            local d = GetActivePages()[currentPage][lastClickedSlot]
            if d and d.type and d.id then
                buttons[lastClickedSlot].PlayCastFlash()
                lastClickedSlot = nil
                return
            end
        end
        for i = 1, 4 do
            local d = GetActivePages()[currentPage][i]
            if d and d.type and d.id then
                local slotSp = (d.type == "spell") and (d.name or GetSafeSpellInfo(d.id))
                local mSp = (d.type == "macro") and GetMacroSpell and GetMacroSpell(d.id)
                if (spellID and d.id == spellID) or (spName and (slotSp == spName or mSp == spName)) then
                    if buttons[i] and buttons[i].PlayCastFlash then buttons[i].PlayCastFlash() end
                end
            end
        end
    end
end)


local elapsedAcc = 0
ev:SetScript("OnUpdate", function(_, elapsed)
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

    -- 2) LT / RT / LT+RT 트리거 상태 감지 및 화면 아이콘 실시간 전환
    local lt = (IsKeyDown and IsKeyDown("PADLTRIGGER")) or IsShiftKeyDown()
    local rt = (IsKeyDown and IsKeyDown("PADRTRIGGER")) or IsControlKeyDown()
    local lb = IsKeyDown and IsKeyDown("PADLSHOULDER")
    local rb = IsKeyDown and IsKeyDown("PADRSHOULDER")

    local curBar = GetBar()
    if curBar ~= lastBar then lastBar = curBar; RefreshSpecAndBar() end

    local combo = (lb and rb and 7) or (lb and 5) or (rb and 6) or (lt and rt and 4) or (lt and 2) or (rt and 3) or 1
    local rawPage = curBar * 100 + combo

    local hasCursor = (not inCombat) and (GetCursorInfo() ~= nil)
    if hasCursor then
        if not lockedPage and combo > 1 then
            lockedPage = rawPage
            lockStartTime = GetTime()
        elseif lockedPage and (GetTime() - lockStartTime) > 15 then
            lockedPage = nil
        end
    else
        lockedPage = nil
    end

    local newPage = lockedPage or rawPage
    local pageChanged = (newPage ~= currentPage)
    if pageChanged then
        currentPage = newPage
        for idx = 1, 4 do
            local slot = buttons[idx]
            if slot then if not inCombat then ApplyButton(slot) else UpdateButtonVisuals(slot) end end
        end
    end



    -- 3) 마우스 오버 툴팁은 비전투 상태에서만 안전하게 표시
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

    -- 4) 사용 가능 여부(붉은색/파란색) 표시는 0.05초 주기로 최적화
    elapsedAcc = elapsedAcc + elapsed
    if elapsedAcc >= 0.05 then
        elapsedAcc = 0
        if container:IsShown() then
            for i = 1, 4 do
                if buttons[i] then UpdateButtonUsability(buttons[i]) end
            end
        end
    end
end)
