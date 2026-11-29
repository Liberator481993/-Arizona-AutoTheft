-- Arizona AutoTheft for NeoMLoader
-- Version 0.4.0: NeoMLoader native MultiTouch backend
-- Target: NeoMLoader v1.0.70 / MLoader.lua v0.2.3
-- Uses the MoonLoader compatibility surface exposed by NeoMLoader.
-- Sends discrete native MultiTouch DOWN/UP events at the exact screen center only.
script_name("Arizona AutoTheft [NeoMLoader]")
script_author("Liberium")
script_version("0.4.0")

local VERSION = "0.4.0"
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
    add("luajava (not required)", isValue("luajava") or safeRequire("luajava") ~= nil)
    add("widgets", isValue("widgets") or safeRequire("widgets") ~= nil)
    add("ffi native MultiTouch", safeRequire("ffi") ~= nil)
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

-- NeoMLoader native MultiTouch backend.
-- Ported from the user's SawmillBot Neo implementation; no luajava dependency.
local ffiLib = safeRequire("ffi")
local bitLib = safeRequire("bit")
local nativeTouch = nil
local nativeTouchAddress = nil
local nativeTouchLastScan = 0
local nativeTouchScanInterval = 5
local nativeTouchError = nil

local function resolveNativeMultiTouchAddress()
    if not ffiLib or not bitLib then
        return nil, "ffi/bit modules unavailable"
    end
    local okAbi, is64 = pcall(ffiLib.abi, "64bit")
    if not okAbi or not is64 then
        return nil, "64-bit ARM runtime required by NeoMLoader MultiTouch backend"
    end

    local TOUCH_PAT = {
        0xA9BB7BFD, 0xF9000BF9, 0xA9025FF8, 0xA90357F6,
        0xA9044FF4, 0x910003FD, 0x52800308, false, false,
        0x2A0303F3, 0x9BA82418, 0x2A0203F4, 0x2A0103F6
    }

    local function rd16(a) return ffiLib.cast("uint16_t*", a)[0] end
    local function rd32(a) return ffiLib.cast("uint32_t*", a)[0] end
    local function rd64(a) return tonumber(ffiLib.cast("uint64_t*", a)[0]) end
    local function sx(v, n)
        if v >= 2 ^ (n - 1) then return v - 2 ^ n end
        return v
    end

    local function readMaps()
        local f = io.open("/proc/self/maps", "r")
        if not f then return {} end
        local maps = {}
        for line in f:lines() do
            local first, last, perms, offset = line:match("^(%x+)%-(%x+)%s+(%S+)%s+(%x+)")
            if first and (line:find("libag-client.so", 1, true) or line:find("libGTASA.so", 1, true)) then
                maps[#maps + 1] = {
                    start = tonumber(first, 16),
                    finish = tonumber(last, 16),
                    executable = perms:sub(3, 3) == "x",
                    offset = tonumber(offset, 16)
                }
            end
        end
        f:close()
        return maps
    end

    local function elfSymbol(base, wantedName)
        local phoff = rd64(base + 0x20)
        local phnum = rd16(base + 0x38)
        local phent = rd16(base + 0x36)
        local dynamic
        for i = 0, phnum - 1 do
            local entry = base + phoff + i * phent
            if rd32(entry) == 2 then
                dynamic = base + rd64(entry + 16)
                break
            end
        end
        if not dynamic then return nil end

        local symtab, strtab, hash
        local cursor = dynamic
        for _ = 1, 4096 do
            local tag, value = rd64(cursor), rd64(cursor + 8)
            if tag == 0 then break end
            if value < base then value = value + base end
            if tag == 6 then symtab = value
            elseif tag == 5 then strtab = value
            elseif tag == 0x6ffffef5 then hash = value end
            cursor = cursor + 16
        end
        if not (symtab and strtab and hash) then return nil end

        local buckets = rd32(hash)
        local symbolOffset = rd32(hash + 4)
        local bloomSize = rd32(hash + 8)
        if buckets < 1 or buckets > 100000 or bloomSize < 1 or bloomSize > 100000 then return nil end
        local bucketBase = hash + 16 + bloomSize * 8
        local chainBase = bucketBase + buckets * 4
        local maxSymbol = 0
        for i = 0, buckets - 1 do
            local value = rd32(bucketBase + i * 4)
            if value > maxSymbol then maxSymbol = value end
        end
        if maxSymbol < symbolOffset then return nil end
        local chainIndex = maxSymbol - symbolOffset
        while chainIndex < 200000 and bitLib.band(rd32(chainBase + chainIndex * 4), 1) == 0 do
            chainIndex = chainIndex + 1
        end
        local symbolCount = math.min(chainIndex + 1, 200000)
        for i = 0, symbolCount - 1 do
            local entry = symtab + i * 24
            local nameOffset = rd32(entry)
            if nameOffset ~= 0 then
                local name = ffiLib.string(ffiLib.cast("char*", strtab + nameOffset))
                if name == wantedName then
                    return base + rd64(entry + 8)
                end
            end
        end
        return nil
    end

    local function followJniStub(fn)
        local literalAddress
        for i = 0, 79 do
            local instruction = rd32(fn + i * 4)
            if bitLib.band(instruction, 0x9F000000) == bitLib.tobit(0x10000000) then
                local imm = bitLib.bor(
                    bitLib.lshift(bitLib.band(bitLib.rshift(instruction, 5), 0x7FFFF), 2),
                    bitLib.band(bitLib.rshift(instruction, 29), 3)
                )
                literalAddress = fn + i * 4 + sx(imm, 21)
                break
            end
        end
        if not literalAddress then return nil end

        for _ = 1, 4 do
            local instruction = rd32(literalAddress)
            if bitLib.band(instruction, 0xFC000000) == bitLib.tobit(0x14000000) then
                literalAddress = literalAddress + sx(bitLib.band(instruction, 0x3FFFFFF), 26) * 4
            else
                break
            end
        end

        for i = 1, 299 do
            local instruction = rd32(literalAddress + i * 4)
            if bitLib.band(instruction, 0xFC000000) == bitLib.tobit(0x94000000) then
                local previous = bitLib.band(rd32(literalAddress + i * 4 - 4), 0xFFFFFC1F)
                if previous == 0x1E380003 or previous == 0x1E780003 then
                    return literalAddress + i * 4 + sx(bitLib.band(instruction, 0x3FFFFFF), 26) * 4
                end
            end
        end
        return nil
    end

    local function validPrologue(address)
        return bitLib.band(rd32(address), 0xFFC07FFF) == bitLib.tobit(0xA9807BFD)
    end

    local function scanKnownPattern(maps)
        for _, map in ipairs(maps) do
            if map.executable then
                local address = map.start
                while address + #TOUCH_PAT * 4 <= map.finish do
                    if rd32(address) == TOUCH_PAT[1] then
                        local matches = true
                        for i = 2, #TOUCH_PAT do
                            local expected = TOUCH_PAT[i]
                            if expected and rd32(address + (i - 1) * 4) ~= expected then
                                matches = false
                                break
                            end
                        end
                        if matches then return address end
                    end
                    address = address + 4
                end
            end
        end
        return nil
    end

    local maps = readMaps()
    if #maps == 0 then return nil, "game libraries not mapped/readable" end

    for _, map in ipairs(maps) do
        if map.offset == 0 then
            local ok, address = pcall(function()
                if rd32(map.start) ~= 0x464C457F then return nil end
                local jni = elfSymbol(map.start, "Java_com_arizona_game_natives_MultiTouch")
                return jni and followJniStub(jni) or nil
            end)
            if ok and type(address) == "number" and address > 0 then
                local valid, prologue = pcall(validPrologue, address)
                if valid and prologue then return address end
            end
        end
    end

    local ok, address = pcall(scanKnownPattern, maps)
    if ok and type(address) == "number" and address > 0 then
        local valid, prologue = pcall(validPrologue, address)
        if valid and prologue then return address end
    end
    return nil, "MultiTouch native handler not found in loaded game libraries"
end

local function resolveNativeTouch(force)
    if nativeTouch and type(nativeTouch) == "cdata" then return true end
    local now = os.clock()
    if not force and now < nativeTouchLastScan + nativeTouchScanInterval then
        return false, nativeTouchError or "native scan cooldown"
    end
    nativeTouchLastScan = now

    local ok, address, err = pcall(resolveNativeMultiTouchAddress)
    if not ok then
        nativeTouchError = "native scan error: " .. tostring(address)
        return false, nativeTouchError
    end
    if type(address) ~= "number" or address <= 0 then
        nativeTouchError = tostring(err or "MultiTouch handler not found")
        return false, nativeTouchError
    end

    local castOk, pointer = pcall(ffiLib.cast, "void(*)(int, int, int, int)", address)
    if not castOk or type(pointer) ~= "cdata" then
        nativeTouchError = "could not bind native MultiTouch function"
        return false, nativeTouchError
    end

    nativeTouchAddress = address
    nativeTouch = pointer
    nativeTouchError = nil
    return true
end

-- MultiTouch action values follow Android MotionEvent: 0=DOWN, 1=UP.
-- Finger 1 is reserved for this short tap; only the screen center is targeted.
local function sendCenterTap()
    local ready, resolveError = resolveNativeTouch(false)
    if not ready then return false, resolveError end

    local sw, sh = centerBounds()
    if type(sw) ~= "number" or type(sh) ~= "number" or sw < 100 or sh < 100 then
        return false, "invalid game viewport"
    end
    local x, y = math.floor(sw * 0.5), math.floor(sh * 0.5)
    if x < sw * 0.45 or x > sw * 0.55 then
        return false, "center X safety check failed"
    end

    local downOk, downError = pcall(nativeTouch, 1, 0, x, y)
    if not downOk then
        nativeTouch = nil
        nativeTouchAddress = nil
        nativeTouchError = "MultiTouch DOWN failed: " .. tostring(downError)
        return false, nativeTouchError
    end

    wait(65)

    local upOk, upError = pcall(nativeTouch, 1, 1, x, y)
    if not upOk then
        -- Attempt one release before disabling the possibly stale pointer.
        pcall(nativeTouch, 1, 1, x, y)
        nativeTouch = nil
        nativeTouchAddress = nil
        nativeTouchError = "MultiTouch UP failed: " .. tostring(upError)
        return false, nativeTouchError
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
                    if math.abs(x) <= 1 and math.abs(y) <= 1 then
                        x, z = x * sw, z * sw
                        y, q = y * sh, q * sh
                    elseif x <= 640 and y <= 448 and sw > 1000 then
                        x, z = x * sw / 640, z * sw / 640
                        y, q = y * sh / 448, q * sh / 448
                    end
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
                nativeTouch = nil
                nativeTouchAddress = nil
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
        nativeTouch = nil
        nativeTouchAddress = nil
        chat("Режим выключен.")
        return
    end

    local ready, err = resolveNativeTouch(true)
    if not ready then
        chat("NeoMLoader MultiTouch недоступен: " .. tostring(err))
        chat("Автонажатия не запускались.")
        return
    end
    widgetMonitorActive = isFunction("getWidgetTouchZone") and centerWidgetVisible()
    widgetMissingScans = 0
    widgetScanAt = os.clock()
    enabled = true
    runStartedAt = os.clock()
    lastTapAt = 0
    chat("Автоугон включён: нативные MultiTouch-нажатия строго в центре экрана.")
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
