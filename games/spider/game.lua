local BaseGame = require("lib/base_game")
local Card = require("lib/card")

local SpiderGame = BaseGame:extend{}

function SpiderGame:new()
    local o = BaseGame.new(self)
    o.tableau = {{}, {}, {}, {}, {}, {}, {}, {}, {}, {}}
    o.stock = {}
    o.foundations = {}  -- completed suit sequences
    o.suit_count = 4    -- 1, 2, or 4 suits
    return o
end

function SpiderGame:setSuitCount(count)
    if count == 1 or count == 2 or count == 4 then
        self.suit_count = count
    end
end

function SpiderGame:createSpiderDeck()
    local deck = {}
    -- 104 cards total, using only suit_count suits
    local suits_to_use = {}
    if self.suit_count == 1 then
        suits_to_use = {1, 1, 1, 1, 1, 1, 1, 1}  -- 8 copies of suit 1
    elseif self.suit_count == 2 then
        suits_to_use = {1, 1, 1, 1, 2, 2, 2, 2}  -- 4 copies each
    else
        suits_to_use = {1, 1, 2, 2, 3, 3, 4, 4}  -- 2 copies each
    end

    for _, suit in ipairs(suits_to_use) do
        for rank = 1, 13 do
            table.insert(deck, Card.createCard(suit, rank))
        end
    end
    return Card.shuffle(deck)
end

function SpiderGame:deal()
    local deck = self:createSpiderDeck()

    self.tableau = {{}, {}, {}, {}, {}, {}, {}, {}, {}, {}}
    self.stock = {}
    self.foundations = {}
    self.moves = 0
    self.score = 500
    self.elapsed_time = 0
    self.start_time = os.time()
    self.timer_running = true
    self:clearHistory()

    -- Deal 54 cards to tableau: first 4 columns get 6 cards, last 6 get 5
    local idx = 1
    for col = 1, 10 do
        local num_cards = (col <= 4) and 6 or 5
        for row = 1, num_cards do
            local card = deck[idx]
            card.face_up = (row == num_cards)  -- only top card face-up
            table.insert(self.tableau[col], card)
            idx = idx + 1
        end
    end

    -- Remaining 50 cards go to stock (5 deals of 10)
    for i = idx, #deck do
        deck[i].face_up = false
        table.insert(self.stock, deck[i])
    end
end

function SpiderGame:canPlaceOnTableau(card, target_pile)
    if #target_pile == 0 then
        return true
    end
    local top = target_pile[#target_pile]
    return card.rank == top.rank - 1
end

-- Check if cards from card_pos to end of column form a valid same-suit descending run
function SpiderGame:isValidRun(col_idx, card_pos)
    local col = self.tableau[col_idx]
    for i = card_pos, #col - 1 do
        local curr = col[i]
        local next_card = col[i + 1]
        if not curr.face_up or not next_card.face_up then return false end
        if curr.suit ~= next_card.suit or curr.rank ~= next_card.rank + 1 then
            return false
        end
    end
    return true
end

-- Check and remove complete K-A same-suit sequences from a column
function SpiderGame:checkAndRemoveSequence(col_idx)
    local col = self.tableau[col_idx]
    if #col < 13 then return false end

    -- Check if last 13 cards form K-A same-suit run
    local start_pos = #col - 12
    if col[start_pos].rank ~= 13 then return false end

    for i = start_pos, #col - 1 do
        local curr = col[i]
        local next_card = col[i + 1]
        if not curr.face_up or curr.suit ~= next_card.suit or curr.rank ~= next_card.rank + 1 then
            return false
        end
    end

    -- Remove the sequence
    local removed = {}
    for i = 1, 13 do
        table.insert(removed, 1, table.remove(col))
    end
    table.insert(self.foundations, removed)

    -- Flip newly exposed card
    if #col > 0 and not col[#col].face_up then
        col[#col].face_up = true
    end

    self.score = self.score + 100
    return true
end

function SpiderGame:moveToTableau(source_col, card_pos, target_col)
    local source = self.tableau[source_col]
    if card_pos > #source then return false end
    if not source[card_pos].face_up then return false end

    -- Must be a valid same-suit run from card_pos
    if not self:isValidRun(source_col, card_pos) then
        return false
    end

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
    end

    self.moves = self.moves + 1
    self.score = self.score - 1

    -- Check for completed sequence
    self:checkAndRemoveSequence(target_col)

    return true
end

function SpiderGame:dealFromStock()
    if #self.stock == 0 then return false end

    -- Cannot deal if any tableau column is empty
    for i = 1, 10 do
        if #self.tableau[i] == 0 then
            return false
        end
    end

    self:saveState()

    -- Deal one card to each column
    for i = 1, 10 do
        if #self.stock > 0 then
            local card = table.remove(self.stock)
            card.face_up = true
            table.insert(self.tableau[i], card)
        end
    end

    self.moves = self.moves + 1

    -- Check for completed sequences after dealing
    for i = 1, 10 do
        self:checkAndRemoveSequence(i)
    end

    return true
end

function SpiderGame:autoMoveToFoundation()
    -- In Spider, sequences auto-remove when completed
    -- Try to find and move cards to create completable sequences
    return false
end

function SpiderGame:checkWin()
    return #self.foundations == 8
end

function SpiderGame:getHint()
    -- Look for moves that extend same-suit runs
    for from = 1, 10 do
        local col = self.tableau[from]
        for card_idx = 1, #col do
            if col[card_idx].face_up and self:isValidRun(from, card_idx) then
                local card = col[card_idx]
                for to = 1, 10 do
                    if from ~= to and #self.tableau[to] > 0 then
                        local top = self.tableau[to][#self.tableau[to]]
                        if card.rank == top.rank - 1 then
                            -- Prefer same-suit matches
                            if card.suit == top.suit then
                                return {type = "tableau_to_tableau", from = from, to = to, card_idx = card_idx}
                            end
                        end
                    end
                end
            end
        end
    end

    -- Any valid move
    for from = 1, 10 do
        local col = self.tableau[from]
        for card_idx = 1, #col do
            if col[card_idx].face_up and self:isValidRun(from, card_idx) then
                local card = col[card_idx]
                for to = 1, 10 do
                    if from ~= to then
                        if self:canPlaceOnTableau(card, self.tableau[to]) then
                            if #self.tableau[to] > 0 or card_idx > 1 then
                                return {type = "tableau_to_tableau", from = from, to = to, card_idx = card_idx}
                            end
                        end
                    end
                end
            end
        end
    end

    if #self.stock > 0 then
        return {type = "deal"}
    end

    return nil
end

function SpiderGame:serializeState()
    local tabs = {}
    for i = 1, 10 do
        tabs[i] = self:copyPile(self.tableau[i])
    end
    local founds = {}
    for i, seq in ipairs(self.foundations) do
        founds[i] = self:copyPile(seq)
    end
    return {
        tableau = tabs,
        stock = self:copyPile(self.stock),
        foundations = founds,
    }
end

function SpiderGame:deserializeState(state)
    self.tableau = state.tableau
    self.stock = state.stock
    self.foundations = state.foundations
end

function SpiderGame:toSaveData()
    local state = self:serializeState()
    state.moves = self.moves
    state.score = self.score
    state.suit_count = self.suit_count
    state.elapsed_time = self:getElapsedTime()
    return state
end

function SpiderGame:fromSaveData(data)
    if not data then return false end
    self.tableau = data.tableau or {{}, {}, {}, {}, {}, {}, {}, {}, {}, {}}
    self.stock = data.stock or {}
    self.foundations = data.foundations or {}
    self.moves = data.moves or 0
    self.score = data.score or 500
    self.suit_count = data.suit_count or 4
    self.elapsed_time = data.elapsed_time or 0
    self.start_time = os.time()
    self.timer_running = true
    self:clearHistory()
    return true
end

return SpiderGame
