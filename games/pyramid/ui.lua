local Blitbuffer = require("ffi/blitbuffer")
local UIManager = require("ui/uimanager")
local InfoMessage = require("ui/widget/infomessage")
local _ = require("gettext")

local BaseGameUI = require("lib/base_game_ui")
local Card = require("lib/card")
local PyramidGame = require("games/pyramid/game")

local PyramidUI = BaseGameUI:extend{
    name = "pyramid_ui",
    game_id = "pyramid",
    game_name = "Pyramid",
    renderer_cols = 10,
}

function PyramidUI:initGame()
    self.game = PyramidGame:new()
end

function PyramidUI:getButtons()
    return {
        {
            { text = _("New"), callback = function() self:newGame() end },
            { text = _("Undo"), callback = function() self:undoMove() end, enabled = self.game:canUndo() },
            { text = _("Hint"), callback = function() self:showHint() end },
            { text = _("Stats"), callback = function() self:showStats() end },
            { text = _("Top"), callback = function() self:showLeaderboard() end },
            { text = _("Close"), callback = function() self:onClose() end },
        },
    }
end

function PyramidUI:getStatusText()
    local time_str = self.game:formatTime()
    local remaining = 0
    for i = 1, 28 do
        if self.game.pyramid[i] then remaining = remaining + 1 end
    end
    return string.format("Moves: %d  |  Score: %d  |  Left: %d  |  Time: %s",
        self.game.moves, self.game.score, remaining, time_str)
end

function PyramidUI:getCardPosition(idx, r)
    local row = self.game:getRow(idx)
    local row_start = self.game:getRowStart(row)
    local pos_in_row = idx - row_start

    local cw = r.card_width
    local row_h = math.floor(r.card_height * 0.35)
    local half_w = math.floor(cw / 2)

    -- Center each row; row n has n cards with half-card offsets
    local row_width = row * cw + (row - 1) * math.floor(r.card_spacing / 3)
    local start_x = (self.screen_width - row_width) / 2

    -- Each subsequent row shifts half a card width to the left
    local card_spacing = cw + math.floor(r.card_spacing / 3)
    local x = start_x + pos_in_row * card_spacing

    local y = (row - 1) * row_h

    return x, y
end

function PyramidUI:drawGame(bb, offset_x, offset_y)
    local r = self.renderer
    local y_base = offset_y + 10

    -- Draw pyramid
    for i = 1, 28 do
        if self.game.pyramid[i] then
            local px, py = self:getCardPosition(i, r)
            py = py + y_base

            local card = self.game.pyramid[i]
            local is_selected = self.game.selected_idx == i
            local is_hint = self.hint_highlight and
                (self.hint_highlight.idx == i or
                 self.hint_highlight.idx1 == i or
                 self.hint_highlight.idx2 == i)
            local playable = self.game:isUncovered(i)

            table.insert(self.touch_zones, {
                x = px, y = py, w = r.card_width, h = r.card_height,
                type = "pyramid", index = i
            })

            r:drawCard(bb, px, py, card, is_selected or is_hint, playable)
        end
    end

    -- Stock and waste below pyramid
    local bottom_y = y_base + math.floor(r.card_height * 0.35) * 6 + r.card_height + r.margin

    self:drawStock(bb, r.margin, bottom_y)
    self:drawWaste(bb, r.margin + r.card_width + r.card_spacing, bottom_y)
end

function PyramidUI:drawStock(bb, x, y)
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

function PyramidUI:drawWaste(bb, x, y)
    local r = self.renderer
    local is_selected = self.game.selected_waste
    local is_hint = self.hint_highlight and
        (self.hint_highlight.type == "pair_waste" or self.hint_highlight.type == "king_waste")

    table.insert(self.touch_zones, {
        x = x, y = y, w = r.card_width, h = r.card_height,
        type = "waste"
    })

    if #self.game.waste > 0 then
        r:drawCard(bb, x, y, self.game.waste[#self.game.waste], is_selected or is_hint, true)
    else
        r:drawEmptySlot(bb, x, y, nil)
    end
end

function PyramidUI:onTap(arg, ges)
    local pos = ges.pos
    local zone = self:findTouchZone(pos.x, pos.y)

    if not zone then
        self.game.selected_idx = nil
        self.game.selected_waste = false
        self:refreshUI()
        return true
    end

    self.hint_highlight = nil

    if not self.game_started then
        self.game_started = true
    end

    if zone.type == "stock" then
        self.game.selected_idx = nil
        self.game.selected_waste = false
        if not self.game:drawFromStock() then
            UIManager:show(InfoMessage:new{
                text = _("No more cards in stock."),
                timeout = 1,
            })
        else
            self:saveGame()
        end
        self:refreshUI()
        return true
    end

    if zone.type == "waste" then
        if #self.game.waste > 0 then
            local waste_card = self.game.waste[#self.game.waste]

            -- If a pyramid card is selected, try pairing
            if self.game.selected_idx then
                local success = self.game:removePair("pyramid", self.game.selected_idx, "waste", nil)
                self.game.selected_idx = nil
                self.game.selected_waste = false
                if success then
                    self:saveGame()
                    if self.game:checkWin() then self:showWinMessage() end
                end
            -- King on waste? Remove it
            elseif waste_card.rank == 13 then
                self.game:removeKing("waste", nil)
                self.game.selected_waste = false
                self:saveGame()
            else
                -- Toggle waste selection
                self.game.selected_waste = not self.game.selected_waste
                self.game.selected_idx = nil
            end
        end
        self:refreshUI()
        return true
    end

    if zone.type == "pyramid" then
        local idx = zone.index
        local card = self.game.pyramid[idx]
        if not card or not self.game:isUncovered(idx) then
            self:refreshUI()
            return true
        end

        -- King? Remove solo
        if card.rank == 13 then
            self.game:removeKing("pyramid", idx)
            self.game.selected_idx = nil
            self.game.selected_waste = false
            self:saveGame()
            if self.game:checkWin() then self:showWinMessage() end
            self:refreshUI()
            return true
        end

        -- If waste is selected, try pairing
        if self.game.selected_waste then
            local success = self.game:removePair("pyramid", idx, "waste", nil)
            self.game.selected_idx = nil
            self.game.selected_waste = false
            if success then
                self:saveGame()
                if self.game:checkWin() then self:showWinMessage() end
            end
            self:refreshUI()
            return true
        end

        -- If another pyramid card is selected, try pairing
        if self.game.selected_idx and self.game.selected_idx ~= idx then
            local success = self.game:removePair("pyramid", self.game.selected_idx, "pyramid", idx)
            self.game.selected_idx = nil
            if success then
                self:saveGame()
                if self.game:checkWin() then self:showWinMessage() end
            end
            self:refreshUI()
            return true
        end

        -- Select/deselect this card
        if self.game.selected_idx == idx then
            self.game.selected_idx = nil
        else
            self.game.selected_idx = idx
            self.game.selected_waste = false
        end
        self:refreshUI()
        return true
    end

    return true
end

function PyramidUI:onHold(arg, ges)
    return true
end

return PyramidUI
