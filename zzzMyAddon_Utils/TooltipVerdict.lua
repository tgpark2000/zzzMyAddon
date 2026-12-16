local addonName = ...
local ns = zzzMyAddonNS

-- =========================================================================
-- [기능 5] Disenchant Forever 툴팁 판정 -> '경매장에서 파는 게 이득' 줄 뒤에 (or 마력 추출 / 상점) 추가
-- (렌더링 직전 1프레임 보정으로 깜박임 0% 구현)
-- =========================================================================
local function ParseMoneyText(text)
    if not text then return nil end
    local lowerText = text:lower()
    local g = tonumber(lowerText:match("(%d+)%s*|[ta][^|]*gold")) or 0
    local s = tonumber(lowerText:match("(%d+)%s*|[ta][^|]*silver")) or 0
    local c = tonumber(lowerText:match("(%d+)%s*|[ta][^|]*copper")) or 0
    local total = (g * 10000) + (s * 100) + c
    return total > 0 and total or nil
end

local function AppendDisenchantVerdict(tooltip)
    if not tooltip or not tooltip:IsShown() then return end
    if not tooltip.GetItem or not tooltip:GetItem() then return end

    local name = tooltip:GetName()
    if not name then return end
    local numLines = tooltip:NumLines()

    -- 가장 먼저 맨 아래쪽 판정 줄만 빠르게 스캔 (이미 ' or '가 붙어 있으면 즉시 종료)
    local verdictFontString = nil
    local originalRawText = nil
    local verdictLineIndex = nil

    for i = numLines, 2, -1 do
        local left = _G[name .. "TextLeft" .. i]
        local leftText = left and left:GetText()
        if leftText and leftText:find("경매장에서 파는 게 이득") then
            if leftText:find("마력 추출") or leftText:find("상점") then return end
            verdictFontString = left
            originalRawText = leftText
            verdictLineIndex = i
            break
        end
    end

    if not verdictFontString then return end

    -- 판정 줄이 발견되었을 때만 위쪽에서 판매 가격 / 마력 추출 가격 파싱
    local vendorCopper, deCopper = nil, nil
    for i = 2, verdictLineIndex - 1 do
        local left = _G[name .. "TextLeft" .. i]
        local right = _G[name .. "TextRight" .. i]
        local leftText = left and left:GetText() or ""
        local rightText = right and right:GetText() or ""
        local cleanLeft = leftText:gsub("|c%x%x%x%x%x%x%x%x", ""):gsub("|r", "")

        if cleanLeft:find("판매 가격") then
            vendorCopper = ParseMoneyText(leftText) or ParseMoneyText(rightText)
        elseif cleanLeft:find("^마력 추출") then
            deCopper = ParseMoneyText(rightText) or ParseMoneyText(leftText)
        end
    end

    if vendorCopper and deCopper then
        local suffix = (deCopper > vendorCopper)
            and " |cffff3333or|r |cff66ff66마력 추출|r"
            or " |cffff3333or|r |cffffaa33상점|r"

        verdictFontString:SetText(originalRawText .. suffix)
        -- 툴팁 가로 폭이 글씨보다 좁을 때만 최소 폭 확장 (Show() 재호출로 인한 OnShow 루프 방지)
        local textWidth = verdictFontString:GetStringWidth() + 28
        if tooltip:GetWidth() < textWidth then
            tooltip:SetWidth(textWidth)
        end
    end
end

GameTooltip:HookScript("OnUpdate", function(self)
    AppendDisenchantVerdict(self)
end)

-- =========================================================================
-- 한손 무기/장신구/반지 비교 툴팁 순서 교정 (상점/가방 전환 글리치 완전 제거)
-- =========================================================================
local isAnchoringComparison = false

local function FixComparisonTooltipOrder()
    if isAnchoringComparison then return end
    if not (ShoppingTooltip1 and ShoppingTooltip2 and GameTooltip) then return end
    if not (ShoppingTooltip1:IsShown() and ShoppingTooltip2:IsShown()) then return end

    local gLeft = GameTooltip:GetLeft()
    local s1Left = ShoppingTooltip1:GetLeft()
    local s2Left = ShoppingTooltip2:GetLeft()
    if not (gLeft and s1Left and s2Left) then return end

    isAnchoringComparison = true
    if s1Left < gLeft and s2Left < gLeft then
        if s1Left >= s2Left then
            ShoppingTooltip2:ClearAllPoints()
            ShoppingTooltip2:SetPoint("TOPRIGHT", GameTooltip, "TOPLEFT", -2, 0)
            ShoppingTooltip1:ClearAllPoints()
            ShoppingTooltip1:SetPoint("TOPRIGHT", ShoppingTooltip2, "TOPLEFT", -2, 0)
        end
    elseif s1Left > gLeft and s2Left > gLeft then
        if s1Left >= s2Left then
            ShoppingTooltip1:ClearAllPoints()
            ShoppingTooltip1:SetPoint("TOPLEFT", GameTooltip, "TOPRIGHT", 2, 0)
            ShoppingTooltip2:ClearAllPoints()
            ShoppingTooltip2:SetPoint("TOPLEFT", ShoppingTooltip1, "TOPRIGHT", 2, 0)
        end
    end
    isAnchoringComparison = false
end

if GameTooltip_AnchorComparisonTooltips then
    hooksecurefunc("GameTooltip_AnchorComparisonTooltips", FixComparisonTooltipOrder)
end

if ShoppingTooltip2 then
    ShoppingTooltip2:HookScript("OnShow", FixComparisonTooltipOrder)
    ShoppingTooltip2:HookScript("OnSizeChanged", FixComparisonTooltipOrder)
end
