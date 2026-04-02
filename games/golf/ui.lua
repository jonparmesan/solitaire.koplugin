local Blitbuffer = require("ffi/blitbuffer")
local UIManager = require("ui/uimanager")
local InfoMessage = require("ui/widget/infomessage")
local _ = require("gettext")

local BaseGameUI = require("lib/base_game_ui")
local Card = require("lib/card")
local GolfGame = require("games/golf/game")

local GolfUI = BaseGameUI:extend{
    name = "golf_ui",
    game_id = "golf",
    game_name = "Golf",
    renderer_cols = 9,
}

function GolfUI:initGame()
    self.game = GolfGame:new()
end

function GolfUI:getButtons()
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

function GolfUI:getStatusText()
    local time_str = self.game:formatTime()
    local remaining = 0
    for t = 1, 7 do
        remaining = remaining + #self.game.tableau[t]
    end
    return string.format("Moves: %d  |  Score: %d  |  Left: %d  |  Time: %s",
        self.game.moves, self.game.score, remaining, time_str)
end

function GolfUI:drawGame(bb, offset_x, offset_y)
    local r = self.renderer
    local y_offset = offset_y + 10

    -- Stock and waste at top
    self:drawStock(bb, r.margin, y_offset)
    self:drawWaste(bb, r.margin + r.card_width + r.card_spacing, y_offset)

    -- Tableau: 7 columns
    local tableau_y = y_offset + r.card_height + r.margin
    local total_tab_width = 7 * r.card_width + 6 * r.card_spacing
    local tab_start_x = (self.screen_width - total_tab_width) / 2

    for col = 1, 7 do
        local x = tab_start_x + (col - 1) * (r.card_width + r.card_spacing)
        self:drawTableauColumn(bb, x, tableau_y, col)
    end
end

function GolfUI:drawStock(bb, x, y)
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

function GolfUI:drawWaste(bb, x, y)
    local r = self.renderer
    table.insert(self.touch_zones, {
        x = x, y = y, w = r.card_width, h = r.card_height,
        type = "waste"
    })

    if #self.game.waste > 0 then
        r:drawCard(bb, x, y, self.game.waste[#self.game.waste], false, true)
    else
        r:drawEmptySlot(bb, x, y, nil)
    end
end

function GolfUI:drawTableauColumn(bb, x, y, col_idx)
    local r = self.renderer
    local column = self.game.tableau[col_idx]

    local is_hint = self.hint_highlight and self.hint_highlight.tableau == col_idx

    if #column == 0 then
        table.insert(self.touch_zones, {
            x = x, y = y, w = r.card_width, h = r.card_height,
            type = "tableau", index = col_idx, card_pos = 1
        })
        r:drawEmptySlot(bb, x, y, nil)
    else
        for i, card in ipairs(column) do
            local card_y = y + (i - 1) * r.stack_offset
            local card_height = (i == #column) and r.card_height or r.stack_offset
            local is_top = (i == #column)
            local highlight = is_top and is_hint

            table.insert(self.touch_zones, {
                x = x, y = card_y, w = r.card_width, h = card_height,
                type = "tableau", index = col_idx, card_pos = i
            })

            r:drawCard(bb, x, card_y, card, highlight, is_top)
        end
    end
end

function GolfUI:onTap(arg, ges)
    local pos = ges.pos
    local zone = self:findTouchZone(pos.x, pos.y)

    if not zone then
        self:refreshUI()
        return true
    end

    self.hint_highlight = nil

    if not self.game_started then
        self.game_started = true
    end

    if zone.type == "stock" then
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

    if zone.type == "tableau" then
        local col = self.game.tableau[zone.index]
        if #col > 0 then
            if self.game:playToWaste(zone.index) then
                self:saveGame()
                if self.game:checkWin() then
                    self:showWinMessage()
                end
            end
        end
        self:refreshUI()
        return true
    end

    return true
end

function GolfUI:onHold(arg, ges)
    return true
end

return GolfUI
