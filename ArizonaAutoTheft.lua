script_name("Arizona AutoTheft")
script_author("Liberium")
script_version("0.1.0")

local autoTheftEnabled = false

local function notify(message, color)
    if type(sampAddChatMessage) == "function" then
        sampAddChatMessage("[UGON] " .. message, color or 0x7FE7FF)
    end
end

function main()
    repeat wait(250) until isSampAvailable()

    sampRegisterChatCommand("ugon", function()
        autoTheftEnabled = not autoTheftEnabled

        if autoTheftEnabled then
            notify("Автоугон включён. Ожидаю интерфейс взлома...")
        else
            notify("Автоугон выключен.")
        end
    end)

    notify("Загружен. Команда /ugon — включить/выключить.")

    while true do
        wait(250)

        -- TODO: Подключить обработчик мини-игры после изучения реального
        -- CEF/UI-события Arizona Mobile. Не эмулируем нажатия вслепую.
        if autoTheftEnabled then
            -- Пока только режим ожидания интерфейса взлома.
        end
    end
end
