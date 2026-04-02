local BaseGame = require("lib/base_game")
local Card = require("lib/card")

local PyramidGame = BaseGame:extend{}

function PyramidGame:new()
    local o = BaseGame.new(self)
    o.pyramid = {}    -- 28 cards in pyramid (7 rows)
    o.stock = {}
    o.waste = {}
    o.selected_idx = nil  -- selected pyramid card index for pairing
    o.selected_waste = false
    return o
end

--[[
Pyramid layout: 7 rows, row i has i cards
Row 1: index 1
Row 2: indices 2-3
Row 3: indices 4-6
Row 4: indices 7-10
Row 5: indices 11-15
Row 6: indices 16-21
Row 7: indices 22-28

Card at index i covers:
  - left child: at start of next row + position offset
  - right child: left child + 1
]]

function PyramidGame:getRow(idx)
    if idx <= 1 then return 1 end
    if idx <= 3 then return 2 end
    if idx <= 6 then return 3 end
    if idx <= 10 then return 4 end
    if idx <= 15 then return 5 end
    if idx <= 21 then return 6 end
    return 7
end

function PyramidGame:getRowStart(row)
    local starts = {1, 2, 4, 7, 11, 16, 22}
    return starts[row]
end

function PyramidGame:getChildIndices(idx)
    local row = self:getRow(idx)
    if row >= 7 then return nil, nil end
    local pos_in_row = idx - self:getRowStart(row)
    local next_row_start = self:getRowStart(row + 1)
    return next_row_start + pos_in_row, next_row_start + pos_in_row + 1
end

function PyramidGame:isUncovered(idx)
    local left, right = self:getChildIndices(idx)
    if not left then return true end  -- bottom row
    return self.pyramid[left] == nil and self.pyramid[right] == nil
end

function PyramidGame:deal()
    local deck = Card.shuffle(Card.createDeck())

    self.pyramid = {}
    self.stock = {}
    self.waste = {}
    self.selected_idx = nil
    self.selected_waste = false
    self.moves = 0
    self.score = 0
    self.elapsed_time = 0
    self.start_time = os.time()
    self.timer_running = true
    self:clearHistory()

    -- Deal 28 cards to pyramid, all face-up
    for i = 1, 28 do
        local card = deck[i]
        card.face_up = true
        self.pyramid[i] = card
    end

    -- Remaining 24 cards to stock
    for i = 29, 52 do
        deck[i].face_up = false
        table.insert(self.stock, deck[i])
    end
end

-- Check if two cards sum to 13
function PyramidGame:sumTo13(card1, card2)
    return card1.rank + card2.rank == 13
end

-- Remove a King (rank 13) solo
function PyramidGame:removeKing(source_type, idx)
    local card
    if source_type == "pyramid" then
        card = self.pyramid[idx]
        if not card or not self:isUncovered(idx) then return false end
    elseif source_type == "waste" then
        if #self.waste == 0 then return false end
        card = self.waste[#self.waste]
    else
        return false
    end

    if card.rank ~= 13 then return false end

    self:saveState()
    if source_type == "pyramid" then
        self.pyramid[idx] = nil
    else
        table.remove(self.waste)
    end

    self.moves = self.moves + 1
    self.score = self.score + 10
    return true
end

-- Remove a pair of cards summing to 13
function PyramidGame:removePair(type1, idx1, type2, idx2)
    local card1, card2

    if type1 == "pyramid" then
        card1 = self.pyramid[idx1]
        if not card1 or not self:isUncovered(idx1) then return false end
    elseif type1 == "waste" then
        if #self.waste == 0 then return false end
        card1 = self.waste[#self.waste]
    else
        return false
    end

    if type2 == "pyramid" then
        card2 = self.pyramid[idx2]
        if not card2 or not self:isUncovered(idx2) then return false end
    elseif type2 == "waste" then
        if #self.waste == 0 then return false end
        card2 = self.waste[#self.waste]
    else
        return false
    end

    if not self:sumTo13(card1, card2) then return false end

    self:saveState()

    if type1 == "pyramid" then
        self.pyramid[idx1] = nil
    else
        table.remove(self.waste)
    end

    if type2 == "pyramid" then
        self.pyramid[idx2] = nil
    else
        table.remove(self.waste)
    end

    self.moves = self.moves + 1
    self.score = self.score + 20
    return true
end

function PyramidGame:drawFromStock()
    if #self.stock == 0 then return false end

    self:saveState()
    local card = table.remove(self.stock)
    card.face_up = true
    table.insert(self.waste, card)
    self.moves = self.moves + 1
    return true
end

function PyramidGame:autoMoveToFoundation()
    return false
end

function PyramidGame:checkWin()
    for i = 1, 28 do
        if self.pyramid[i] then return false end
    end
    return true
end

function PyramidGame:getHint()
    -- Look for Kings to remove
    for i = 1, 28 do
        if self.pyramid[i] and self.pyramid[i].rank == 13 and self:isUncovered(i) then
            return {type = "king", idx = i}
        end
    end

    if #self.waste > 0 and self.waste[#self.waste].rank == 13 then
        return {type = "king_waste"}
    end

    -- Look for pairs in pyramid
    for i = 1, 28 do
        if self.pyramid[i] and self:isUncovered(i) then
            for j = i + 1, 28 do
                if self.pyramid[j] and self:isUncovered(j) then
                    if self:sumTo13(self.pyramid[i], self.pyramid[j]) then
                        return {type = "pair", idx1 = i, idx2 = j}
                    end
                end
            end
            -- Pair with waste
            if #self.waste > 0 then
                if self:sumTo13(self.pyramid[i], self.waste[#self.waste]) then
                    return {type = "pair_waste", idx = i}
                end
            end
        end
    end

    if #self.stock > 0 then
        return {type = "draw"}
    end

    return nil
end

function PyramidGame:serializeState()
    local pyr_copy = {}
    for i = 1, 28 do
        pyr_copy[i] = self:copyCard(self.pyramid[i])
    end
    return {
        pyramid = pyr_copy,
        stock = self:copyPile(self.stock),
        waste = self:copyPile(self.waste),
        selected_idx = self.selected_idx,
        selected_waste = self.selected_waste,
    }
end

function PyramidGame:deserializeState(state)
    self.pyramid = state.pyramid
    self.stock = state.stock
    self.waste = state.waste
    self.selected_idx = state.selected_idx
    self.selected_waste = state.selected_waste
end

function PyramidGame:toSaveData()
    local state = self:serializeState()
    state.moves = self.moves
    state.score = self.score
    state.elapsed_time = self:getElapsedTime()
    return state
end

function PyramidGame:fromSaveData(data)
    if not data then return false end
    self.pyramid = data.pyramid or {}
    self.stock = data.stock or {}
    self.waste = data.waste or {}
    self.selected_idx = nil
    self.selected_waste = false
    self.moves = data.moves or 0
    self.score = data.score or 0
    self.elapsed_time = data.elapsed_time or 0
    self.start_time = os.time()
    self.timer_running = true
    self:clearHistory()
    return true
end

return PyramidGame
