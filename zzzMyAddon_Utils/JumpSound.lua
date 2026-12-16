local addonName = ...
local ns = zzzMyAddonNS
local soundFolder = "Interface\\AddOns\\" .. addonName .. "\\sounds\\"
local jumpSoundPaths = {
    soundFolder .. "jump1.ogg",
    soundFolder .. "jump2.ogg",
    soundFolder .. "jump3.ogg",
    soundFolder .. "jump4.ogg",
    soundFolder .. "jump5.ogg",
}

local numSounds = #jumpSoundPaths
local interfaceVersion = select(4, GetBuildInfo())
local checkFlying = not ((interfaceVersion <= 19999) and (interfaceVersion ~= 16001))

hooksecurefunc("JumpOrAscendStart", function()
    if IsSwimming() or IsFalling() or IsMounted() or (checkFlying and IsFlying()) then
        return
    end

    if numSounds > 0 then
        PlaySoundFile(jumpSoundPaths[math.random(numSounds)], "Master")
    end
end)
