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

local function ShowUrlCopyBox(url)
    if not urlBox then
        urlBox = CreateFrame("EditBox", "MyChatUrlCopyBox", UIParent, "InputBoxTemplate")
        urlBox:SetSize(320, 28)
        urlBox:SetPoint("CENTER")
        urlBox:SetFrameStrata("DIALOG")
        urlBox:SetAutoFocus(false)
        urlBox:SetScript("OnEscapePressed", function(self) self:ClearFocus(); self:Hide() end)
        urlBox:SetScript("OnEnterPressed", function(self) self:ClearFocus(); self:Hide() end)
    end
    urlBox:SetText(url)
    urlBox:Show()
    urlBox:SetFocus()
    urlBox:HighlightText()
end

hooksecurefunc("SetItemRef", function(link)
    if not IsSafeString(link) then return end
    local url = link:match("^url:(.+)")
    if url then ShowUrlCopyBox(url) end
end)

local function FormatChatMessage(text)
    if not IsSafeString(text) then return text end

    text = text:gsub("(|Hchannel:channel:(%d+)|h)%[.-%](|h)", function(prefix, num, suffix)
        if tonumber(num) >= 4 then
            return prefix .. "[" .. num .. "]" .. suffix
        end
    end)

    if text:find("https?://") then
        text = text:gsub("(%f[%S]https?://[^%s|]+)", "|cff00ccff|Hurl:%1|h[%1]|h|r")
    end

    return text
end

local function SetupChatFrame(cf, index)
    if not cf or index == 2 or hookedFrames[cf] then return end
    hookedFrames[cf] = true

    local origAddMessage = cf.AddMessage
    cf.AddMessage = function(self, text, ...)
        -- 1. 사설/공개/거래 채널 차단 대상자면 출력 생략 (파티/공격대/귓말은 통과)
        if ns and ns.IsChannelBlockedLine and ns.IsChannelBlockedLine(text) then
            return
        end

        -- 2. 사설 채널 번호 축약 및 URL 링크 변환
        text = FormatChatMessage(text)

        -- 3. 플레이어 메모 아이콘 태그 부착
        if ns and ns.AppendMemoTag then
            text = ns.AppendMemoTag(text)
        end

        return origAddMessage(self, text, ...)
    end

    cf:SetMaxLines((index == 1) and 1000 or 2500)
end

for i = 1, (NUM_CHAT_WINDOWS or 10) do
    SetupChatFrame(_G["ChatFrame" .. i], i)
end
