local addonName = ...
local ns = zzzMyAddonNS

local hookedFrames = setmetatable({}, { __mode = "k" })
local urlBox = nil

local function IsSafeString(val)
    if type(val) ~= "string" then return false end
    if issecretvalue and issecretvalue(val) then return false end
    if canaccessvalue and not canaccessvalue(val) then return false end
    return true
end

-- URL 복사창은 실제로 URL을 클릭했을 때만 지연 생성
local function ShowUrlCopyBox(url)
    if not urlBox then
        urlBox = CreateFrame("EditBox", "MyChatUrlCopyBox", UIParent, "InputBoxTemplate")
        urlBox:SetSize(320, 28)
        urlBox:SetPoint("CENTER")
        urlBox:SetFrameStrata("DIALOG")
        urlBox:SetAutoFocus(false)
        urlBox:SetScript("OnEscapePressed", function(self)
            self:ClearFocus()
            self:Hide()
        end)
        urlBox:SetScript("OnEnterPressed", function(self)
            self:ClearFocus()
            self:Hide()
        end)
    end
    urlBox:SetText(url)
    urlBox:Show()
    urlBox:SetFocus()
    urlBox:HighlightText()
end

hooksecurefunc("SetItemRef", function(link)
    if not IsSafeString(link) then return end
    local url = link:match("^url:(.+)")
    if url then
        ShowUrlCopyBox(url)
    end
end)

-- 안전한 문자열 포맷팅 (비밀 값은 그대로 통과시켜 귓속말/거래 오염 차단)
local function FormatChatMessage(text)
    if not IsSafeString(text) then return text end

    -- 사설 채널(4번 이상)만 번호로 축약 ([7. 파티찾기 1] ->)
    text = text:gsub("(|Hchannel:channel:(%d+)|h)%[.-%](|h)", function(prefix, num, suffix)
        if tonumber(num) >= 4 then
            return prefix .. "[" .. num .. "]" .. suffix
        end
--        return nil
    end)

    -- URL 링크 변환
    if text:find("https?://") then
        text = text:gsub("(%f[%S]https?://[^%s|]+)", "|cff00ccff|Hurl:%1|h[%1]|h|r")
    end

    return text
end

-- 채팅창 최대 줄 수, 마우스 휠 스크롤 및 안전한 AddMessage 후킹
local function SetupChatFrame(cf, index)
    if not cf or index == 2 or hookedFrames[cf] then return end
    hookedFrames[cf] = true

    local origAddMessage = cf.AddMessage
    cf.AddMessage = function(self, text, ...)
        text = FormatChatMessage(text)
        if ns and ns.AppendMemoTag then
            text = ns.AppendMemoTag(text)
        end
        return origAddMessage(self, text, ...)
    end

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

for i = 1, (NUM_CHAT_WINDOWS or 10) do
    SetupChatFrame(_G["ChatFrame" .. i], i)
end

if FCF_OpenTemporaryWindow then
    hooksecurefunc("FCF_OpenTemporaryWindow", function()
        C_Timer.After(0, function()
            for i = 1, (NUM_CHAT_WINDOWS or 10) do
                SetupChatFrame(_G["ChatFrame" .. i], i)
            end
        end)
    end)
end
