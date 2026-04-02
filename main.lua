local WidgetContainer = require("ui/widget/container/widgetcontainer")
local UIManager = require("ui/uimanager")
local DataStorage = require("datastorage")
local _ = require("gettext")

local registry = require("games/registry")

local CardGames = WidgetContainer:extend{
    name = "cardgames",
    is_doc_only = false,
}

function CardGames:init()
    self.ui.menu:registerToMainMenu(self)
end

function CardGames:addToMainMenu(menu_items)
    menu_items.cardgames = {
        text = _("Card Games"),
        sorting_hint = "tools",
        callback = function()
            self:showGameMenu()
        end,
    }
end

function CardGames:showGameMenu()
    local ButtonDialog = require("ui/widget/buttondialog")

    local buttons = {}
    for _, game_info in ipairs(registry) do
        -- Check if a saved game exists
        local save_path = DataStorage:getSettingsDir() .. "/cardgames_save_" .. game_info.id .. ".lua"
        local label = game_info.name

        -- Check for legacy Klondike save
        if game_info.id == "klondike" then
            local legacy_path = DataStorage:getSettingsDir() .. "/solitaire_save.lua"
            local f = io.open(save_path, "r")
            if f then
                f:close()
                label = label .. " [resume]"
            else
                f = io.open(legacy_path, "r")
                if f then
                    f:close()
                    label = label .. " [resume]"
                end
            end
        else
            local f = io.open(save_path, "r")
            if f then
                f:close()
                label = label .. " [resume]"
            end
        end

        table.insert(buttons, {
            {
                text = label,
                callback = function()
                    UIManager:close(self._game_menu)
                    self:startGame(game_info)
                end,
            },
        })
    end

    -- Add Close button
    table.insert(buttons, {
        {
            text = _("Close"),
            callback = function()
                UIManager:close(self._game_menu)
            end,
        },
    })

    self._game_menu = ButtonDialog:new{
        title = _("Card Games"),
        buttons = buttons,
    }
    UIManager:show(self._game_menu)
end

function CardGames:startGame(game_info)
    local GameUI = require(game_info.ui_path)
    local game_ui = GameUI:new{
        name = game_info.id .. "_game",
    }
    UIManager:show(game_ui)
end

return CardGames
