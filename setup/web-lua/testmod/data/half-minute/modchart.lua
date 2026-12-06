local creates = 0
local spriteReady = false

function onCreate()
    creates = creates + 1
    print("[half-minute song] onCreate " .. creates)
    spriteReady = makeAnimatedLuaSprite("halfMinuteSprite", "lua-test/pulse", 400, 440)
        and luaSpriteAddAnimationByPrefix("halfMinuteSprite", "hold", "pulse", 0, false)
        and addAnimationByPrefix("halfMinuteSprite", "pulse", "pulse", 4, true)
        and luaSpritePlayAnimation("halfMinuteSprite", "hold", true)
        and addLuaSprite("halfMinuteSprite", true)
    if spriteReady then print("[half-minute song] PASS song sprite") end
end

function onEvent(name, animation, effect, strumTime)
    if name ~= "Half Minute Sprite" then return end
    if spriteReady and playAnim("halfMinuteSprite", animation, true)
        and effect == "zoom" and strumTime == 3000
        and triggerEvent("Add Camera Zoom", 0.03, 0.04) then
        print("[half-minute song] PASS chart event at " .. strumTime .. " ms")
    end
end
