-- 프레임 테이블에 직접 변수를 심지 않기 위한 약한 참조 테이블
local hookedFrames = setmetatable({}, { __mode = "k" })

local urlBox = CreateFrame("EditBox", "MyChatUrlCopyBox", UIParent, "InputBoxTemplate")
urlBox:SetSize(320, 28)
urlBox:SetPoint("CENTER")
urlBox:SetAutoFocus(false) -- 자동 포커스로 인한 InputBindingManager 간섭 방지
urlBox:Hide()
urlBox:SetScript("OnEscapePressed", function(self)
    self:ClearFocus()
    self:Hide()
end)
urlBox:SetScript("OnEnterPressed", function(self)
    self:ClearFocus()
    self:Hide()
end)

local function IsSafeString(val)
    if type(val) ~= "string" then return false end
    if issecretvalue and issecretvalue(val) then return false end
    if canaccessvalue and not canaccessvalue(val) then return false end
    return true
end

hooksecurefunc("SetItemRef", function(link)
    if not IsSafeString(link) then return end

    local url = link:match("^url:(.+)")
    if url then
        urlBox:SetText(url)
        urlBox:Show()
        urlBox:SetFocus()
        urlBox:HighlightText()
    end
end)

-- 기본 채널 접두사 치환 테이블 (전역 변수 CHAT_*_GET 오염 방지)
local channelReplacements = {
    ["GUILD"] = "[G]",
    ["OFFICER"] = "[O]",
    ["PARTY"] = "[P]",
    ["PARTY_LEADER"] = "[P]",
    ["PARTY_GUIDE"] = "[P]",
    ["RAID"] = "[R]",
    ["RAID_LEADER"] = "[RL]",
    ["INSTANCE_CHAT"] = "[I]",
    ["INSTANCE_CHAT_LEADER"] = "[IL]",
}

local function FormatChatText(text)
    -- 1. 기본 채널 및 사설 채널 하이퍼링크 일괄 처리 (|Hchannel:타입|h[원래이름]|h)
    text = text:gsub("|Hchannel:([^|]+)|h%[([^%]]+)%]|h", function(chanType, label)
        -- 사설 채널 (예: CHANNEL:7 + "7. 파티찾기" -> "[7]")
        local chanNum = chanType:match("^CHANNEL:(%d+)$") or label:match("^(%d+)%.")
        if chanNum then
            return "|Hchannel:" .. chanType .. "|h[" .. chanNum .. "]|h"
        end

        -- 기본 채널 (길드, 파티, 공격대 등)
        local short = channelReplacements[chanType]
        if short then
            return "|Hchannel:" .. chanType .. "|h" .. short .. "|h"
        end

        -- 그 외 채널은 원래 대괄호 유지
        return "|Hchannel:" .. chanType .. "|h[" .. label .. "]|h"
    end)

    -- 2. 하이퍼링크가 없는 일반 사설채널/공격대 경보 처리
    text = text:gsub("^%[(%d+)%.%s*[^%]]+%]", "[%1]")
    text = text:gsub("^%[공격대 경보%]", "[RW]")

    -- 3. URL 링크 변환
    text = text:gsub("(%f[%S]https?://[^%s|]+)", "|cff00ccff|Hurl:%1|h[%1]|h|r")
    return text
end


-- 채팅창 설정 및 단일 AddMessage 훅 통합
local function SetupChatFrame(cf, index)
    if not cf or hookedFrames[cf] then return end
    hookedFrames[cf] = true

    -- 전투 로그(2번 창)를 제외한 창에만 줄 수/휠 스크롤 적용
    if index ~= 2 then
        local maxLines = (index == 1) and 1000 or 2500
        cf:SetMaxLines(maxLines)

        cf:EnableMouseWheel(true)
        cf:SetScript("OnMouseWheel", function(self, delta)
            for _ = 1, 5 do
                if delta > 0 then
                    self:ScrollUp()
                else
                    self:ScrollDown()
                end
            end
        end)
    end

    local origAddMessage = cf.AddMessage
    cf.AddMessage = function(self, text, r, g, b, id, addToStart, accessID, extraData)
        if IsSafeString(text) then
            text = FormatChatText(text)
        end
        return origAddMessage(self, text, r, g, b, id, addToStart, accessID, extraData)
    end
end

for i = 1, (NUM_CHAT_WINDOWS or 10) do
    SetupChatFrame(_G["ChatFrame" .. i], i)
end

if FCF_OpenTemporaryWindow then
    hooksecurefunc("FCF_OpenTemporaryWindow", function()
        for i = 1, (NUM_CHAT_WINDOWS or 10) do
            SetupChatFrame(_G["ChatFrame" .. i], i)
        end
    end)
end

-- 3. 채팅창 최대 줄 수, 마우스 휠 스크롤 및 사설채널명([7. 파티찾기 1] ->) 안전 치환
local function SetupChatFrame(cf, index)
    if not cf or index == 2 or cf.zzzChatConfigured then return end
    cf.zzzChatConfigured = true

    local maxLines = (index == 1) and 1000 or 2500
    cf:SetMaxLines(maxLines)

    cf:EnableMouseWheel(true)
    cf:SetScript("OnMouseWheel", function(self, delta)
        for _ = 1, 5 do
            if delta > 0 then
                self:ScrollUp()
            else
                self:ScrollDown()
            end
        end
    end)

    local origAddMessage = cf.AddMessage
    cf.AddMessage = function(self, text, r, g, b, id, addToStart, accessID, extraData)
        -- secret string일 때는 절대 손대지 않고 블리자드 원본 그대로 통과 (Taint/오류 원천 차단)
        if IsSafeString(text) then
            text = text:gsub("|Hchannel:([^|]+)|h%[(%d+)%.%s*[^%]]+%]|h", "|Hchannel:%1|h[%2]|h")
            text = text:gsub("^%[(%d+)%.%s*[^%]]+%]", "[%1]")
        end
        return origAddMessage(self, text, r, g, b, id, addToStart, accessID, extraData)
    end
end

for i = 1, NUM_CHAT_WINDOWS do
    SetupChatFrame(_G["ChatFrame" .. i], i)
end

-- 귓속말 전용 새 창(임시 탭)이 열릴 때도 2500줄 및 동일 기능 자동 적용
if FCF_OpenTemporaryWindow then
    hooksecurefunc("FCF_OpenTemporaryWindow", function()
        for i = 1, NUM_CHAT_WINDOWS do
            SetupChatFrame(_G["ChatFrame" .. i], i)
        end
    end)
end
