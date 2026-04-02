local BaseGame = require("lib/base_game")
local Card = require("lib/card")

local GolfGame = BaseGame:extend{}

function GolfGame:new()
    local o = BaseGame.new(self)
    o.tableau = {{}, {}, {}, {}, {}, {}, {}}
    o.stock = {}
    o.waste = {}
    o.wrap_kings = false  -- whether K wraps to A
    return o
end

function GolfGame:deal()
    local deck = Card.shuffle(Card.createDeck())

    self.tableau = {{}, {}, {}, {}, {}, {}, {}}
    self.stock = {}
    self.waste = {}
    self.moves = 0
    self.score = 0
    self.elapsed_time = 0
    self.start_time = os.time()
    self.timer_running = true
    self:clearHistory()

    -- Deal 35 cards: 7 columns of 5, all face-up
    local idx = 1
    for col = 1, 7 do
        for row = 1, 5 do
            local card = deck[idx]
            card.face_up = true
            table.insert(self.tableau[col], card)
            idx = idx + 1
        end
    end

    -- Remaining 17 cards to stock
    for i = idx, 52 do
        deck[i].face_up = false
        table.insert(self.stock, deck[i])
    end

    -- Turn first stock card to waste
    local first = table.remove(self.stock)
    first.face_up = true
    table.insert(self.waste, first)
end

-- Can play card onto waste if +/-1 rank
function GolfGame:canPlayToWaste(card)
    if #self.waste == 0 then return false end
    local top = self.waste[#self.waste]
    local diff = math.abs(card.rank - top.rank)
    if diff == 1 then return true end
    if self.wrap_kings and diff == 12 then return true end  -- K-A wrap
    return false
end

function GolfGame:playToWaste(col_idx)
    local col = self.tableau[col_idx]
    if #col == 0 then return false end

    local card = col[#col]
    if not self:canPlayToWaste(card) then return false end

    self:saveState()
    table.remove(col)
    table.insert(self.waste, card)
    self.moves = self.moves + 1
    self.score = self.score + 10
    return true
end

function GolfGame:drawFromStock()
    if #self.stock == 0 then return false end

    self:saveState()
    local card = table.remove(self.stock)
    card.face_up = true
    table.insert(self.waste, card)
    self.moves = self.moves + 1
    return true
end

function GolfGame:autoMoveToFoundation()
    -- Auto-play any tableau card that matches
    for t = 1, 7 do
        if #self.tableau[t] > 0 then
            if self:canPlayToWaste(self.tableau[t][#self.tableau[t]]) then
                return self:playToWaste(t)
            end
        end
    end
    return false
end

function GolfGame:checkWin()
    for t = 1, 7 do
        if #self.tableau[t] > 0 then
            return false
        end
    end
    return true
end

function GolfGame:getHint()
    for t = 1, 7 do
        if #self.tableau[t] > 0 then
            if self:canPlayToWaste(self.tableau[t][#self.tableau[t]]) then
                return {type = "play", tableau = t}
            end
        end
    end

    if #self.stock > 0 then
        return {type = "draw"}
    end

    return nil
end

function GolfGame:serializeState()
    local tabs = {}
    for i = 1, 7 do tabs[i] = self:copyPile(self.tableau[i]) end
    return {
        tableau = tabs,
        stock = self:copyPile(self.stock),
        waste = self:copyPile(self.waste),
    }
end

function GolfGame:deserializeState(state)
    self.tableau = state.tableau
    self.stock = state.stock
    self.waste = state.waste
end

function GolfGame:toSaveData()
    local state = self:serializeState()
    state.moves = self.moves
    state.score = self.score
    state.elapsed_time = self:getElapsedTime()
    return state
end

function GolfGame:fromSaveData(data)
    if not data then return false end
    self.tableau = data.tableau or {{}, {}, {}, {}, {}, {}, {}}
    self.stock = data.stock or {}
    self.waste = data.waste or {}
    self.moves = data.moves or 0
    self.score = data.score or 0
    self.elapsed_time = data.elapsed_time or 0
    self.start_time = os.time()
    self.timer_running = true
    self:clearHistory()
    return true
end

return GolfGame
