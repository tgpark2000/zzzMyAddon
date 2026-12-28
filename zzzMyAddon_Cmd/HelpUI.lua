local addonName = ...
local ns = zzzMyAddonNS
local helpWin = nil

local CMD_SECTIONS = {
    {
        title = "1. 패드 & UI 조작 (PadUI)",
        items = {
            { cmd = "/pad, /패드", desc = "패드/키보드 모드 즉시 전환 및 리로드" },
            { cmd = "/pad on | off", desc = "패드 모드(true/켜기) 또는 키보드 모드(false/끄기) 지정" },
        }
    },
    {
        title = "2. 가방 관리 (Bag)",
        items = {
            { cmd = "/가방정리, /sortbags", desc = "일반 가방 아이템 즉시 정렬" },
            { cmd = "/가방정리 [0~100]", desc = "남은 빈 칸 비율(%) 이하일 때 가방 열면 자동 정렬" },
            { cmd = "/가방정리 켜기|끄기|상태", desc = "자동 정렬 활성화, 비활성화, 현재 기준 확인" },
        }
    },
    {
        title = " 3. 채팅 키워드 & 메모 (Chat)",
        items = {
            { cmd = "/키워드, /kw", desc = " 키워드 목록 확인 (추가/삭제/제외/제외삭제/시간/초기화)" },
            { cmd = "/키워드 무시|무시삭제 [아이디]", desc = " 특정 유저를 키워드 알림에서 1시간 동안 제외 및 해제" },
            { cmd = "/메모, /memo [이름]", desc = " 플레이어 평가 및 메모 UI 창 열기" },
        }
    },
    {
        title = "4. 지도 좌표 & 우편 (Utils)",
        items = {
            { cmd = "/좌표, /pin, /way [지역] X Y", desc = "목적지 핀 찍기 (추가 / 목록 / 다음 / 삭제 지원)" },
            { cmd = "/우편 등록|삭제 [이름]", desc = "우편함 발송 패널에 내 캐릭터 버튼 등록 및 제거" },
			{ cmd = "/당근, /carrot [1 | 2 | 저장 | 초기화]", desc = "탈것 장신구 슬롯 지정, 수동 백업 및 장비 세트 초기화" },
        }
    },
    {
        title = "5. 시스템 & 단축 실행 (Cmd)",
        items = {
            { cmd = "/리로드, /ㄹㄹㄷ", desc = "UI 즉시 재시작 (ReloadUI)" },
            { cmd = "/오류창, /luaerror", desc = "Lua 스크립트 오류창 켜기/끄기 전환" },
            { cmd = "/오류기록 [초기화]", desc = "Lua 스크립트 오류를 최대 10개까지 자동 저장한 걸 보여줌"},
            { cmd = "/스킬확인 [이름|슬롯]", desc = "스킬 ID 조회 또는 백버튼 슬롯 할당 내역 출력" },
            { cmd = "/파탈", desc = "파티 탈퇴 (솔로 인던 안에서는 임시 파티 생성 후 탈출)" },
            { cmd = "/ㅡ  |  /ㄹ  |  /ㅂ", desc = "매크로 창(/ㅡ), 친구 창(/ㄹ), 퀘스트 창(/ㅂ) 열기" },
            { cmd = "/장비세트, [이름/번호 | 등록 | 삭제]", desc = "장비 세트 목록 확인, 즉시 착용, 등록 및 삭제" },
            { cmd = "/주화", desc = "언더마인 주화 일일 획득 현황 표시" },
            { cmd = "/줌락 [on|off]", desc = "패드 모드에서 시야 줌 인/아웃 기능 잠금 및 해제" },
        }
    },
}

local function BuildHelpUI()
    if helpWin then return helpWin end

    local f = CreateFrame("Frame", "zzzMyAddonHelpUI", UIParent, "BasicFrameTemplateWithInset")
    f:SetSize(520, 420)
    f:SetPoint("CENTER")
    f:SetFrameStrata("DIALOG")
    f:EnableMouse(true)
    f:SetMovable(true)
    f:RegisterForDrag("LeftButton")
    f:SetScript("OnDragStart", f.StartMoving)
    f:SetScript("OnDragStop", f.StopMovingOrSizing)
    tinsert(UISpecialFrames, "zzzMyAddonHelpUI")

    f.TitleText:SetText("zzzMyAddon 명령어 도움말")

    local sf = CreateFrame("ScrollFrame", nil, f, "UIPanelScrollFrameTemplate")
    sf:SetPoint("TOPLEFT", 16, -34)
    sf:SetPoint("BOTTOMRIGHT", -34, 16)

    local content = CreateFrame("Frame", nil, sf)
    content:SetSize(450, 10)
    sf:SetScrollChild(content)

    local yOffset = -4
    for _, sec in ipairs(CMD_SECTIONS) do
        local title = content:CreateFontString(nil, "OVERLAY", "GameFontNormalLarge")
        title:SetPoint("TOPLEFT", 4, yOffset)
        title:SetText(sec.title)
        yOffset = yOffset - 22

        for _, entry in ipairs(sec.items) do
            local line = content:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
            line:SetPoint("TOPLEFT", 12, yOffset)
            line:SetWidth(430)
            line:SetJustifyH("LEFT")
            line:SetText("|cffffcc00" .. entry.cmd .. "|r  -  " .. entry.desc)
            yOffset = yOffset - (line:GetStringHeight() + 8)
        end
        yOffset = yOffset - 10
    end
    content:SetHeight(math.abs(yOffset) + 10)
    f:Hide() -- 처음 생성 시 기본적으로 켜져 있는 상태를 명시적으로 숨김
    helpWin = f
    return f
end

SLASH_ZZZMYADDONHELP1 = "/도움말"
SLASH_ZZZMYADDONHELP2 = "/명령어"
SLASH_ZZZMYADDONHELP3 = "/zzzhelp"
SlashCmdList["ZZZMYADDONHELP"] = function()
    if ns.IsCombatBlocked and ns.IsCombatBlocked() then return end
    if not helpWin then
        BuildHelpUI()
        helpWin:Show()
        return
    end
    if helpWin:IsShown() then
        helpWin:Hide()
    else
        helpWin:Show()
    end
end
