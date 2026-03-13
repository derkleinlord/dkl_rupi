-- =====================================================
-- dkl_rupi – Gemeinsame Hilfsfunktionen (shared)
-- Wird sowohl auf dem Client als auch auf dem Server
-- geladen. Enthält nur Framework-unabhängige Helfer.
-- =====================================================

-- Mission anhand ihrer ID aus dem Config-Pool suchen
---@param id string  Missions-ID
---@return table|nil
function GetMissionById(id)
    for _, mission in ipairs(Config.Missions) do
        if mission.id == id then
            return mission
        end
    end
    return nil
end

-- Prüft, ob eine Gang in der offiziellen Whitelist steht
---@param gangName string
---@return boolean
function IsOfficialGang(gangName)
    if not gangName or gangName == '' or gangName == 'none' then
        return false
    end
    local lower = gangName:lower()
    for _, gang in ipairs(Config.OfficialGangs) do
        if gang:lower() == lower then
            return true
        end
    end
    return false
end

-- Sekunden in lesbare Zeit (MM:SS) umwandeln
---@param seconds number
---@return string
function FormatTime(seconds)
    local m = math.floor(seconds / 60)
    local s = seconds % 60
    return string.format('%d:%02d', m, s)
end

-- Zufällige Belohnung aus einem Pool nach Gewichtung wählen
---@param rewardsConfig table  rewards-Konfiguration einer Mission
---@return table|nil
function SelectReward(rewardsConfig)
    if not rewardsConfig or not rewardsConfig.pool or #rewardsConfig.pool == 0 then
        return nil
    end

    -- Bei fester Belohnung immer den ersten Eintrag zurückgeben
    if rewardsConfig.type == 'fixed' then
        return rewardsConfig.pool[1]
    end

    -- Zufällige Auswahl anhand der Chance-Gewichtung
    local totalChance = 0
    for _, reward in ipairs(rewardsConfig.pool) do
        totalChance = totalChance + (reward.chance or 0)
    end

    if totalChance <= 0 then
        return rewardsConfig.pool[1]
    end

    local roll      = math.random(1, totalChance)
    local cumulative = 0
    for _, reward in ipairs(rewardsConfig.pool) do
        cumulative = cumulative + (reward.chance or 0)
        if roll <= cumulative then
            return reward
        end
    end

    -- Fallback (sollte nie erreicht werden)
    return rewardsConfig.pool[1]
end
