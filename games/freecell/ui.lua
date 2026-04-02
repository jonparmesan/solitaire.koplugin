local Blitbuffer = require("ffi/blitbuffer")
local UIManager = require("ui/uimanager")
local _ = require("gettext")

local BaseGameUI = require("lib/base_game_ui")
local Card = require("lib/card")
local FreeCellGame = require("games/freecell/game")

local FreeCellUI = BaseGameUI:extend{
    name = "freecell_ui",
    game_id = "freecell",
    game_name = "FreeCell",
    renderer_cols = 10,
}

function FreeCellUI:initGame()
    self.game = FreeCellGame:new()
end

function FreeCellUI:getButtons()
    return {
        {
            { text = _("New"), callback = function() self:newGame() end },
            { text = _("Undo"), callback = function() self:undoMove() end, enabled = self.game:canUndo() },
            { text = _("Hint"), callback = function() self:showHint() end },
            { text = _("Auto"), callback = function() self:autoMove() end },
            { text = _("Stats"), callback = function() self:showStats() end },
            { text = _("Top"), callback = function() self:showLeaderboard() end },
            { text = _("Close"), callback = function() self:onClose() end },
        },
    }
end

function FreeCellUI:drawGame(bb, offset_x, offset_y)
    local r = self.renderer
    local y_offset = offset_y + 10

    -- Top row: 4 free cells (left) + 4 foundations (right)
    local top_width = 8 * r.card_width + 7 * r.card_spacing
    local top_start_x = (self.screen_width - top_width) / 2

    -- Free cells
    for i = 1, 4 do
        local x = top_start_x + (i - 1) * (r.card_width + r.card_spacing)
        self:drawFreeCell(bb, x, y_offset, i)
    end

    -- Foundations
    for f = 1, 4 do
        local x = top_start_x + (f + 3) * (r.card_width + r.card_spacing)
        self:drawFoundation(bb, x, y_offset, f)
    end

    -- Tableau: 8 columns
    local tableau_y = y_offset + r.card_height + r.margin
    local total_tab_width = 8 * r.card_width + 7 * r.card_spacing
    local tab_start_x = (self.screen_width - total_tab_width) / 2

    for col = 1, 8 do
        local x = tab_start_x + (col - 1) * (r.card_width + r.card_spacing)
        self:drawTableauColumn(bb, x, tableau_y, col)
    end
end

function FreeCellUI:drawFreeCell(bb, x, y, cell_idx)
    local r = self.renderer
    table.insert(self.touch_zones, {
        x = x, y = y, w = r.card_width, h = r.card_height,
        type = "freecell", index = cell_idx
    })

    local card = self.game.free_cells[cell_idx]
    local is_selected = self.selected_source and
        self.selected_source.type == "freecell" and
        self.selected_source.index == cell_idx
    local is_hint = self.hint_highlight and
        self.hint_highlight.freecell == cell_idx

    if card then
        r:drawCard(bb, x, y, card, is_selected or is_hint, true)
    else
        r:drawEmptySlot(bb, x, y, nil)
    end
end

function FreeCellUI:drawFoundation(bb, x, y, foundation_idx)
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

function FreeCellUI:drawTableauColumn(bb, x, y, col_idx)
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

function FreeCellUI:onTap(arg, ges)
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

    if zone.type == "freecell" then
        if self.selected_source then
            -- Try to move selected card to this free cell
            local success = false
            if not self.game.free_cells[zone.index] then
                if self.selected_source.type == "tableau" then
                    local col = self.game.tableau[self.selected_source.index]
                    if self.selected_source.card_pos == #col then
                        success = self.game:moveToFreeCell("tableau", self.selected_source.index)
                    end
                end
            end
            self.selected_source = nil
            if success then self:saveGame() end
        else
            if self.game.free_cells[zone.index] then
                self.selected_source = {type = "freecell", index = zone.index}
            end
        end
        self:refreshUI()
        return true
    end

    if zone.type == "foundation" then
        if self.selected_source then
            local success = false
            if self.selected_source.type == "freecell" then
                success = self.game:moveToFoundation("freecell", self.selected_source.index, zone.index)
            elseif self.selected_source.type == "tableau" then
                local col = self.game.tableau[self.selected_source.index]
                if self.selected_source.card_pos == #col then
                    success = self.game:moveToFoundation("tableau", self.selected_source.index, zone.index)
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
            if self.selected_source.type == "freecell" then
                success = self.game:moveToTableau("freecell", self.selected_source.index, nil, zone.index)
            elseif self.selected_source.type == "tableau" then
                if self.selected_source.index ~= zone.index then
                    success = self.game:moveToTableau("tableau",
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
                    self.selected_source = {
                        type = "tableau",
                        index = zone.index,
                        card_pos = card_pos,
                    }
                end
            end
        end
        self:refreshUI()
        return true
    end

    return true
end

function FreeCellUI:onHold(arg, ges)
    local pos = ges.pos
    local zone = self:findTouchZone(pos.x, pos.y)

    if zone then
        if zone.type == "freecell" and self.game.free_cells[zone.index] then
            local card = self.game.free_cells[zone.index]
            for f = 1, 4 do
                if self.game:canPlaceOnFoundation(card, f) then
                    self.game:moveToFoundation("freecell", zone.index, f)
                    self:saveGame()
                    if self.game:checkWin() then self:showWinMessage() end
                    break
                end
            end
        elseif zone.type == "tableau" then
            local col = self.game.tableau[zone.index]
            if #col > 0 then
                local card = col[#col]
                for f = 1, 4 do
                    if self.game:canPlaceOnFoundation(card, f) then
                        self.game:moveToFoundation("tableau", zone.index, f)
                        self:saveGame()
                        if self.game:checkWin() then self:showWinMessage() end
                        break
                    end
                end
            end
        end
    end

    self.selected_source = nil
    self:refreshUI()
    return true
end

return FreeCellUI
