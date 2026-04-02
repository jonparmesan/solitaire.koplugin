local Blitbuffer = require("ffi/blitbuffer")
local ButtonTable = require("ui/widget/buttontable")
local CenterContainer = require("ui/widget/container/centercontainer")
local Device = require("device")
local FrameContainer = require("ui/widget/container/framecontainer")
local Geom = require("ui/geometry")
local GestureRange = require("ui/gesturerange")
local InfoMessage = require("ui/widget/infomessage")
local InputContainer = require("ui/widget/container/inputcontainer")
local TextWidget = require("ui/widget/textwidget")
local UIManager = require("ui/uimanager")
local VerticalGroup = require("ui/widget/verticalgroup")
local WidgetContainer = require("ui/widget/container/widgetcontainer")
local DataStorage = require("datastorage")
local LuaSettings = require("luasettings")
local Screen = Device.screen
local _ = require("gettext")

local CardRenderer = require("lib/card_renderer")
local Stats = require("lib/stats")

local BaseGameUI = InputContainer:extend{
    name = "base_game_ui",
    modal = true,
    covers_fullscreen = true,
    -- Subclasses must set these
    game_id = nil,
    game_name = "Card Game",
    renderer_cols = 9,
}

function BaseGameUI:init()
    self.dimen = Screen:getSize()
    self.dpi = Screen:getDPI()
    self.screen_width = self.dimen.w
    self.screen_height = self.dimen.h

    self.status_bar_height = self.screen_height * 0.03
    self.button_bar_height = 50

    -- Card renderer
    self.renderer = CardRenderer:new(self.screen_width, self.screen_height, self.dpi, self.renderer_cols)

    -- Paths
    self.save_path = DataStorage:getSettingsDir() .. "/cardgames_save_" .. self.game_id .. ".lua"
    self.settings_path = DataStorage:getSettingsDir() .. "/cardgames_settings.lua"

    -- Load settings
    self:loadSettings()

    -- Create game instance (subclass must implement)
    self:initGame()

    -- Stats
    self.stats = Stats:new(self.game_id)

    -- Track if current game has had moves
    self.game_started = false

    -- Try to load saved game
    if not self:loadGame() then
        self.game:deal()
    else
        self.game_started = true
    end

    -- Selection state
    self.selected_source = nil
    self.hint_highlight = nil

    -- Touch zones
    self.touch_zones = {}

    -- Input handling
    if Device:isTouchDevice() then
        self.ges_events = {
            Tap = {
                GestureRange:new{
                    ges = "tap",
                    range = self.dimen,
                }
            },
            Hold = {
                GestureRange:new{
                    ges = "hold",
                    range = self.dimen,
                }
            },
        }
    end

    if Device:hasKeys() then
        self.key_events.Close = { { "Back" }, doc = "close game" }
    end

    self:buildUI()
end

-- Subclass must override to create self.game
function BaseGameUI:initGame()
    error("BaseGameUI:initGame() must be overridden")
end

-- Subclass may override
function BaseGameUI:loadSettings()
    -- Default: no settings
end

function BaseGameUI:saveSettings()
    -- Default: no settings
end

function BaseGameUI:saveGame()
    local save_data = self.game:toSaveData()
    local settings = LuaSettings:open(self.save_path)
    settings:saveSetting("game", save_data)
    settings:flush()
end

function BaseGameUI:loadGame()
    local ok, settings = pcall(LuaSettings.open, LuaSettings, self.save_path)
    if not ok or not settings then
        return false
    end
    local save_data = settings:readSetting("game")
    if not save_data then
        return false
    end
    return self.game:fromSaveData(save_data)
end

function BaseGameUI:deleteSave()
    os.remove(self.save_path)
end

-- Subclass must override to return button table definition
function BaseGameUI:getButtons()
    return {
        {
            { text = _("New"), callback = function() self:newGame() end },
            { text = _("Undo"), callback = function() self:undoMove() end, enabled = self.game:canUndo() },
            { text = _("Close"), callback = function() self:onClose() end },
        },
    }
end

function BaseGameUI:getStatusText()
    local time_str = self.game:formatTime()
    return string.format("Moves: %d  |  Score: %d  |  Time: %s",
        self.game.moves, self.game.score, time_str)
end

function BaseGameUI:buildUI()
    self.touch_zones = {}

    local game_area_height = self.screen_height - self.status_bar_height - self.button_bar_height

    local button_bar = ButtonTable:new{
        width = self.screen_width,
        buttons = self:getButtons(),
        show_parent = self,
    }

    self.button_bar_height = button_bar:getSize().h
    game_area_height = self.screen_height - self.status_bar_height - self.button_bar_height

    local status_text = self:getStatusText()

    local status_bar = FrameContainer:new{
        width = self.screen_width,
        height = self.status_bar_height,
        bordersize = 0,
        padding = 5,
        background = Blitbuffer.COLOR_LIGHT_GRAY,
        CenterContainer:new{
            dimen = Geom:new{w = self.screen_width - 10, h = self.status_bar_height - 10},
            TextWidget:new{
                text = status_text,
                face = self.renderer.status_font,
            }
        }
    }

    local game_area = WidgetContainer:new{
        dimen = Geom:new{
            w = self.screen_width,
            h = game_area_height,
        },
    }
    game_area._parent = self
    game_area.paintTo = function(widget, bb, x, y)
        widget._parent:drawGame(bb, x, y)
    end

    self[1] = FrameContainer:new{
        width = self.screen_width,
        height = self.screen_height,
        background = Blitbuffer.COLOR_WHITE,
        bordersize = 0,
        padding = 0,
        VerticalGroup:new{
            align = "left",
            status_bar,
            game_area,
            button_bar,
        }
    }
end

-- Subclass must override
function BaseGameUI:drawGame(bb, offset_x, offset_y)
    error("BaseGameUI:drawGame() must be overridden")
end

function BaseGameUI:findTouchZone(x, y)
    for i = #self.touch_zones, 1, -1 do
        local zone = self.touch_zones[i]
        if x >= zone.x and x <= zone.x + zone.w and
           y >= zone.y and y <= zone.y + zone.h then
            return zone
        end
    end
    return nil
end

-- Subclass must override
function BaseGameUI:onTap(arg, ges)
    return true
end

function BaseGameUI:onHold(arg, ges)
    return true
end

function BaseGameUI:refreshUI(mode)
    self.touch_zones = {}
    self:buildUI()
    UIManager:setDirty(self, mode or "ui")
end

function BaseGameUI:newGame()
    if self.game_started and not self.game:checkWin() and self.game.moves > 0 then
        self.stats:recordLoss()
    end
    self.game:deal()
    self.selected_source = nil
    self.hint_highlight = nil
    self.game_started = false
    self:deleteSave()
    self:refreshUI("partial")
end

function BaseGameUI:undoMove()
    if self.game:undo() then
        self.selected_source = nil
        self.hint_highlight = nil
        self:saveGame()
        self:refreshUI("partial")
    else
        UIManager:show(InfoMessage:new{
            text = _("Nothing to undo."),
            timeout = 1,
        })
    end
end

function BaseGameUI:showHint()
    local hint = self.game:getHint()
    if hint then
        self.hint_highlight = hint
        self:refreshUI()
        UIManager:scheduleIn(2, function()
            self.hint_highlight = nil
            if self[1] then
                self:refreshUI()
            end
        end)
    else
        UIManager:show(InfoMessage:new{
            text = _("No hints available."),
            timeout = 2,
        })
    end
end

function BaseGameUI:autoMove()
    local moved = true
    local total_moves = 0
    while moved and total_moves < 52 do
        moved = self.game:autoMoveToFoundation()
        if moved then
            total_moves = total_moves + 1
        end
    end
    if total_moves > 0 then
        self:saveGame()
    end
    self:refreshUI(total_moves > 0 and "partial" or "ui")
    if self.game:checkWin() then
        self:showWinMessage()
    elseif total_moves == 0 then
        UIManager:show(InfoMessage:new{
            text = _("No cards can be automatically moved to foundations."),
            timeout = 2,
        })
    end
end

function BaseGameUI:showStats()
    local text = self.stats:getStatsText()
    UIManager:show(InfoMessage:new{
        text = text,
        width = math.floor(self.screen_width * 0.8),
    })
end

function BaseGameUI:showLeaderboard()
    local text = self.stats:getLeaderboardText()
    UIManager:show(InfoMessage:new{
        text = text,
        width = math.floor(self.screen_width * 0.8),
    })
end

function BaseGameUI:confirmResetStats()
    local ButtonDialog = require("ui/widget/buttondialog")
    local dialog
    dialog = ButtonDialog:new{
        title = _("Reset Statistics"),
        text = _("Are you sure you want to reset all statistics and leaderboard data? This cannot be undone."),
        buttons = {
            {
                {
                    text = _("Cancel"),
                    callback = function() UIManager:close(dialog) end,
                },
                {
                    text = _("Reset"),
                    callback = function()
                        UIManager:close(dialog)
                        self.stats:reset()
                        UIManager:show(InfoMessage:new{
                            text = _("Statistics have been reset."),
                            timeout = 2,
                        })
                    end,
                },
            },
        },
    }
    UIManager:show(dialog)
end

function BaseGameUI:showWinMessage()
    local elapsed = self.game:getElapsedTime()
    local time_str = self.game:formatTime(elapsed)
    self.game:stopTimer()

    self.stats:recordWin(self.game.score, self.game.moves, elapsed)

    local extra = ""
    local stats_data = self.stats:getGameStats()
    if self.game.score >= (stats_data.best_score or 0) then
        extra = "\n New Best Score!"
    end
    if (stats_data.best_time or 0) == elapsed then
        extra = extra .. "\n New Best Time!"
    end
    if (stats_data.fewest_moves or 0) == self.game.moves then
        extra = extra .. "\n New Fewest Moves!"
    end

    self:deleteSave()
    self.game_started = false

    UIManager:show(InfoMessage:new{
        text = string.format(
            _("Congratulations! You won!\n\nMoves: %d\nScore: %d\nTime: %s%s\n\nWin Streak: %d"),
            self.game.moves, self.game.score, time_str,
            extra, stats_data.current_win_streak or 0
        ),
    })
end

function BaseGameUI:onClose()
    self:saveGame()
    self.game:stopTimer()
    UIManager:close(self)
    return true
end

function BaseGameUI:onCloseWidget()
    UIManager:setDirty(nil, "full")
end

return BaseGameUI
