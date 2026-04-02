local Card = require("lib/card")

local BaseGame = {}

function BaseGame:extend(o)
    o = o or {}
    setmetatable(o, self)
    self.__index = self
    return o
end

function BaseGame:new()
    local o = {
        moves = 0,
        score = 0,
        -- Timer
        start_time = nil,
        elapsed_time = 0,
        timer_running = false,
        -- Undo history
        history = {},
        max_history = 100,
    }
    setmetatable(o, self)
    self.__index = self
    return o
end

-- Deep copy helpers (delegates to Card module)
function BaseGame:copyCard(card)
    return Card.copyCard(card)
end

function BaseGame:copyPile(pile)
    return Card.copyPile(pile)
end

-- Timer functions
function BaseGame:startTimer()
    self.start_time = os.time()
    self.timer_running = true
end

function BaseGame:stopTimer()
    if self.timer_running and self.start_time then
        self.elapsed_time = self.elapsed_time + (os.time() - self.start_time)
        self.start_time = nil
        self.timer_running = false
    end
end

function BaseGame:getElapsedTime()
    local total = self.elapsed_time
    if self.timer_running and self.start_time then
        total = total + (os.time() - self.start_time)
    end
    return total
end

function BaseGame:formatTime(seconds)
    if not seconds then seconds = self:getElapsedTime() end
    local mins = math.floor(seconds / 60)
    local secs = seconds % 60
    return string.format("%d:%02d", mins, secs)
end

-- Undo system
function BaseGame:saveState()
    local state = self:serializeState()
    state.moves = self.moves
    state.score = self.score
    table.insert(self.history, state)
    if #self.history > self.max_history then
        table.remove(self.history, 1)
    end
end

function BaseGame:undo()
    if #self.history == 0 then
        return false
    end
    local state = table.remove(self.history)
    self.moves = state.moves
    self.score = state.score
    self:deserializeState(state)
    return true
end

function BaseGame:canUndo()
    return #self.history > 0
end

function BaseGame:clearHistory()
    self.history = {}
end

-- Remove the last saved state (for failed/no-op moves)
function BaseGame:popState()
    if #self.history > 0 then
        table.remove(self.history)
    end
end

-- Abstract methods: each game must override these
function BaseGame:deal()
    error("BaseGame:deal() must be overridden")
end

function BaseGame:checkWin()
    error("BaseGame:checkWin() must be overridden")
end

function BaseGame:getHint()
    return nil
end

function BaseGame:autoMove()
    return false
end

-- Serialize/deserialize game-specific state for undo
function BaseGame:serializeState()
    error("BaseGame:serializeState() must be overridden")
end

function BaseGame:deserializeState(state)
    error("BaseGame:deserializeState() must be overridden")
end

-- Save/load for persistence
function BaseGame:toSaveData()
    error("BaseGame:toSaveData() must be overridden")
end

function BaseGame:fromSaveData(data)
    error("BaseGame:fromSaveData() must be overridden")
end

return BaseGame
