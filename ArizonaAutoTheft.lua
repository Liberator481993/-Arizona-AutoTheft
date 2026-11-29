-- Arizona AutoTheft for NeoMLoader
-- Target: NeoMLoader v1.0.70 / MLoader.lua v0.2.3
-- Uses the MoonLoader compatibility surface exposed by NeoMLoader.
-- This build intentionally does NOT inject blind screen taps.
script_name("Arizona AutoTheft [NeoMLoader]")
script_author("Liberium")
script_version("0.1.1")

local VERSION = "0.1.1"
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
    add("wait", isFunction("wait"))
    add("ffi", safeRequire("ffi") ~= nil)
    add("mimgui", safeRequire("mimgui") ~= nil)
    add("luajava", isValue("luajava") or safeRequire("luajava") ~= nil)
    add("widgets", isValue("widgets") or safeRequire("widgets") ~= nil)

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

local function toggleAutoTheft()
    enabled = not enabled

    if enabled then
        chat("Режим включён. Ожидаю подтверждённый обработчик кнопки мини-игры.")
        chat("Никаких случайных нажатий и кнопки отмены скрипт не отправляет.")
    else
        chat("Режим выключен.")
    end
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

    chat("Загружен для NeoMLoader v" .. VERSION .. ".")
    chat("/ugon — вкл/выкл режим автоугона; /ugonreport — отчёт API.")

    while true do
        wait(500)
        if not runtimeReady then
            break
        end

        -- Deliberately no tap loop until the actual NeoMLoader touch/textdraw
        -- interface and the theft button's identity are established.
        -- This prevents accidental presses on Cancel or other game controls.
        if enabled and type(sampIsAvailable) == "function" and not sampIsAvailable() then
            enabled = false
            chat("Связь с SAMP потеряна. Режим выключен.")
        end
    end
end
