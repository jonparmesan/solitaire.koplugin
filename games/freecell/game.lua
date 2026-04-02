local BaseGame = require("lib/base_game")
local Card = require("lib/card")

local FreeCellGame = BaseGame:extend{}

function FreeCellGame:new()
    local o = BaseGame.new(self)
    o.free_cells = {nil, nil, nil, nil}
    o.foundations = {{}, {}, {}, {}}
    o.tableau = {{}, {}, {}, {}, {}, {}, {}, {}}
    return o
end

function FreeCellGame:deal()
    local deck = Card.shuffle(Card.createDeck())

    self.free_cells = {nil, nil, nil, nil}
    self.foundations = {{}, {}, {}, {}}
    self.tableau = {{}, {}, {}, {}, {}, {}, {}, {}}
    self.moves = 0
    self.score = 0
    self.elapsed_time = 0
    self.start_time = os.time()
    self.timer_running = true
    self:clearHistory()

    -- Deal all 52 cards face-up into 8 columns (7,7,7,7,6,6,6,6)
    for i, card in ipairs(deck) do
        card.face_up = true
        local col = ((i - 1) % 8) + 1
        table.insert(self.tableau[col], card)
    end
end

function FreeCellGame:emptyFreeCells()
    local count = 0
    for i = 1, 4 do
        if not self.free_cells[i] then
            count = count + 1
        end
    end
    return count
end

function FreeCellGame:emptyTableauCols()
    local count = 0
    for i = 1, 8 do
        if #self.tableau[i] == 0 then
            count = count + 1
        end
    end
    return count
end

-- Max cards that can be moved as a group
function FreeCellGame:maxMovable(exclude_target_empty)
    local free = self:emptyFreeCells()
    local empty_cols = self:emptyTableauCols()
    if exclude_target_empty then
        empty_cols = math.max(0, empty_cols - 1)
    end
    return (free + 1) * (2 ^ empty_cols)
end

function FreeCellGame:canPlaceOnTableau(card, target_pile)
    if #target_pile == 0 then
        return true
    end
    local top = target_pile[#target_pile]
    return Card.getColor(card) ~= Card.getColor(top) and card.rank == top.rank - 1
end

function FreeCellGame:canPlaceOnFoundation(card, foundation_idx)
    local foundation = self.foundations[foundation_idx]
    if #foundation == 0 then
        return card.rank == 1
    end
    local top = foundation[#foundation]
    return card.suit == top.suit and card.rank == top.rank + 1
end

-- Check if a sequence of cards starting at card_pos in a column is a valid descending alternating-color run
function FreeCellGame:isValidRun(col_idx, card_pos)
    local col = self.tableau[col_idx]
    for i = card_pos, #col - 1 do
        local curr = col[i]
        local next_card = col[i + 1]
        if Card.getColor(curr) == Card.getColor(next_card) or curr.rank ~= next_card.rank + 1 then
            return false
        end
    end
    return true
end

function FreeCellGame:moveToFoundation(source_type, source_idx, foundation_idx)
    local card
    if source_type == "freecell" then
        card = self.free_cells[source_idx]
        if not card then return false end
    elseif source_type == "tableau" then
        if #self.tableau[source_idx] == 0 then return false end
        card = self.tableau[source_idx][#self.tableau[source_idx]]
    else
        return false
    end

    if not self:canPlaceOnFoundation(card, foundation_idx) then
        return false
    end

    self:saveState()

    if source_type == "freecell" then
        self.free_cells[source_idx] = nil
    else
        table.remove(self.tableau[source_idx])
    end
    table.insert(self.foundations[foundation_idx], card)

    self.moves = self.moves + 1
    self.score = self.score + 10
    return true
end

function FreeCellGame:moveToFreeCell(source_type, source_idx)
    -- Find empty free cell
    local target = nil
    for i = 1, 4 do
        if not self.free_cells[i] then
            target = i
            break
        end
    end
    if not target then return false end

    local card
    if source_type == "tableau" then
        if #self.tableau[source_idx] == 0 then return false end
        card = self.tableau[source_idx][#self.tableau[source_idx]]
    else
        return false
    end

    self:saveState()
    table.remove(self.tableau[source_idx])
    self.free_cells[target] = card
    self.moves = self.moves + 1
    return true
end

function FreeCellGame:moveToTableau(source_type, source_idx, card_pos, target_col)
    local cards_to_move = {}

    if source_type == "freecell" then
        local card = self.free_cells[source_idx]
        if not card then return false end
        cards_to_move = {card}
    elseif source_type == "tableau" then
        local col = self.tableau[source_idx]
        if card_pos > #col then return false end
        -- Validate it's a proper run
        if not self:isValidRun(source_idx, card_pos) then
            return false
        end
        for i = card_pos, #col do
            table.insert(cards_to_move, col[i])
        end
    else
        return false
    end

    if #cards_to_move == 0 then return false end

    -- Check move limit
    local target_empty = #self.tableau[target_col] == 0
    local max_move = self:maxMovable(target_empty)
    if #cards_to_move > max_move then return false end

    if not self:canPlaceOnTableau(cards_to_move[1], self.tableau[target_col]) then
        return false
    end

    self:saveState()

    if source_type == "freecell" then
        self.free_cells[source_idx] = nil
    else
        for i = 1, #cards_to_move do
            table.remove(self.tableau[source_idx])
        end
    end

    for _, card in ipairs(cards_to_move) do
        table.insert(self.tableau[target_col], card)
    end

    self.moves = self.moves + 1
    self.score = self.score + 5
    return true
end

function FreeCellGame:autoMoveToFoundation()
    local moved = false

    -- Check free cells
    for i = 1, 4 do
        if self.free_cells[i] then
            for f = 1, 4 do
                if self:canPlaceOnFoundation(self.free_cells[i], f) then
                    if self:moveToFoundation("freecell", i, f) then
                        return true
                    end
                end
            end
        end
    end

    -- Check tableau
    for t = 1, 8 do
        if #self.tableau[t] > 0 then
            local card = self.tableau[t][#self.tableau[t]]
            for f = 1, 4 do
                if self:canPlaceOnFoundation(card, f) then
                    if self:moveToFoundation("tableau", t, f) then
                        return true
                    end
                end
            end
        end
    end

    return false
end

function FreeCellGame:checkWin()
    for f = 1, 4 do
        if #self.foundations[f] ~= 13 then
            return false
        end
    end
    return true
end

function FreeCellGame:getHint()
    -- Check free cells / tableau to foundation
    for i = 1, 4 do
        if self.free_cells[i] then
            for f = 1, 4 do
                if self:canPlaceOnFoundation(self.free_cells[i], f) then
                    return {type = "freecell_to_foundation", freecell = i, foundation = f}
                end
            end
        end
    end

    for t = 1, 8 do
        if #self.tableau[t] > 0 then
            local card = self.tableau[t][#self.tableau[t]]
            for f = 1, 4 do
                if self:canPlaceOnFoundation(card, f) then
                    return {type = "tableau_to_foundation", tableau = t, foundation = f}
                end
            end
        end
    end

    -- Check tableau to tableau
    for from = 1, 8 do
        if #self.tableau[from] > 0 then
            for card_idx = 1, #self.tableau[from] do
                if self:isValidRun(from, card_idx) then
                    local card = self.tableau[from][card_idx]
                    local num_cards = #self.tableau[from] - card_idx + 1
                    for to = 1, 8 do
                        if from ~= to then
                            local target_empty = #self.tableau[to] == 0
                            local max_move = self:maxMovable(target_empty)
                            if num_cards <= max_move and self:canPlaceOnTableau(card, self.tableau[to]) then
                                if not target_empty or card_idx > 1 then
                                    return {type = "tableau_to_tableau", from = from, to = to, card_idx = card_idx}
                                end
                            end
                        end
                    end
                end
            end
        end
    end

    -- Suggest free cell move
    for t = 1, 8 do
        if #self.tableau[t] > 0 and self:emptyFreeCells() > 0 then
            return {type = "to_freecell", tableau = t}
        end
    end

    return nil
end

function FreeCellGame:serializeState()
    local fc = {}
    for i = 1, 4 do
        fc[i] = self:copyCard(self.free_cells[i])
    end
    local tabs = {}
    for i = 1, 8 do
        tabs[i] = self:copyPile(self.tableau[i])
    end
    local founds = {}
    for i = 1, 4 do
        founds[i] = self:copyPile(self.foundations[i])
    end
    return {
        free_cells = fc,
        foundations = founds,
        tableau = tabs,
    }
end

function FreeCellGame:deserializeState(state)
    self.free_cells = state.free_cells
    self.foundations = state.foundations
    self.tableau = state.tableau
end

function FreeCellGame:toSaveData()
    local elapsed = self:getElapsedTime()
    local state = self:serializeState()
    state.moves = self.moves
    state.score = self.score
    state.elapsed_time = elapsed
    return state
end

function FreeCellGame:fromSaveData(data)
    if not data then return false end
    self.free_cells = data.free_cells or {nil, nil, nil, nil}
    self.foundations = data.foundations or {{}, {}, {}, {}}
    self.tableau = data.tableau or {{}, {}, {}, {}, {}, {}, {}, {}}
    self.moves = data.moves or 0
    self.score = data.score or 0
    self.elapsed_time = data.elapsed_time or 0
    self.start_time = os.time()
    self.timer_running = true
    self:clearHistory()
    return true
end

return FreeCellGame
