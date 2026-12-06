local passed, failed, unavailable = 0, 0, 0

local function check(name, run)
    local ok, detail = pcall(run)
    if ok then
        passed = passed + 1
        print("[testmod] PASS " .. name)
    else
        failed = failed + 1
        print("[testmod] FAIL " .. name .. ": " .. tostring(detail))
    end
end

local function probeFunction(name, value)
    if type(value) ~= "function" then
        unavailable = unavailable + 1
        print("[testmod] UNAVAILABLE " .. name)
    else
        print("[testmod] AVAILABLE " .. name .. " (presence only)")
    end
end

check("arithmetic and loops", function()
    local sum = 0
    for i = 1, 5 do sum = sum + i end
    assert(sum == 15)
end)

check("closures", function()
    local count = 0
    local function nextCount()
        count = count + 1
        return count
    end
    assert(nextCount() == 1 and nextCount() == 2)
end)

check("tables and sorting", function()
    local values = {3, 1, 2}
    table.sort(values)
    assert(table.concat(values, ",") == "1,2,3")
end)

check("strings and formatting", function()
    assert(string.format("%s %d", string.upper("beat"), 8) == "BEAT 8")
end)

check("protected errors", function()
    local ok, message = pcall(function() error("test error", 0) end)
    assert(not ok and message == "test error")
end)

check("coroutine yield and resume", function()
    local thread = coroutine.create(function()
        coroutine.yield("paused")
        return "finished"
    end)
    local ok, message = coroutine.resume(thread)
    assert(ok and message == "paused")
    ok, message = coroutine.resume(thread)
    assert(ok and message == "finished")
end)

probeFunction("io.open", io and io.open)
probeFunction("os.execute", os and os.execute)
probeFunction("Psych Engine getProperty", getProperty)
probeFunction("Psych Engine setProperty", setProperty)
probeFunction("Psych Engine runHaxeCode", runHaxeCode)
print(string.format("[testmod] Startup: %d passed, %d failed, %d unavailable", passed, failed, unavailable))
print("[testmod] Start a song to check onBeatHit")

local checkedBeat = false

function onCreate()
    checkedBeat = false
    check("engine onCreate and runTimer", function()
        assert(type(getProperty("camHUD.alpha")) == "number", "HUD is not ready")
        assert(runTimer("testmod_timer_check", 3.5, 1), "timer was rejected")
    end)
end

function onTimerCompleted(tag, loops, loopsLeft)
    if tag == "testmod_timer_check" then
        check("engine onTimerCompleted", function()
            assert(loops == 1 and loopsLeft == 0, "unexpected loop counts")
        end)
    end
end

function onBeatHit(beat, song)
    if not checkedBeat then
        checkedBeat = true
        check("engine onBeatHit", function()
            assert(type(beat) == "number" and beat % 1 == 0, "expected an integer beat")
            assert(type(song) == "string" and #song > 0, "expected a song name")
            assert(curBeat == beat, "curBeat does not match the callback argument")
        end)
    end

    if beat % 8 == 0 then
        print(string.format("[testmod] %s: beat %d", song, beat))
    end
end
