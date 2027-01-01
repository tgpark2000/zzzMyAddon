local addonName = ...
local ns = zzzMyAddonNS

local function PrintLocal(msg)
    if ns then
        ns.Print("|cffffd100[AutoSell]|r " .. msg)
    else
        DEFAULT_CHAT_FRAME:AddMessage("|cffffd100[AutoSell]|r " .. msg)
    end
end

local function FormatMoney(copper)
    copper = math.floor(math.abs(copper or 0))
    if C_CurrencyInfo and C_CurrencyInfo.GetCoinTextureString then
        return C_CurrencyInfo.GetCoinTextureString(copper)
    elseif GetCoinTextureString then
        return GetCoinTextureString(copper)
    end

    local g = math.floor(copper / 10000)
    local s = math.floor((copper % 10000) / 100)
    local c = copper % 100
    local parts = {}
    if g > 0 then table.insert(parts, g .. "|cffffd700골드|r") end
    if s > 0 then table.insert(parts, s .. "|cffc7c7cf실버|r") end
    if c > 0 or #parts == 0 then table.insert(parts, c .. "|cffeda55f코퍼|r") end
    return table.concat(parts, " ")
end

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
                PrintLocal("|cffff5555[zzzMyAddon]|r 골드가 부족하여 장비를 수리하지 못했습니다. (필요: " .. FormatMoney(repairCost) .. ")")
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
                    and ("|cff00ff00+" .. FormatMoney(net) .. "|r")
                    or ("|cffff5555-" .. FormatMoney(-net) .. "|r")
                PrintLocal("잡템 판매: " .. FormatMoney(sellProfit) .. " / 수리비: " .. FormatMoney(repairedAmount) .. " (순수익: " .. netText .. ")")
            elseif sellProfit > 0 then
                PrintLocal("잡템 일괄 판매 수익: " .. FormatMoney(sellProfit))
            elseif repairedAmount > 0 then
                PrintLocal("장비 자동 수리 비용: " .. FormatMoney(repairedAmount))
            end
        end)
    end)
end)
