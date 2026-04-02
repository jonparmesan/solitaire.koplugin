local DataStorage = require("datastorage")
local LuaSettings = require("luasettings")

local Stats = {}

function Stats:new(game_id)
    local o = {
        game_id = game_id,
        stats_path = DataStorage:getSettingsDir() .. "/cardgames_stats.lua",
        old_stats_path = DataStorage:getSettingsDir() .. "/solitaire_stats.lua",
    }
    setmetatable(o, self)
    self.__index = self
    o:load()
    return o
end

function Stats:getDefaults()
    return {
        games_played = 0,
        games_won = 0,
        games_lost = 0,
        total_score = 0,
        best_score = 0,
        total_moves = 0,
        fewest_moves = 0,
        total_time = 0,
        best_time = 0,
        current_win_streak = 0,
        longest_win_streak = 0,
        current_lose_streak = 0,
        leaderboard = {},
        max_leaderboard = 10,
    }
end

function Stats:load()
    -- Try loading from new multi-game stats file
    local ok, settings = pcall(LuaSettings.open, LuaSettings, self.stats_path)
    if ok and settings then
        local all_stats = settings:readSetting("stats")
        if all_stats and all_stats[self.game_id] then
            self.all_stats = all_stats
            self:loadGameStats(all_stats[self.game_id])
            return
        end
        self.all_stats = all_stats or {}
    else
        self.all_stats = {}
    end

    -- Migration: try loading old solitaire stats for klondike
    if self.game_id == "klondike" then
        local mig_ok, mig_settings = pcall(LuaSettings.open, LuaSettings, self.old_stats_path)
        if mig_ok and mig_settings then
            local old_data = mig_settings:readSetting("stats")
            if old_data then
                self:loadGameStats(old_data)
                self.all_stats[self.game_id] = self:exportGameStats()
                self:save()
                return
            end
        end
    end

    -- Defaults
    local defaults = self:getDefaults()
    for k, v in pairs(defaults) do
        self[k] = v
    end
end

function Stats:loadGameStats(data)
    local defaults = self:getDefaults()
    for k, v in pairs(defaults) do
        self[k] = data[k] or v
    end
    if type(self.leaderboard) ~= "table" then
        self.leaderboard = {}
    end
    self.max_leaderboard = defaults.max_leaderboard
end

function Stats:exportGameStats()
    local data = {}
    local defaults = self:getDefaults()
    for k, _ in pairs(defaults) do
        data[k] = self[k]
    end
    return data
end

function Stats:getGameStats()
    return self:exportGameStats()
end

function Stats:save()
    self.all_stats[self.game_id] = self:exportGameStats()
    local settings = LuaSettings:open(self.stats_path)
    settings:saveSetting("stats", self.all_stats)
    settings:flush()
end

function Stats:recordWin(score, moves, time_seconds)
    self.games_played = self.games_played + 1
    self.games_won = self.games_won + 1

    self.total_score = self.total_score + score
    if score > self.best_score then
        self.best_score = score
    end

    self.total_moves = self.total_moves + moves
    if self.fewest_moves == 0 or moves < self.fewest_moves then
        self.fewest_moves = moves
    end

    self.total_time = self.total_time + time_seconds
    if self.best_time == 0 or time_seconds < self.best_time then
        self.best_time = time_seconds
    end

    self.current_win_streak = self.current_win_streak + 1
    self.current_lose_streak = 0
    if self.current_win_streak > self.longest_win_streak then
        self.longest_win_streak = self.current_win_streak
    end

    self:addToLeaderboard(score, moves, time_seconds)
    self:save()
end

function Stats:recordLoss()
    self.games_played = self.games_played + 1
    self.games_lost = self.games_lost + 1

    self.current_win_streak = 0
    self.current_lose_streak = self.current_lose_streak + 1

    self:save()
end

function Stats:addToLeaderboard(score, moves, time_seconds)
    local entry = {
        score = score,
        moves = moves,
        time = time_seconds,
        date = os.date("%Y-%m-%d %H:%M"),
    }

    local inserted = false
    for i, existing in ipairs(self.leaderboard) do
        if score > existing.score then
            table.insert(self.leaderboard, i, entry)
            inserted = true
            break
        end
    end

    if not inserted then
        table.insert(self.leaderboard, entry)
    end

    while #self.leaderboard > self.max_leaderboard do
        table.remove(self.leaderboard)
    end
end

function Stats:getWinPercentage()
    if self.games_played == 0 then return 0 end
    return math.floor((self.games_won / self.games_played) * 100)
end

function Stats:getAverageScore()
    if self.games_won == 0 then return 0 end
    return math.floor(self.total_score / self.games_won)
end

function Stats:getAverageMoves()
    if self.games_won == 0 then return 0 end
    return math.floor(self.total_moves / self.games_won)
end

function Stats:getAverageTime()
    if self.games_won == 0 then return 0 end
    return math.floor(self.total_time / self.games_won)
end

function Stats:formatTime(seconds)
    if not seconds or seconds == 0 then return "--:--" end
    local mins = math.floor(seconds / 60)
    local secs = seconds % 60
    return string.format("%d:%02d", mins, secs)
end

function Stats:getStatsText()
    local lines = {}

    table.insert(lines, "══════ GAME STATISTICS ══════")
    table.insert(lines, "")
    table.insert(lines, string.format("Games Played:    %d", self.games_played))
    table.insert(lines, string.format("Games Won:       %d", self.games_won))
    table.insert(lines, string.format("Games Lost:      %d", self.games_lost))
    table.insert(lines, string.format("Win Rate:        %d%%", self:getWinPercentage()))
    table.insert(lines, "")
    table.insert(lines, "── Scores ──")
    table.insert(lines, string.format("Best Score:      %d", self.best_score))
    table.insert(lines, string.format("Average Score:   %d", self:getAverageScore()))
    table.insert(lines, "")
    table.insert(lines, "── Moves ──")
    table.insert(lines, string.format("Fewest Moves:    %s",
        self.fewest_moves > 0 and tostring(self.fewest_moves) or "--"))
    table.insert(lines, string.format("Average Moves:   %s",
        self.games_won > 0 and tostring(self:getAverageMoves()) or "--"))
    table.insert(lines, "")
    table.insert(lines, "── Time ──")
    table.insert(lines, string.format("Best Time:       %s", self:formatTime(self.best_time)))
    table.insert(lines, string.format("Average Time:    %s", self:formatTime(self:getAverageTime())))
    table.insert(lines, "")
    table.insert(lines, "── Streaks ──")
    table.insert(lines, string.format("Current Streak:  %d wins", self.current_win_streak))
    table.insert(lines, string.format("Longest Streak:  %d wins", self.longest_win_streak))

    return table.concat(lines, "\n")
end

function Stats:getLeaderboardText()
    if #self.leaderboard == 0 then
        return "No games won yet!\n\nWin a game to see your scores here."
    end

    local lines = {}
    table.insert(lines, "══════ BEST SCORES ══════")
    table.insert(lines, "")

    for i, entry in ipairs(self.leaderboard) do
        local time_str = self:formatTime(entry.time)
        table.insert(lines, string.format(
            "#%d  Score: %d  Moves: %d  Time: %s",
            i, entry.score, entry.moves, time_str
        ))
        table.insert(lines, string.format("     %s", entry.date))
        if i < #self.leaderboard then
            table.insert(lines, "")
        end
    end

    return table.concat(lines, "\n")
end

function Stats:reset()
    local defaults = self:getDefaults()
    for k, v in pairs(defaults) do
        self[k] = v
    end
    self:save()
end

return Stats
