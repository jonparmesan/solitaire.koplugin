local BaseGame = require("lib/base_game")
local Card = require("lib/card")

local YukonGame = BaseGame:extend{}

function YukonGame:new()
    local o = BaseGame.new(self)
    o.foundations = {{}, {}, {}, {}}
    o.tableau = {{}, {}, {}, {}, {}, {}, {}}
    return o
end

function YukonGame:deal()
    local deck = Card.shuffle(Card.createDeck())

    self.foundations = {{}, {}, {}, {}}
    self.tableau = {{}, {}, {}, {}, {}, {}, {}}
    self.moves = 0
    self.score = 0
    self.elapsed_time = 0
    self.start_time = os.time()
    self.timer_running = true
    self:clearHistory()

    -- Column 1: 1 card (face-up)
    deck[1].face_up = true
    table.insert(self.tableau[1], deck[1])

    -- Columns 2-7: deal pyramid-style (col face-down cards) + 4 extra face-up cards
    local idx = 2
    for col = 2, 7 do
        -- Deal col face-down cards (same as Klondike)
        for row = 1, col do
            local card = deck[idx]
            card.face_up = (row == col)
            table.insert(self.tableau[col], card)
            idx = idx + 1
        end
    end

    -- Deal remaining cards face-up to columns 2-7 (4 each = 24 cards)
    for col = 2, 7 do
        for _ = 1, 4 do
            local card = deck[idx]
            card.face_up = true
            table.insert(self.tableau[col], card)
            idx = idx + 1
        end
    end
end

function YukonGame:canPlaceOnTableau(card, target_pile)
    if #target_pile == 0 then
        return card.rank == 13
    end
    local top = target_pile[#target_pile]
    if not top.face_up then return false end
    return Card.getColor(card) ~= Card.getColor(top) and card.rank == top.rank - 1
end

function YukonGame:canPlaceOnFoundation(card, foundation_idx)
    local foundation = self.foundations[foundation_idx]
    if #foundation == 0 then
        return card.rank == 1
    end
    local top = foundation[#foundation]
    return card.suit == top.suit and card.rank == top.rank + 1
end

function YukonGame:moveToFoundation(source_idx, foundation_idx)
    local col = self.tableau[source_idx]
    if #col == 0 then return false end
    local card = col[#col]
    if not card.face_up then return false end

    if not self:canPlaceOnFoundation(card, foundation_idx) then
        return false
    end

    self:saveState()
    table.remove(col)
    table.insert(self.foundations[foundation_idx], card)

    -- Flip newly exposed card
    if #col > 0 and not col[#col].face_up then
        col[#col].face_up = true
        self.score = self.score + 5
    end

    self.moves = self.moves + 1
    self.score = self.score + 10
    return true
end

-- In Yukon, you can move any face-up card and all cards below it
function YukonGame:moveToTableau(source_idx, card_pos, target_col)
    local source = self.tableau[source_idx]
    if card_pos > #source then return false end
    if not source[card_pos].face_up then return false end

    if not self:canPlaceOnTableau(source[card_pos], self.tableau[target_col]) then
        return false
    end

    self:saveState()

    local cards_to_move = {}
    for i = card_pos, #source do
        table.insert(cards_to_move, source[i])
    end
    for i = 1, #cards_to_move do
        table.remove(source)
    end

    for _, card in ipairs(cards_to_move) do
        table.insert(self.tableau[target_col], card)
    end

    -- Flip newly exposed card
    if #source > 0 and not source[#source].face_up then
        source[#source].face_up = true
        self.score = self.score + 5
    end

    self.moves = self.moves + 1
    self.score = self.score + 5
    return true
end

function YukonGame:autoMoveToFoundation()
    for t = 1, 7 do
        if #self.tableau[t] > 0 then
            local card = self.tableau[t][#self.tableau[t]]
            if card.face_up then
                for f = 1, 4 do
                    if self:canPlaceOnFoundation(card, f) then
                        if self:moveToFoundation(t, f) then
                            return true
                        end
                    end
                end
            end
        end
    end
    return false
end

function YukonGame:checkWin()
    for f = 1, 4 do
        if #self.foundations[f] ~= 13 then
            return false
        end
    end
    return true
end

function YukonGame:getHint()
    -- Tableau to foundation
    for t = 1, 7 do
        if #self.tableau[t] > 0 then
            local card = self.tableau[t][#self.tableau[t]]
            if card.face_up then
                for f = 1, 4 do
                    if self:canPlaceOnFoundation(card, f) then
                        return {type = "tableau_to_foundation", tableau = t, foundation = f}
                    end
                end
            end
        end
    end

    -- Tableau to tableau (prioritize moves that expose face-down cards)
    for from = 1, 7 do
        for card_idx = 1, #self.tableau[from] do
            local card = self.tableau[from][card_idx]
            if card.face_up then
                for to = 1, 7 do
                    if from ~= to and self:canPlaceOnTableau(card, self.tableau[to]) then
                        -- Prefer moves that expose face-down cards
                        if card_idx > 1 and not self.tableau[from][card_idx - 1].face_up then
                            return {type = "tableau_to_tableau", from = from, to = to, card_idx = card_idx}
                        end
                    end
                end
            end
        end
    end

    -- Any valid tableau move
    for from = 1, 7 do
        for card_idx = 1, #self.tableau[from] do
            local card = self.tableau[from][card_idx]
            if card.face_up then
                for to = 1, 7 do
                    if from ~= to and self:canPlaceOnTableau(card, self.tableau[to]) then
                        if card.rank ~= 13 or #self.tableau[to] > 0 or card_idx > 1 then
                            return {type = "tableau_to_tableau", from = from, to = to, card_idx = card_idx}
                        end
                    end
                end
            end
        end
    end

    return nil
end

function YukonGame:serializeState()
    local founds = {}
    for i = 1, 4 do founds[i] = self:copyPile(self.foundations[i]) end
    local tabs = {}
    for i = 1, 7 do tabs[i] = self:copyPile(self.tableau[i]) end
    return { foundations = founds, tableau = tabs }
end

function YukonGame:deserializeState(state)
    self.foundations = state.foundations
    self.tableau = state.tableau
end

function YukonGame:toSaveData()
    local state = self:serializeState()
    state.moves = self.moves
    state.score = self.score
    state.elapsed_time = self:getElapsedTime()
    return state
end

function YukonGame:fromSaveData(data)
    if not data then return false end
    self.foundations = data.foundations or {{}, {}, {}, {}}
    self.tableau = data.tableau or {{}, {}, {}, {}, {}, {}, {}}
    self.moves = data.moves or 0
    self.score = data.score or 0
    self.elapsed_time = data.elapsed_time or 0
    self.start_time = os.time()
    self.timer_running = true
    self:clearHistory()
    return true
end

return YukonGame
