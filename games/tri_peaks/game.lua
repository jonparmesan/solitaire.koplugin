local BaseGame = require("lib/base_game")
local Card = require("lib/card")

local TriPeaksGame = BaseGame:extend{}

function TriPeaksGame:new()
    local o = BaseGame.new(self)
    o.peaks = {}    -- 28 card slots in pyramid arrangement
    o.stock = {}
    o.waste = {}
    o.combo = 0     -- current combo chain length
    return o
end

--[[
Peak layout (28 cards):
Row 0:       0           1           2         (3 peak tops)
Row 1:     3   4       5   6       7   8       (6 cards)
Row 2:    9 10 11    12 13 14    15 16 17      (9 cards)
Row 3:  18 19 20 21 22 23 24 25 26 27         (10 cards, bottom row)

Each card covers two below it:
Card i covers: left_child = i*2 + offset, right_child = i*2 + offset + 1
Peak structure uses fixed positions.
]]

-- Map from position index to {row, col} and parent relationships
function TriPeaksGame:getChildIndices(idx)
    -- Row 0 (indices 1-3): peaks
    if idx == 1 then return 4, 5 end
    if idx == 2 then return 6, 7 end
    if idx == 3 then return 8, 9 end
    -- Row 1 (indices 4-9)
    if idx == 4 then return 10, 11 end
    if idx == 5 then return 11, 12 end
    if idx == 6 then return 13, 14 end
    if idx == 7 then return 14, 15 end
    if idx == 8 then return 16, 17 end
    if idx == 9 then return 17, 18 end
    -- Row 2 (indices 10-18) -> Row 3 (indices 19-28)
    -- Peak 1: 10->19,20  11->20,21  12->21,22
    -- Peak 2: 13->22,23  14->23,24  15->24,25
    -- Peak 3: 16->25,26  17->26,27  18->27,28
    if idx == 10 then return 19, 20 end
    if idx == 11 then return 20, 21 end
    if idx == 12 then return 21, 22 end
    if idx == 13 then return 22, 23 end
    if idx == 14 then return 23, 24 end
    if idx == 15 then return 24, 25 end
    if idx == 16 then return 25, 26 end
    if idx == 17 then return 26, 27 end
    if idx == 18 then return 27, 28 end
    -- Row 3 has no children
    return nil, nil
end

-- A card is uncovered if both children are removed (nil)
function TriPeaksGame:isUncovered(idx)
    if idx >= 19 then return true end  -- Bottom row always uncovered
    local left, right = self:getChildIndices(idx)
    if not left then return true end
    local left_clear = self.peaks[left] == nil
    local right_clear = self.peaks[right] == nil
    return left_clear and right_clear
end

function TriPeaksGame:deal()
    local deck = Card.shuffle(Card.createDeck())

    self.peaks = {}
    self.stock = {}
    self.waste = {}
    self.combo = 0
    self.moves = 0
    self.score = 0
    self.elapsed_time = 0
    self.start_time = os.time()
    self.timer_running = true
    self:clearHistory()

    -- Deal 28 cards to peaks
    for i = 1, 28 do
        local card = deck[i]
        -- Bottom row (19-28) and row 2 partially face-up isn't standard;
        -- Standard: rows 0-2 face-down, row 3 face-up
        -- Actually: row 3 (19-28) face-up, rest face-down
        if i >= 19 then
            card.face_up = true
        else
            card.face_up = false
        end
        self.peaks[i] = card
    end

    -- Remaining 24 cards to stock
    for i = 29, 52 do
        deck[i].face_up = false
        table.insert(self.stock, deck[i])
    end

    -- Turn first stock card to waste
    local first = table.remove(self.stock)
    first.face_up = true
    table.insert(self.waste, first)

    -- Flip uncovered cards
    self:flipUncovered()
end

function TriPeaksGame:flipUncovered()
    for i = 1, 28 do
        if self.peaks[i] and not self.peaks[i].face_up and self:isUncovered(i) then
            self.peaks[i].face_up = true
        end
    end
end

function TriPeaksGame:canPlay(card)
    if #self.waste == 0 then return false end
    local top = self.waste[#self.waste]
    local diff = math.abs(card.rank - top.rank)
    return diff == 1 or diff == 12  -- wrapping K-A
end

function TriPeaksGame:playCard(idx)
    local card = self.peaks[idx]
    if not card then return false end
    if not card.face_up then return false end
    if not self:isUncovered(idx) then return false end
    if not self:canPlay(card) then return false end

    self:saveState()
    self.peaks[idx] = nil
    table.insert(self.waste, card)

    self.combo = self.combo + 1
    self.moves = self.moves + 1
    self.score = self.score + self.combo * 10  -- combo bonus

    self:flipUncovered()
    return true
end

function TriPeaksGame:drawFromStock()
    if #self.stock == 0 then return false end

    self:saveState()
    local card = table.remove(self.stock)
    card.face_up = true
    table.insert(self.waste, card)

    self.combo = 0  -- break combo chain
    self.moves = self.moves + 1
    return true
end

function TriPeaksGame:autoMoveToFoundation()
    return false
end

function TriPeaksGame:checkWin()
    for i = 1, 28 do
        if self.peaks[i] then return false end
    end
    return true
end

function TriPeaksGame:getHint()
    for i = 1, 28 do
        if self.peaks[i] and self.peaks[i].face_up and self:isUncovered(i) then
            if self:canPlay(self.peaks[i]) then
                return {type = "play", peak_idx = i}
            end
        end
    end

    if #self.stock > 0 then
        return {type = "draw"}
    end

    return nil
end

function TriPeaksGame:serializeState()
    local peaks_copy = {}
    for i = 1, 28 do
        peaks_copy[i] = self:copyCard(self.peaks[i])
    end
    return {
        peaks = peaks_copy,
        stock = self:copyPile(self.stock),
        waste = self:copyPile(self.waste),
        combo = self.combo,
    }
end

function TriPeaksGame:deserializeState(state)
    self.peaks = state.peaks
    self.stock = state.stock
    self.waste = state.waste
    self.combo = state.combo
end

function TriPeaksGame:toSaveData()
    local state = self:serializeState()
    state.moves = self.moves
    state.score = self.score
    state.elapsed_time = self:getElapsedTime()
    return state
end

function TriPeaksGame:fromSaveData(data)
    if not data then return false end
    self.peaks = data.peaks or {}
    self.stock = data.stock or {}
    self.waste = data.waste or {}
    self.combo = data.combo or 0
    self.moves = data.moves or 0
    self.score = data.score or 0
    self.elapsed_time = data.elapsed_time or 0
    self.start_time = os.time()
    self.timer_running = true
    self:clearHistory()
    return true
end

return TriPeaksGame
