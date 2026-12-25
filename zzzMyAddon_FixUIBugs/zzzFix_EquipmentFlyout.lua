-- =========================================================================
-- 1. EquipmentFlyout.lua:637 (button nil) 방어
-- =========================================================================
local function PatchEquipmentFlyoutButtons()
    if not EquipmentFlyoutFrame or not EquipmentFlyoutFrame.buttons then return end

    for _, btn in ipairs(EquipmentFlyoutFrame.buttons) do
        if btn and not btn.zzzFlyoutPatched then
            btn.zzzFlyoutPatched = true

            for _, scriptName in ipairs({ "OnEnter", "OnLeave", "OnClick" }) do
                local origScript = btn:GetScript(scriptName)
                if origScript then
                    btn:SetScript(scriptName, function(self, ...)
                        local parent = self:GetParent()
                        local grandparent = parent and parent:GetParent()
                        if not (EquipmentFlyoutFrame.button or (parent and parent.button) or (grandparent and grandparent.button)) then
                            return
                        end
                        return origScript(self, ...)
                    end)
                end
            end
        end
    end
end

-- =========================================================================
-- 2. EquipmentFlyout.lua:332 (currentPage 초과로 itemButton nil) 및 잔상 방어
-- =========================================================================
local function ResetFlyoutState()
    if not EquipmentFlyoutFrame then return end
    EquipmentFlyoutFrame.currentPage = 1
    if EquipmentFlyoutFrame:IsShown() then
        EquipmentFlyoutFrame:Hide()
    end
end

if EquipmentFlyout_UpdateItems then
    local origUpdateItems = EquipmentFlyout_UpdateItems
    EquipmentFlyout_UpdateItems = function(...)
        local flyout = EquipmentFlyoutFrame
        if flyout then
            -- 부모 버튼 참조가 없으면 업데이트 중단
            if not flyout.button then
                ResetFlyoutState()
                return
            end

            -- currentPage가 유효 범위를 벗어났으면 1페이지로 강제 보정
            local page = flyout.currentPage or 1
            local perPage = EQUIPMENTFLYOUT_ITEMS_PER_PAGE or 10
            local total = flyout.totalItems or 0
            local maxPage = math.max(1, math.ceil(total / perPage))

            if page < 1 or page > maxPage then
                flyout.currentPage = 1
            end
        end
        return origUpdateItems(...)
    end
end

if EquipmentFlyout_Show then
    hooksecurefunc("EquipmentFlyout_Show", PatchEquipmentFlyoutButtons)
end
if EquipmentFlyout_CreateButton then
    hooksecurefunc("EquipmentFlyout_CreateButton", PatchEquipmentFlyoutButtons)
end

-- 캐릭터창 열림/닫힘 시 이전 플라이아웃 잔상 및 페이지 번호 초기화
if CharacterFrame then
    CharacterFrame:HookScript("OnShow", ResetFlyoutState)
    CharacterFrame:HookScript("OnHide", ResetFlyoutState)
end

local f = CreateFrame("Frame")
f:RegisterEvent("PLAYER_LOGIN")
f:SetScript("OnEvent", function()
    C_Timer.After(1.0, function()
        PatchEquipmentFlyoutButtons()
        ResetFlyoutState()
    end)
end)
