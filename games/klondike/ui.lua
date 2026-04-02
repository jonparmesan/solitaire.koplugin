local Blitbuffer = require("ffi/blitbuffer")
local InfoMessage = require("ui/widget/infomessage")
local UIManager = require("ui/uimanager")
local DataStorage = require("datastorage")
local LuaSettings = require("luasettings")
local _ = require("gettext")

local BaseGameUI = require("lib/base_game_ui")
local Card = require("lib/card")
local KlondikeGame = require("games/klondike/game")

local KlondikeUI = BaseGameUI:extend{
    name = "klondike_ui",
    game_id = "klondike",
    game_name = "Klondike",
    renderer_cols = 9,
}

function KlondikeUI:initGame()
    self.game = KlondikeGame:new()
    self.game:setDrawMode(self.draw_mode_pref or 1)
end

function KlondikeUI:loadSettings()
    self.settings_path = DataStorage:getSettingsDir() .. "/cardgames_settings.lua"
    local ok, settings = pcall(LuaSettings.open, LuaSettings, self.settings_path)
    if ok and settings then
        self.draw_mode_pref = settings:readSetting("klondike_draw_mode") or 1
    else
        self.draw_mode_pref = 1
    end

    -- Migration: check for legacy save file
    local new_save = DataStorage:getSettingsDir() .. "/cardgames_save_klondike.lua"
    local old_save = DataStorage:getSettingsDir() .. "/solitaire_save.lua"
    local f = io.open(new_save, "r")
    if not f then
        local old_f = io.open(old_save, "r")
        if old_f then
            old_f:close()
            self.save_path = old_save
        end
    else
        f:close()
    end
end

function KlondikeUI:saveSettings()
    local settings = LuaSettings:open(self.settings_path)
    settings:saveSetting("klondike_draw_mode", self.draw_mode_pref)
    settings:flush()
end

function KlondikeUI:getButtons()
    local draw_mode_label = self.game.draw_mode == 3 and "D3" or "D1"
    return {
        {
            { text = _("New"), callback = function() self:newGame() end },
            { text = _("Undo"), callback = function() self:undoMove() end, enabled = self.game:canUndo() },
            { text = _("Hint"), callback = function() self:showHint() end },
            { text = _("Auto"), callback = function() self:autoMove() end },
            { text = _(draw_mode_label), callback = function() self:toggleDrawMode() end },
            { text = _("Stats"), callback = function() self:showStats() end },
            { text = _("Top"), callback = function() self:showLeaderboard() end },
            { text = _("Close"), callback = function() self:onClose() end },
        },
    }
end

function KlondikeUI:newGame()
    if self.game_started and not self.game:checkWin() and self.game.moves > 0 then
        self.stats:recordLoss()
    end
    self.game:deal()
    self.game:setDrawMode(self.draw_mode_pref)
    self.selected_source = nil
    self.hint_highlight = nil
    self.game_started = false
    self:deleteSave()
    self:refreshUI("partial")
end

function KlondikeUI:toggleDrawMode()
    if self.game.draw_mode == 1 then
        self.draw_mode_pref = 3
    else
        self.draw_mode_pref = 1
    end
    self.game:setDrawMode(self.draw_mode_pref)
    self:saveSettings()
    self:saveGame()

    local mode_name = self.draw_mode_pref == 3 and "Draw 3" or "Draw 1"
    UIManager:show(InfoMessage:new{
        text = string.format(_("Switched to %s mode"), mode_name),
        timeout = 1,
    })
    self:refreshUI("partial")
end

function KlondikeUI:drawGame(bb, offset_x, offset_y)
    local r = self.renderer
    local y_offset = offset_y + 10

    self:drawStock(bb, r.margin, y_offset)
    self:drawWaste(bb, r.margin + r.card_width + r.card_spacing, y_offset)

    local foundation_start_x = self.screen_width - (4 * r.card_width) - (3 * r.card_spacing) - r.margin
    for f = 1, 4 do
        local x = foundation_start_x + (f - 1) * (r.card_width + r.card_spacing)
        self:drawFoundation(bb, x, y_offset, f)
    end

    local tableau_y = y_offset + r.card_height + r.margin
    local total_tableau_width = 7 * r.card_width + 6 * r.card_spacing
    local tableau_start_x = (self.screen_width - total_tableau_width) / 2

    for col = 1, 7 do
        local x = tableau_start_x + (col - 1) * (r.card_width + r.card_spacing)
        self:drawTableauColumn(bb, x, tableau_y, col)
    end
end

function KlondikeUI:drawStock(bb, x, y)
    local r = self.renderer
    table.insert(self.touch_zones, {
        x = x, y = y, w = r.card_width, h = r.card_height,
        type = "stock"
    })

    if #self.game.stock > 0 then
        r:drawCard(bb, x, y, {face_up = false}, false, true)
    else
        r:drawEmptySlot(bb, x, y, "↺")
    end
end

function KlondikeUI:drawWaste(bb, x, y)
    local r = self.renderer
    local is_selected = self.selected_source and self.selected_source.type == "waste"
    local is_hint = self.hint_highlight and
        (self.hint_highlight.type == "waste_to_foundation" or
         self.hint_highlight.type == "waste_to_tableau")

    local waste = self.game.waste
    local waste_count = #waste

    if waste_count == 0 then
        table.insert(self.touch_zones, {
            x = x, y = y, w = r.card_width, h = r.card_height,
            type = "waste"
        })
        r:drawEmptySlot(bb, x, y, nil)
        return
    end

    if self.game.draw_mode == 3 and waste_count > 1 then
        local show_count = math.min(3, waste_count)
        local start_idx = waste_count - show_count + 1
        for i = 0, show_count - 1 do
            local card_idx = start_idx + i
            local card = waste[card_idx]
            local card_x = x + i * r.waste_fan_offset
            local is_top = (i == show_count - 1)
            local highlight = is_top and (is_selected or is_hint)
            if is_top then
                table.insert(self.touch_zones, {
                    x = card_x, y = y, w = r.card_width, h = r.card_height,
                    type = "waste"
                })
            end
            r:drawCard(bb, card_x, y, card, highlight, is_top, true)
        end
    else
        table.insert(self.touch_zones, {
            x = x, y = y, w = r.card_width, h = r.card_height,
            type = "waste"
        })
        r:drawCard(bb, x, y, waste[waste_count], is_selected or is_hint, true)
    end
end

function KlondikeUI:drawFoundation(bb, x, y, foundation_idx)
    local r = self.renderer
    table.insert(self.touch_zones, {
        x = x, y = y, w = r.card_width, h = r.card_height,
        type = "foundation", index = foundation_idx
    })

    local foundation = self.game.foundations[foundation_idx]
    local is_hint = self.hint_highlight and self.hint_highlight.foundation == foundation_idx

    if #foundation > 0 then
        r:drawCard(bb, x, y, foundation[#foundation], is_hint, true)
    else
        r:drawEmptySlot(bb, x, y, Card.SUITS[foundation_idx].symbol)
    end
end

function KlondikeUI:drawTableauColumn(bb, x, y, col_idx)
    local r = self.renderer
    local column = self.game.tableau[col_idx]

    local is_selected_col = self.selected_source and
        self.selected_source.type == "tableau" and
        self.selected_source.index == col_idx
    local is_hint_from = self.hint_highlight and self.hint_highlight.from == col_idx
    local is_hint_to = self.hint_highlight and
        (self.hint_highlight.to == col_idx or self.hint_highlight.tableau == col_idx)

    if #column == 0 then
        table.insert(self.touch_zones, {
            x = x, y = y, w = r.card_width, h = r.card_height,
            type = "tableau", index = col_idx, card_pos = 1
        })
        if is_hint_to then
            bb:paintRect(x, y, r.card_width, r.card_height, Blitbuffer.COLOR_GRAY)
        end
        r:drawEmptySlot(bb, x, y, "K")
    else
        for i, card in ipairs(column) do
            local card_y = y + (i - 1) * r.stack_offset
            local card_height = (i == #column) and r.card_height or r.stack_offset

            local is_card_selected = is_selected_col and i >= self.selected_source.card_pos
            local is_card_hint = (is_hint_from and self.hint_highlight.card_idx and
                i >= self.hint_highlight.card_idx) or (is_hint_to and i == #column)

            table.insert(self.touch_zones, {
                x = x, y = card_y, w = r.card_width, h = card_height,
                type = "tableau", index = col_idx, card_pos = i
            })

            local is_top = (i == #column)
            r:drawCard(bb, x, card_y, card, is_card_selected or is_card_hint, is_top)
        end
    end
end

function KlondikeUI:onTap(arg, ges)
    local pos = ges.pos
    local zone = self:findTouchZone(pos.x, pos.y)

    if not zone then
        self.selected_source = nil
        self:refreshUI()
        return true
    end

    self.hint_highlight = nil

    if not self.game_started then
        self.game_started = true
    end

    if zone.type == "stock" then
        self.selected_source = nil
        self.game:drawFromStock()
        self:saveGame()
        self:refreshUI()
        return true
    end

    if zone.type == "waste" then
        if self.selected_source then
            self.selected_source = nil
        else
            if #self.game.waste > 0 then
                self.selected_source = {type = "waste"}
            end
        end
        self:refreshUI()
        return true
    end

    if zone.type == "foundation" then
        if self.selected_source then
            local success = false
            if self.selected_source.type == "waste" then
                success = self.game:moveToFoundation("waste", nil, zone.index)
            elseif self.selected_source.type == "tableau" then
                local col = self.game.tableau[self.selected_source.index]
                if self.selected_source.card_pos == #col then
                    success = self.game:moveToFoundation("tableau",
                        self.selected_source.index, zone.index)
                end
            end
            self.selected_source = nil
            if success then
                self:saveGame()
                if self.game:checkWin() then
                    self:showWinMessage()
                end
            end
        end
        self:refreshUI()
        return true
    end

    if zone.type == "tableau" then
        if self.selected_source then
            local success = false
            if self.selected_source.type == "waste" then
                success = self.game:moveToTableau("waste", nil, nil, zone.index)
            elseif self.selected_source.type == "tableau" then
                if self.selected_source.index ~= zone.index then
                    success = self.game:moveToTableau("tableau",
                        self.selected_source.index,
                        self.selected_source.card_pos,
                        zone.index)
                end
            elseif self.selected_source.type == "foundation" then
                success = self.game:moveToTableau("foundation",
                    self.selected_source.index, nil, zone.index)
            end
            self.selected_source = nil
            if success then
                self:saveGame()
                if self.game:checkWin() then
                    self:showWinMessage()
                end
            end
        else
            local col = self.game.tableau[zone.index]
            if #col > 0 then
                local card_pos = zone.card_pos
                if col[card_pos] and col[card_pos].face_up then
                    self.selected_source = {
                        type = "tableau",
                        index = zone.index,
                        card_pos = card_pos
                    }
                end
            end
        end
        self:refreshUI()
        return true
    end

    return true
end

function KlondikeUI:onHold(arg, ges)
    local pos = ges.pos
    local zone = self:findTouchZone(pos.x, pos.y)

    if zone then
        if zone.type == "waste" and #self.game.waste > 0 then
            local card = self.game.waste[#self.game.waste]
            for f = 1, 4 do
                if self.game:canPlaceOnFoundation(card, f) then
                    self.game:moveToFoundation("waste", nil, f)
                    self:saveGame()
                    if self.game:checkWin() then
                        self:showWinMessage()
                    end
                    break
                end
            end
        elseif zone.type == "tableau" then
            local col = self.game.tableau[zone.index]
            if #col > 0 then
                local card = col[#col]
                if card.face_up then
                    for f = 1, 4 do
                        if self.game:canPlaceOnFoundation(card, f) then
                            self.game:moveToFoundation("tableau", zone.index, f)
                            self:saveGame()
                            if self.game:checkWin() then
                                self:showWinMessage()
                            end
                            break
                        end
                    end
                end
            end
        end
    end

    self.selected_source = nil
    self:refreshUI()
    return true
end

return KlondikeUI
