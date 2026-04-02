local BaseGame = require("lib/base_game")
local Card = require("lib/card")

local KlondikeGame = BaseGame:extend{}

function KlondikeGame:new()
    local o = BaseGame.new(self)
    o.stock = {}
    o.waste = {}
    o.foundations = {{}, {}, {}, {}}
    o.tableau = {{}, {}, {}, {}, {}, {}, {}}
    o.selected = nil
    o.draw_mode = 1
    o.last_draw_count = 0
    return o
end

function KlondikeGame:deal()
    local deck = Card.shuffle(Card.createDeck())

    self.stock = {}
    self.waste = {}
    self.foundations = {{}, {}, {}, {}}
    self.tableau = {{}, {}, {}, {}, {}, {}, {}}
    self.selected = nil
    self.moves = 0
    self.score = 0
    self.last_draw_count = 0

    self.elapsed_time = 0
    self.start_time = os.time()
    self.timer_running = true
    self:clearHistory()

    local card_idx = 1
    for col = 1, 7 do
        for row = 1, col do
            local card = deck[card_idx]
            card.face_up = (row == col)
            table.insert(self.tableau[col], card)
            card_idx = card_idx + 1
        end
    end

    for i = card_idx, 52 do
        deck[i].face_up = false
        table.insert(self.stock, deck[i])
    end
end

function KlondikeGame:setDrawMode(mode)
    if mode == 1 or mode == 3 then
        self.draw_mode = mode
    end
end

function KlondikeGame:canPlaceOnTableau(card, target_pile)
    if #target_pile == 0 then
        return card.rank == 13
    end
    local top_card = target_pile[#target_pile]
    if not top_card.face_up then
        return false
    end
    local diff_color = Card.getColor(card) ~= Card.getColor(top_card)
    local one_lower = card.rank == top_card.rank - 1
    return diff_color and one_lower
end

function KlondikeGame:canPlaceOnFoundation(card, foundation_idx)
    local foundation = self.foundations[foundation_idx]
    if #foundation == 0 then
        return card.rank == 1
    end
    local top_card = foundation[#foundation]
    return card.suit == top_card.suit and card.rank == top_card.rank + 1
end

function KlondikeGame:drawFromStock()
    self:saveState()

    if #self.stock == 0 then
        if #self.waste == 0 then
            self:popState()
            return false
        end
        while #self.waste > 0 do
            local card = table.remove(self.waste)
            card.face_up = false
            table.insert(self.stock, card)
        end
        self.last_draw_count = 0
        self.score = math.max(0, self.score - 20)
        return true
    end

    local cards_to_draw = math.min(self.draw_mode, #self.stock)
    self.last_draw_count = cards_to_draw
    for i = 1, cards_to_draw do
        local card = table.remove(self.stock)
        card.face_up = true
        table.insert(self.waste, card)
    end
    return true
end

function KlondikeGame:moveToFoundation(source_type, source_idx, foundation_idx)
    local source_pile, card
    if source_type == "waste" then
        if #self.waste == 0 then return false end
        card = self.waste[#self.waste]
        source_pile = self.waste
    elseif source_type == "tableau" then
        if #self.tableau[source_idx] == 0 then return false end
        card = self.tableau[source_idx][#self.tableau[source_idx]]
        if not card.face_up then return false end
        source_pile = self.tableau[source_idx]
    else
        return false
    end

    if not self:canPlaceOnFoundation(card, foundation_idx) then
        return false
    end

    self:saveState()
    table.remove(source_pile)
    table.insert(self.foundations[foundation_idx], card)

    if source_type == "tableau" and #source_pile > 0 then
        local new_top = source_pile[#source_pile]
        if not new_top.face_up then
            new_top.face_up = true
            self.score = self.score + 5
        end
    end

    self.moves = self.moves + 1
    self.score = self.score + 10
    return true
end

function KlondikeGame:moveToTableau(source_type, source_idx, card_pos, target_col)
    local cards_to_move = {}
    local source_pile

    if source_type == "waste" then
        if #self.waste == 0 then return false end
        cards_to_move = {self.waste[#self.waste]}
        source_pile = self.waste
    elseif source_type == "tableau" then
        source_pile = self.tableau[source_idx]
        if card_pos > #source_pile then return false end
        if not source_pile[card_pos].face_up then return false end
        for i = card_pos, #source_pile do
            table.insert(cards_to_move, source_pile[i])
        end
    elseif source_type == "foundation" then
        local foundation = self.foundations[source_idx]
        if #foundation == 0 then return false end
        cards_to_move = {foundation[#foundation]}
        source_pile = foundation
    else
        return false
    end

    if #cards_to_move == 0 then return false end

    if not self:canPlaceOnTableau(cards_to_move[1], self.tableau[target_col]) then
        return false
    end

    self:saveState()

    if source_type == "tableau" then
        for i = 1, #cards_to_move do
            table.remove(source_pile)
        end
    else
        table.remove(source_pile)
    end

    for _, card in ipairs(cards_to_move) do
        table.insert(self.tableau[target_col], card)
    end

    if source_type == "tableau" and #source_pile > 0 then
        local new_top = source_pile[#source_pile]
        if not new_top.face_up then
            new_top.face_up = true
            self.score = self.score + 5
        end
    end

    self.moves = self.moves + 1
    if source_type == "foundation" then
        self.score = math.max(0, self.score - 15)
    else
        self.score = self.score + 5
    end

    return true
end

function KlondikeGame:autoMoveToFoundation()
    local moved = false

    if #self.waste > 0 then
        local card = self.waste[#self.waste]
        for f = 1, 4 do
            if self:canPlaceOnFoundation(card, f) then
                if self:moveToFoundation("waste", nil, f) then
                    moved = true
                    break
                end
            end
        end
    end

    if not moved then
        for t = 1, 7 do
            if #self.tableau[t] > 0 then
                local card = self.tableau[t][#self.tableau[t]]
                if card.face_up then
                    for f = 1, 4 do
                        if self:canPlaceOnFoundation(card, f) then
                            if self:moveToFoundation("tableau", t, f) then
                                moved = true
                                break
                            end
                        end
                    end
                end
            end
            if moved then break end
        end
    end

    return moved
end

function KlondikeGame:checkWin()
    for f = 1, 4 do
        if #self.foundations[f] ~= 13 then
            return false
        end
    end
    return true
end

function KlondikeGame:getHint()
    if #self.waste > 0 then
        local card = self.waste[#self.waste]
        for f = 1, 4 do
            if self:canPlaceOnFoundation(card, f) then
                return {type = "waste_to_foundation", foundation = f}
            end
        end
    end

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

    if #self.waste > 0 then
        local card = self.waste[#self.waste]
        for t = 1, 7 do
            if self:canPlaceOnTableau(card, self.tableau[t]) then
                return {type = "waste_to_tableau", tableau = t}
            end
        end
    end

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

    if #self.stock > 0 or #self.waste > 0 then
        return {type = "draw"}
    end

    return nil
end

-- Undo serialization
function KlondikeGame:serializeState()
    return {
        stock = self:copyPile(self.stock),
        waste = self:copyPile(self.waste),
        foundations = {
            self:copyPile(self.foundations[1]),
            self:copyPile(self.foundations[2]),
            self:copyPile(self.foundations[3]),
            self:copyPile(self.foundations[4]),
        },
        tableau = {
            self:copyPile(self.tableau[1]),
            self:copyPile(self.tableau[2]),
            self:copyPile(self.tableau[3]),
            self:copyPile(self.tableau[4]),
            self:copyPile(self.tableau[5]),
            self:copyPile(self.tableau[6]),
            self:copyPile(self.tableau[7]),
        },
    }
end

function KlondikeGame:deserializeState(state)
    self.stock = state.stock
    self.waste = state.waste
    self.foundations = state.foundations
    self.tableau = state.tableau
end

-- Persistence
function KlondikeGame:toSaveData()
    local elapsed = self:getElapsedTime()
    return {
        stock = self:copyPile(self.stock),
        waste = self:copyPile(self.waste),
        foundations = {
            self:copyPile(self.foundations[1]),
            self:copyPile(self.foundations[2]),
            self:copyPile(self.foundations[3]),
            self:copyPile(self.foundations[4]),
        },
        tableau = {
            self:copyPile(self.tableau[1]),
            self:copyPile(self.tableau[2]),
            self:copyPile(self.tableau[3]),
            self:copyPile(self.tableau[4]),
            self:copyPile(self.tableau[5]),
            self:copyPile(self.tableau[6]),
            self:copyPile(self.tableau[7]),
        },
        moves = self.moves,
        score = self.score,
        draw_mode = self.draw_mode,
        last_draw_count = self.last_draw_count,
        elapsed_time = elapsed,
    }
end

function KlondikeGame:fromSaveData(data)
    if not data then return false end
    self.stock = data.stock or {}
    self.waste = data.waste or {}
    self.foundations = data.foundations or {{}, {}, {}, {}}
    self.tableau = data.tableau or {{}, {}, {}, {}, {}, {}, {}}
    self.moves = data.moves or 0
    self.score = data.score or 0
    self.draw_mode = data.draw_mode or 1
    self.last_draw_count = data.last_draw_count or 0
    self.elapsed_time = data.elapsed_time or 0
    self.start_time = os.time()
    self.timer_running = true
    self:clearHistory()
    return true
end

return KlondikeGame
