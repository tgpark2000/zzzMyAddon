local addonName, ns = ...

local merchantFrame = CreateFrame("Frame")
merchantFrame:RegisterEvent("MERCHANT_SHOW")
merchantFrame:SetScript("OnEvent", function()
    -- 1. 수리 가능 여부 및 수리 비용 확인
    local canRepair = CanMerchantRepair and CanMerchantRepair()
    local repairCost = 0
    local needRepair = false

    if canRepair and GetRepairAllCost then
        repairCost, needRepair = GetRepairAllCost()
    end

    -- 2. 잡템 보유 여부 확인
    local hasJunk = false
    if C_MerchantFrame and C_MerchantFrame.SellAllJunkItems then
        if C_MerchantFrame.GetNumJunkItems then
            hasJunk = (C_MerchantFrame.GetNumJunkItems() > 0)
        else
            hasJunk = true
        end
    end

    -- 수리할 것도 없고 팔 잡템도 없으면 종료
    if not (needRepair and repairCost > 0) and not hasJunk then return end

    -- Taint 방지를 위해 0.15초 지연 후 실행
    C_Timer.After(0.15, function()
        if not (MerchantFrame and MerchantFrame:IsShown()) then return end

        local repairedAmount = 0

        -- [단계 1] 자동 수리 실행 (보유 골드가 수리비 이상일 때만)
        if needRepair and repairCost > 0 then
            if GetMoney() >= repairCost then
                RepairAllItems()
                repairedAmount = repairCost
            else
                print("|cffff5555[zzzMyAddon]|r 골드가 부족하여 장비를 수리하지 못했습니다. (필요: " .. GetCoinTextureString(repairCost) .. ")")
            end
        end

        -- [단계 2] 잡템 일괄 판매 실행 (수리 직후 판매 수익 계산을 위해 판매 전 금액 기록)
        local moneyBeforeSell = GetMoney()
        if hasJunk then
            C_MerchantFrame.SellAllJunkItems()
        end

        -- [단계 3] 서버 반영 후 결과 요약 출력
        C_Timer.After(0.3, function()
            local sellProfit = GetMoney() - moneyBeforeSell
            if sellProfit < 0 then sellProfit = 0 end

            if sellProfit > 0 and repairedAmount > 0 then
                local net = sellProfit - repairedAmount
                local netText = (net >= 0)
                    and ("|cff00ff00+" .. GetCoinTextureString(net) .. "|r")
                    or ("|cffff5555-" .. GetCoinTextureString(-net) .. "|r")
                ns.Print("잡템 판매: " .. GetCoinTextureString(sellProfit) .. " / 수리비: " .. GetCoinTextureString(repairedAmount) .. " (순수익: " .. netText .. ")")
            elseif sellProfit > 0 then
                ns.Print("잡템 일괄 판매 수익: " .. GetCoinTextureString(sellProfit))
            elseif repairedAmount > 0 then
                ns.Print("장비 자동 수리 비용: " .. GetCoinTextureString(repairedAmount))
            end
        end)
    end)
end)