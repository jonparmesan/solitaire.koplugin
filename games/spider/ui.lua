local Blitbuffer = require("ffi/blitbuffer")
local InfoMessage = require("ui/widget/infomessage")
local UIManager = require("ui/uimanager")
local DataStorage = require("datastorage")
local LuaSettings = require("luasettings")
local _ = require("gettext")

local BaseGameUI = require("lib/base_game_ui")
local Card = require("lib/card")
local SpiderGame = require("games/spider/game")

local SpiderUI = BaseGameUI:extend{
    name = "spider_ui",
    game_id = "spider",
    game_name = "Spider",
    renderer_cols = 12,
}

function SpiderUI:initGame()
    self.game = SpiderGame:new()
    self.game:setSuitCount(self.suit_count_pref or 4)
end

function SpiderUI:loadSettings()
    self.settings_path = DataStorage:getSettingsDir() .. "/cardgames_settings.lua"
    local ok, settings = pcall(LuaSettings.open, LuaSettings, self.settings_path)
    if ok and settings then
        self.suit_count_pref = settings:readSetting("spider_suit_count") or 4
    else
        self.suit_count_pref = 4
    end
end

function SpiderUI:saveSettings()
    local settings = LuaSettings:open(self.settings_path)
    settings:saveSetting("spider_suit_count", self.suit_count_pref)
    settings:flush()
end

function SpiderUI:getButtons()
    local suit_label = self.game.suit_count .. "S"
    return {
        {
            { text = _("New"), callback = function() self:newGame() end },
            { text = _("Undo"), callback = function() self:undoMove() end, enabled = self.game:canUndo() },
            { text = _("Deal"), callback = function() self:dealCards() end },
            { text = _("Hint"), callback = function() self:showHint() end },
            { text = _(suit_label), callback = function() self:cycleSuitCount() end },
            { text = _("Stats"), callback = function() self:showStats() end },
            { text = _("Close"), callback = function() self:onClose() end },
        },
    }
end

function SpiderUI:getStatusText()
    local time_str = self.game:formatTime()
    local stock_deals = math.floor(#self.game.stock / 10)
    return string.format("Moves: %d  |  Score: %d  |  Deals: %d  |  Time: %s",
        self.game.moves, self.game.score, stock_deals, time_str)
end

function SpiderUI:newGame()
    if self.game_started and not self.game:checkWin() and self.game.moves > 0 then
        self.stats:recordLoss()
    end
    self.game:setSuitCount(self.suit_count_pref)
    self.game:deal()
    self.selected_source = nil
    self.hint_highlight = nil
    self.game_started = false
    self:deleteSave()
    self:refreshUI("partial")
end

function SpiderUI:dealCards()
    if #self.game.stock == 0 then
        UIManager:show(InfoMessage:new{
            text = _("No more cards to deal."),
            timeout = 1,
        })
        return
    end

    -- Check for empty columns
    local has_empty = false
    for i = 1, 10 do
        if #self.game.tableau[i] == 0 then
            has_empty = true
            break
        end
    end

    if has_empty then
        UIManager:show(InfoMessage:new{
            text = _("Fill all empty columns before dealing."),
            timeout = 2,
        })
        return
    end

    if not self.game_started then
        self.game_started = true
    end

    self.game:dealFromStock()
    self:saveGame()
    self:refreshUI("partial")

    if self.game:checkWin() then
        self:showWinMessage()
    end
end

function SpiderUI:cycleSuitCount()
    if self.suit_count_pref == 1 then
        self.suit_count_pref = 2
    elseif self.suit_count_pref == 2 then
        self.suit_count_pref = 4
    else
        self.suit_count_pref = 1
    end
    self.game:setSuitCount(self.suit_count_pref)
    self:saveSettings()

    local names = {[1] = "1 Suit (Easy)", [2] = "2 Suits (Medium)", [4] = "4 Suits (Hard)"}
    UIManager:show(InfoMessage:new{
        text = string.format(_("Next game: %s"), names[self.suit_count_pref]),
        timeout = 1,
    })
    self:refreshUI("partial")
end

function SpiderUI:drawGame(bb, offset_x, offset_y)
    local r = self.renderer
    local y_offset = offset_y + 10

    -- Top row: stock indicator (left), completed sequences count (right)
    self:drawStock(bb, r.margin, y_offset)

    -- Show completed foundations
    local found_x = self.screen_width - r.margin - r.card_width
    for i = #self.game.foundations, 1, -1 do
        local seq = self.game.foundations[i]
        if #seq > 0 then
            r:drawCard(bb, found_x, y_offset, seq[1], false, true)
            found_x = found_x - r.card_spacing * 2
        end
    end

    -- Tableau: 10 columns
    local tableau_y = y_offset + r.card_height + r.margin
    local total_tab_width = 10 * r.card_width + 9 * r.card_spacing
    local tab_start_x = (self.screen_width - total_tab_width) / 2

    for col = 1, 10 do
        local x = tab_start_x + (col - 1) * (r.card_width + r.card_spacing)
        self:drawTableauColumn(bb, x, tableau_y, col)
    end
end

function SpiderUI:drawStock(bb, x, y)
    local r = self.renderer
    table.insert(self.touch_zones, {
        x = x, y = y, w = r.card_width, h = r.card_height,
        type = "stock"
    })

    if #self.game.stock > 0 then
        r:drawCard(bb, x, y, {face_up = false}, false, true)
    else
        r:drawEmptySlot(bb, x, y, nil)
    end
end

function SpiderUI:drawTableauColumn(bb, x, y, col_idx)
    local r = self.renderer
    local column = self.game.tableau[col_idx]

    local is_selected_col = self.selected_source and
        self.selected_source.type == "tableau" and
        self.selected_source.index == col_idx
    local is_hint_from = self.hint_highlight and self.hint_highlight.from == col_idx
    local is_hint_to = self.hint_highlight and self.hint_highlight.to == col_idx

    if #column == 0 then
        table.insert(self.touch_zones, {
            x = x, y = y, w = r.card_width, h = r.card_height,
            type = "tableau", index = col_idx, card_pos = 1
        })
        if is_hint_to then
            bb:paintRect(x, y, r.card_width, r.card_height, Blitbuffer.COLOR_GRAY)
        end
        r:drawEmptySlot(bb, x, y, nil)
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

function SpiderUI:onTap(arg, ges)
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
        self:dealCards()
        return true
    end

    if zone.type == "tableau" then
        if self.selected_source then
            local success = false
            if self.selected_source.type == "tableau" then
                if self.selected_source.index ~= zone.index then
                    success = self.game:moveToTableau(
                        self.selected_source.index,
                        self.selected_source.card_pos,
                        zone.index)
                end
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
                    -- Validate it's a valid run from this position
                    if self.game:isValidRun(zone.index, card_pos) then
                        self.selected_source = {
                            type = "tableau",
                            index = zone.index,
                            card_pos = card_pos,
                        }
                    end
                end
            end
        end
        self:refreshUI()
        return true
    end

    return true
end

function SpiderUI:onHold(arg, ges)
    self.selected_source = nil
    self:refreshUI()
    return true
end

return SpiderUI
