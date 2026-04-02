local Blitbuffer = require("ffi/blitbuffer")
local UIManager = require("ui/uimanager")
local InfoMessage = require("ui/widget/infomessage")
local _ = require("gettext")

local BaseGameUI = require("lib/base_game_ui")
local Card = require("lib/card")
local TriPeaksGame = require("games/tri_peaks/game")

local TriPeaksUI = BaseGameUI:extend{
    name = "tri_peaks_ui",
    game_id = "tri_peaks",
    game_name = "Tri Peaks",
    renderer_cols = 12,
}

function TriPeaksUI:initGame()
    self.game = TriPeaksGame:new()
end

function TriPeaksUI:getButtons()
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

function TriPeaksUI:getStatusText()
    local time_str = self.game:formatTime()
    local combo_str = self.game.combo > 0 and ("  |  Combo: x" .. self.game.combo) or ""
    return string.format("Moves: %d  |  Score: %d%s  |  Time: %s",
        self.game.moves, self.game.score, combo_str, time_str)
end

--[[
Peak layout positions (visual):

         [0]              [1]              [2]
       [3] [4]          [5] [6]          [7] [8]
     [9][10][11]      [12][13][14]     [15][16][17]
  [18][19][20][21]  [22][23][24][25]  [26][27][28][29]  -- wait, only 28 cards

Actually the bottom row has 10 cards: indices 19-28
The peaks overlap, so bottom row is continuous:
  [19][20][21] [22][23][24] [25][26][27][28]  -- not quite

Let me use a simpler layout:
Row 0 (3 cards): positioned at peaks
Row 1 (6 cards): under peaks
Row 2 (9 cards): under row 1
Row 3 (10 cards): bottom row, continuous
]]

function TriPeaksUI:getPeakPosition(idx, r)
    local cw = r.card_width
    local ch = r.card_height
    local half_w = math.floor(cw / 2)
    local row_h = math.floor(ch * 0.35)

    -- Calculate base X for each peak (3 peaks spread across screen)
    local total_width = self.screen_width - 2 * r.margin
    local peak_spacing = math.floor(total_width / 3)
    local peak_centers = {
        r.margin + math.floor(peak_spacing / 2),
        r.margin + peak_spacing + math.floor(peak_spacing / 2),
        r.margin + 2 * peak_spacing + math.floor(peak_spacing / 2),
    }

    -- Row 0: peak tops (indices 1-3)
    if idx <= 3 then
        return peak_centers[idx] - half_w, 0
    end

    -- Row 1: indices 4-9 (2 per peak)
    if idx <= 9 then
        local peak = math.floor((idx - 4) / 2) + 1
        local pos = (idx - 4) % 2  -- 0=left, 1=right
        local cx = peak_centers[peak]
        local offset = (pos == 0) and -half_w or 0
        return cx + offset - half_w / 2, row_h
    end

    -- Row 2: indices 10-18 (3 per peak)
    if idx <= 18 then
        local peak = math.floor((idx - 10) / 3) + 1
        local pos = (idx - 10) % 3  -- 0, 1, 2
        local cx = peak_centers[peak]
        local offset = (pos - 1) * half_w
        return cx + offset - half_w, row_h * 2
    end

    -- Row 3: indices 19-28 (bottom row, 10 cards spread across)
    local bottom_count = 10
    local total_bottom = bottom_count * cw + (bottom_count - 1) * math.floor(r.card_spacing / 2)
    local start_x = (self.screen_width - total_bottom) / 2
    local spacing = cw + math.floor(r.card_spacing / 2)
    local col = idx - 19
    return start_x + col * spacing, row_h * 3
end

function TriPeaksUI:drawGame(bb, offset_x, offset_y)
    local r = self.renderer
    local y_base = offset_y + 10

    -- Draw peaks
    for i = 1, 28 do
        local px, py = self:getPeakPosition(i, r)
        py = py + y_base

        if self.game.peaks[i] then
            local card = self.game.peaks[i]
            local is_hint = self.hint_highlight and self.hint_highlight.peak_idx == i
            local playable = card.face_up and self.game:isUncovered(i)

            table.insert(self.touch_zones, {
                x = px, y = py, w = r.card_width, h = r.card_height,
                type = "peak", index = i
            })

            r:drawCard(bb, px, py, card, is_hint, playable)
        end
    end

    -- Stock and waste at bottom area
    local bottom_y = y_base + math.floor(r.card_height * 0.35) * 3 + r.card_height + r.margin

    self:drawStock(bb, r.margin, bottom_y)
    self:drawWaste(bb, r.margin + r.card_width + r.card_spacing, bottom_y)
end

function TriPeaksUI:drawStock(bb, x, y)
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

function TriPeaksUI:drawWaste(bb, x, y)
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

function TriPeaksUI:onTap(arg, ges)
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

    if zone.type == "peak" then
        if self.game:playCard(zone.index) then
            self:saveGame()
            if self.game:checkWin() then
                self:showWinMessage()
            end
        end
        self:refreshUI()
        return true
    end

    return true
end

function TriPeaksUI:onHold(arg, ges)
    return true
end

return TriPeaksUI
