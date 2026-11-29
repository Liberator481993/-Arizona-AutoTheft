-- Arizona AutoTheft for NeoMLoader
-- Version 0.3.0: direct Android center-touch backend
-- Target: NeoMLoader v1.0.70 / MLoader.lua v0.2.3
-- Uses the MoonLoader compatibility surface exposed by NeoMLoader.
-- Sends discrete Android DOWN/UP events at the exact screen center only.
script_name("Arizona AutoTheft [NeoMLoader]")
script_author("Liberium")
script_version("0.3.0")

local VERSION = "0.3.0"
local targetTextdraw = nil
local touchContext = nil
local runStartedAt = 0
local maxRunSeconds = 75
local widgetMonitorActive = false
local widgetMissingScans = 0
local widgetScanAt = 0
local inspectedTargetId = nil
local ambiguityWarned = false
local targetStableScans = 0
local targetMissingScans = 0
local lastTapAt = 0
local scanAt = 0
local scanInterval = 0.30
local tapInterval = 0.18
local hadTarget = false
local enabled = false
local runtimeReady = false
local encodingUtf8 = nil

local function safeRequire(name)
    local ok, result = pcall(require, name)
    if ok then return result end
    return nil
end

-- NeoMLoader's published installer script imports lib.moonloader.
local moonloaderLib = safeRequire("lib.moonloader")
local encodingLib = safeRequire("encoding")
if encodingLib then
    pcall(function()
        encodingLib.default = "CP1251"
        encodingUtf8 = encodingLib.UTF8
    end)
end

local function toGameEncoding(value)
    value = tostring(value or "")
    if type(encodingUtf8) == "function" then
        local ok, converted = pcall(encodingUtf8, value)
        if ok and converted then return converted end
    end
    return value
end

local function chat(message, color)
    if type(sampAddChatMessage) ~= "function" then
        print("[UGON] " .. tostring(message))
        return
    end

    pcall(sampAddChatMessage, toGameEncoding("{67D8FF}[UGON] {FFFFFF}" .. tostring(message)), color or -1)
end

local function isFunction(name)
    return type(rawget(_G, name)) == "function"
end

local function isValue(name)
    return rawget(_G, name) ~= nil
end

local function collectRuntimeReport()
    local lines = {}
    local function add(label, ok)
        lines[#lines + 1] = label .. "=" .. (ok and "YES" or "no")
    end

    lines[#lines + 1] = "Arizona AutoTheft " .. VERSION .. " | NeoMLoader target"
    lines[#lines + 1] = "Lua=" .. tostring(_VERSION)
    add("lib.moonloader", moonloaderLib ~= nil)
    add("sampRegisterChatCommand", isFunction("sampRegisterChatCommand"))
    add("sampAddChatMessage", isFunction("sampAddChatMessage"))
    add("sampProcessChatInput", isFunction("sampProcessChatInput"))
    add("sampIsAvailable", isFunction("isSampAvailable"))
    add("sampSendClickTextdraw", isFunction("sampSendClickTextdraw"))
    add("sampTextdrawGetString", isFunction("sampTextdrawGetString"))
    add("sampTextdrawGetPos", isFunction("sampTextdrawGetPos"))
    add("sampTextdrawIsExists", isFunction("sampTextdrawIsExists"))
    add("wait", isFunction("wait"))
    add("ffi", safeRequire("ffi") ~= nil)
    add("mimgui", safeRequire("mimgui") ~= nil)
    add("luajava", isValue("luajava") or safeRequire("luajava") ~= nil)
    add("widgets", isValue("widgets") or safeRequire("widgets") ~= nil)
    add("Android touch bridge", isValue("luajava") or safeRequire("luajava") ~= nil)
    add("getWidgetTouchZone", isFunction("getWidgetTouchZone"))

    local inputNames = {
        "touch", "onTouch", "inputTap", "tapScreen", "sendTouch",
        "dispatchTouchEvent", "setVirtualKeyDown", "sampSetCursorPos",
        "sampSendClickTextdraw", "sampTextdrawGetString",
        "sampTextdrawGetPos", "sampTextdrawIsExists",
        "sampGetAllTextdraws", "sampIsCursorActive"
    }

    local found = {}
    for _, name in ipairs(inputNames) do
        if isFunction(name) then
            found[#found + 1] = name
        end
    end

    lines[#lines + 1] = "Input/textdraw exports: " ..
        (#found > 0 and table.concat(found, ", ") or "none of the known names")

    -- Discover additional globals whose names suggest a game-input or
    -- textdraw interface, without calling unknown functions.
    local discovered = {}
    for name, value in pairs(_G) do
        if type(name) == "string" and type(value) == "function" then
            local lower = string.lower(name)
            if (string.find(lower, "touch", 1, true) or
                string.find(lower, "textdraw", 1, true) or
                string.find(lower, "input", 1, true) or
                string.find(lower, "click", 1, true)) then
                discovered[#discovered + 1] = name
            end
        end
    end
    table.sort(discovered)

    if #discovered > 0 then
        lines[#lines + 1] = "Other related exports: " ..
            table.concat(discovered, ", ")
    else
        lines[#lines + 1] = "Other related exports: none"
    end

    if isFunction("getScreenResolution") then
        local ok, width, height = pcall(getScreenResolution)
        if ok then
            lines[#lines + 1] = "Screen=" .. tostring(width) .. "x" .. tostring(height)
        end
    end

    return lines
end

local function printRuntimeReport()
    local report = collectRuntimeReport()
    chat("Отчёт NeoMLoader (" .. #report .. " строк):")
    for _, line in ipairs(report) do
        chat(line)
    end

    -- Save a plain-text copy when the runtime exposes a writable working path.
    if isFunction("getWorkingDirectory") then
        local ok, directory = pcall(getWorkingDirectory)
        if ok and type(directory) == "string" then
            local path = directory:gsub("\\", "/") .. "/ArizonaAutoTheft-report.txt"
            local fileOk, file = pcall(io.open, path, "w")
            if fileOk and file then
                for _, line in ipairs(report) do
                    file:write(line, "\n")
                end
                file:close()
                chat("Отчёт сохранён: " .. path)
            end
        end
    end
end


-- SA-MP TextDraw coordinates normally use a 640x448 virtual canvas.
-- Only a unique TextDraw near the exact screen center can become the target.
local function centerBounds()
    local sw, sh = 2436, 1080
    if isFunction("getScreenResolution") then
        local ok, w, h = pcall(getScreenResolution)
        if ok and type(w) == "number" and type(h) == "number" then
            sw, sh = w, h
        end
    end
    -- TextDraw positions usually use SA-MP's 640x448 virtual canvas.
    -- Pixel-space is also accepted for runtimes that expose physical coords.
    return sw, sh
end

local function scanCenterTextdraws()
    if not (isFunction("sampTextdrawIsExists") and
            isFunction("sampTextdrawGetPos") and
            isFunction("sampSendClickTextdraw")) then
        return nil, "TextDraw click API unavailable"
    end

    local sw, sh = centerBounds()
    local found = {}
    for id = 0, 2047 do
        local existsOk, exists = pcall(sampTextdrawIsExists, id)
        if existsOk and exists then
            local posOk, x, y = pcall(sampTextdrawGetPos, id)
            if posOk and type(x) == "number" and type(y) == "number" then
                local virtualCenter = math.abs(x - 320) <= 52 and math.abs(y - 224) <= 52
                local pixelCenter = math.abs(x - sw / 2) <= 64 and math.abs(y - sh / 2) <= 64
                if virtualCenter or pixelCenter then
                    local label = ""
                    if isFunction("sampTextdrawGetString") then
                        local textOk, value = pcall(sampTextdrawGetString, id)
                        if textOk and value ~= nil then label = tostring(value) end
                    end
                    found[#found + 1] = {id = id, x = x, y = y, label = label}
                end
            end
        end
    end
    return found
end


local function copyToClipboard(value)
    local candidates = {"setclipboard", "toclipboard", "setClipboardText", "setClipboard", "copyToClipboard"}
    for _, name in ipairs(candidates) do
        local fn = rawget(_G, name)
        if type(fn) == "function" then
            local ok = pcall(fn, value)
            if ok then return true, name end
        end
    end

    local clipboard = rawget(_G, "Clipboard")
    if type(clipboard) == "table" and type(clipboard.set) == "function" then
        local ok = pcall(clipboard.set, value)
        if ok then return true, "Clipboard.set" end
    end

    return false, nil
end

local function inspectCenterTextdraws()
    local found, err = scanCenterTextdraws()
    if not found then
        chat("Проверка центра недоступна: " .. tostring(err))
        return
    end
    local report = {
        "ARIZONA AUTOTHEFT — CENTER TEXTDRAW INSPECT",
        "Version=" .. VERSION,
        "Found=" .. #found
    }
    for i, item in ipairs(found) do
        if i > 64 then
            report[#report + 1] = "... truncated after 64 entries"
            break
        end
        report[#report + 1] = string.format("ID=%d X=%.1f Y=%.1f Text=%s",
            item.id, item.x, item.y, item.label ~= "" and item.label or "<empty>")
    end

    if #found == 1 then
        inspectedTargetId = found[1].id
        report[#report + 1] = "Candidate=" .. inspectedTargetId .. " (locked)"
        report[#report + 1] = "Verify this is the hand button before /ugon."
    elseif #found > 1 then
        inspectedTargetId = nil
        report[#report + 1] = "Status=AMBIGUOUS; auto-click blocked"
    else
        inspectedTargetId = nil
        report[#report + 1] = "Status=NO_CENTER_TEXTDRAW; no clicks sent"
    end

    local copied, clipboardApi = copyToClipboard(table.concat(report, "\n"))
    chat("Центральных TextDraw: " .. #found)
    if copied then
        chat("Результат инспекта скопирован в буфер (" .. clipboardApi .. ").")
    else
        chat("Буфер обмена недоступен. Ниже результат в чате:")
        for _, line in ipairs(report) do chat(line) end
    end
    if #found == 1 then
        chat("Кандидат ID " .. inspectedTargetId .. " закреплён. Проверь кнопку с рукой.")
    elseif #found > 1 then
        chat("Центр неоднозначен — автоматические нажатия заблокированы.")
    else
        chat("Кнопка не обнаружена как TextDraw. Нажатия не отправлялись.")
    end
end

local function resetTarget()
    targetTextdraw = nil
    targetStableScans = 0
    targetMissingScans = 0
    hadTarget = false
end

local function resolveAndroidTouch()
    local lj = rawget(_G, "luajava") or safeRequire("luajava")
    if type(lj) ~= "table" or type(lj.bindClass) ~= "function" then
        return nil, "luajava bridge unavailable"
    end

    local ok, classes = pcall(function()
        return {
            UnityPlayer = lj.bindClass("com.unity3d.player.UnityPlayer"),
            MotionEvent = lj.bindClass("android.view.MotionEvent"),
            SystemClock = lj.bindClass("android.os.SystemClock")
        }
    end)
    if not ok or not classes then
        return nil, "Android input classes unavailable"
    end

    local activity = classes.UnityPlayer.currentActivity
    if activity == nil then return nil, "Unity activity unavailable" end

    local okView, decor = pcall(function()
        return activity:getWindow():getDecorView()
    end)
    if not okView or decor == nil then
        return nil, "game surface unavailable"
    end

    local okSize, width, height = pcall(function()
        return decor:getWidth(), decor:getHeight()
    end)
    if not okSize or type(width) ~= "number" or type(height) ~= "number"
       or width < 100 or height < 100 then
        return nil, "game surface has invalid dimensions"
    end

    return {
        decor = decor,
        motionEvent = classes.MotionEvent,
        systemClock = classes.SystemClock,
        width = width,
        height = height
    }
end

-- Dispatch a real DOWN/UP pair only at the exact screen center.
-- This deliberately cannot reach the cancel control positioned to the right.
local function sendCenterTap()
    if not touchContext then
        local context, err = resolveAndroidTouch()
        if not context then return false, err end
        touchContext = context
    end

    local ctx = touchContext
    local x, y = ctx.width * 0.5, ctx.height * 0.5
    if x > ctx.width * 0.55 or x < ctx.width * 0.45 then
        return false, "center coordinate safety check failed"
    end

    local ok, err = pcall(function()
        local downTime = ctx.systemClock.uptimeMillis()
        local downEvent = ctx.motionEvent.obtain(
            downTime, downTime, 0, x, y, 0
        )
        ctx.decor:dispatchTouchEvent(downEvent)
        downEvent:recycle()

        wait(55)

        local upTime = ctx.systemClock.uptimeMillis()
        local upEvent = ctx.motionEvent.obtain(
            downTime, upTime, 1, x, y, 0
        )
        ctx.decor:dispatchTouchEvent(upEvent)
        upEvent:recycle()
    end)

    if not ok then
        touchContext = nil
        return false, tostring(err)
    end
    return true
end

-- NeoMLoader exposes widget touch-zone inspection on some builds.
-- Accept both x/y/width/height and left/top/right/bottom return layouts,
-- in normalized, SA-MP virtual, or physical-screen coordinates.
local function centerWidgetVisible()
    if not isFunction("getWidgetTouchZone") then return false end

    local sw, sh = centerBounds()
    local function containsCenter(x, y, a, b, mode)
        if mode == "xywh" then
            return sw / 2 >= x and sw / 2 <= x + a
               and sh / 2 >= y and sh / 2 <= y + b
               and a > 0 and b > 0
               and a <= sw * 0.35 and b <= sh * 0.45
        end
        return sw / 2 >= x and sw / 2 <= a
           and sh / 2 >= y and sh / 2 <= b
           and a > x and b > y
           and (a - x) <= sw * 0.35 and (b - y) <= sh * 0.45
    end

    for id = 0, 255 do
        local ok, a, b, c, d = pcall(getWidgetTouchZone, id)
        if ok then
            if type(a) == "table" then
                local x = tonumber(a.x or a.left or a[1])
                local y = tonumber(a.y or a.top or a[2])
                local z = tonumber(a.width or a.w or a.right or a[3])
                local q = tonumber(a.height or a.h or a.bottom or a[4])
                if x and y and z and q then
                    local scale = 1
                    if math.abs(x) <= 1 and math.abs(y) <= 1 then
                        scale = math.min(sw, sh)
                    elseif x <= 640 and y <= 448 and sw > 1000 then
                        -- Also test the common 640x448 SA-MP virtual canvas.
                        if containsCenter(320, 224, 52, 52, "xywh") then
                            return true
                        end
                    end
                    x, y, z, q = x * scale, y * scale, z * scale, q * scale
                    if containsCenter(x, y, z, q, "xywh") or
                       containsCenter(x, y, z, q, "ltrb") then
                        return true
                    end
                end
            elseif type(a) == "number" and type(b) == "number"
               and type(c) == "number" and type(d) == "number" then
                if containsCenter(a, b, c, d, "xywh") or
                   containsCenter(a, b, c, d, "ltrb") then
                    return true
                end
                -- Common SA-MP virtual coordinate space.
                if math.abs(a - 320) <= 52 and math.abs(b - 224) <= 52 then
                    return true
                end
            end
        end
    end
    return false
end

local function processAutoTheft()
    local now = os.clock()
    if now - runStartedAt >= maxRunSeconds then
        enabled = false
        chat("Защитный лимит времени достигнут. Автонажатия остановлены.")
        return
    end

    if widgetMonitorActive and now - widgetScanAt >= 0.60 then
        widgetScanAt = now
        if centerWidgetVisible() then
            widgetMissingScans = 0
        else
            widgetMissingScans = widgetMissingScans + 1
            if widgetMissingScans >= 3 then
                enabled = false
                touchContext = nil
                chat("Центральный игровой виджет исчез. Автонажатия остановлены.")
                return
            end
        end
    end

    if now - lastTapAt >= tapInterval then
        local ok, err = sendCenterTap()
        if not ok then
            enabled = false
            chat("Не удалось отправить касание по центру: " .. tostring(err))
            chat("Режим выключен без попыток нажимать другие области.")
            return
        end
        lastTapAt = os.clock()
    end
end

local function toggleAutoTheft()
    if enabled then
        enabled = false
        touchContext = nil
        chat("Режим выключен.")
        return
    end

    local context, err = resolveAndroidTouch()
    if not context then
        chat("Android touch API недоступен: " .. tostring(err))
        chat("Автонажатия не запускались.")
        return
    end

    touchContext = context
    widgetMonitorActive = isFunction("getWidgetTouchZone") and centerWidgetVisible()
    widgetMissingScans = 0
    widgetScanAt = os.clock()
    enabled = true
    runStartedAt = os.clock()
    lastTapAt = 0
    chat("Автоугон включён: отдельные касания строго в центре экрана.")
    chat(widgetMonitorActive and "Контроль исчезновения центрального виджета включён." or "Виджет не удалось привязать; действует защитный лимит 75 секунд.")
    chat("Для ручной остановки повтори /ugon.")
end

function main()
    if type(wait) ~= "function" then
        print("[UGON] NeoMLoader wait() API is unavailable.")
        return
    end

    -- The NeoMLoader installer itself waits for the SAMP bridge before
    -- registering commands; follow that same runtime contract.
    while type(isSampAvailable) ~= "function" or not isSampAvailable() do
        wait(250)
    end

    if type(sampRegisterChatCommand) ~= "function" then
        chat("Не найден sampRegisterChatCommand. Проверьте загрузку NeoMLoader.")
        return
    end

    runtimeReady = true

    sampRegisterChatCommand("ugon", function()
        toggleAutoTheft()
    end)

    sampRegisterChatCommand("ugonreport", function()
        printRuntimeReport()
    end)

    sampRegisterChatCommand("ugoninspect", function()
        inspectCenterTextdraws()
    end)

    chat("Загружен для NeoMLoader v" .. VERSION .. ".")
    chat("/ugon — автоугон по центру; повтори /ugon для остановки; /ugonreport — API.")

    while true do
        wait(50)
        if not runtimeReady then
            break
        end

        if enabled and type(sampIsAvailable) == "function" and not sampIsAvailable() then
            enabled = false
            resetTarget()
            chat("Связь с SAMP потеряна. Режим выключен.")
        elseif enabled then
            processAutoTheft()
        end
    end
end
