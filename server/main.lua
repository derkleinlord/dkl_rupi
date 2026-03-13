-- =====================================================
-- dkl_rupi – Server-seitige Hauptlogik
-- =====================================================
-- Hier laufen alle sicherheitsrelevanten Prüfungen:
--   • Gang-Mitgliedschaft
--   • Cooldowns / Zeitlimits
--   • Item-Validierung
--   • Rufänderungen
--   • Belohnungsverteilung
-- Der Client bekommt niemals vertrauenswürdige Daten
-- für Belohnungen oder Abschlüsse.
-- =====================================================

-- =====================================================
-- IN-MEMORY CACHE (wird beim Start aus der DB befüllt)
-- =====================================================
local gangMissions    = {}  -- [gangName] = { missionId, startTime, playerCitizenId }
local gangCooldowns   = {}  -- [gangName] = unixTimestamp (Ablaufzeit)
local gangReputation  = {}  -- [gangName] = number (Rufwert)
local gangFreeCancels = {}  -- [gangName] = count (heute bereits genutzte Freiabbrüche)

-- =====================================================
-- HILFSFUNKTIONEN – GANG & VALIDIERUNG
-- =====================================================

-- Gibt den QBX-Player zurück oder nil
local function GetQBXPlayer(source)
    return exports.qbx_core:GetPlayer(source)
end

-- Gangname des Spielers auslesen
local function GetPlayerGang(player)
    if not player or not player.PlayerData or not player.PlayerData.gang then
        return 'none'
    end
    return player.PlayerData.gang.name or 'none'
end

-- Einfache Client-Benachrichtigung
local function NotifyPlayer(source, message, notifType)
    TriggerClientEvent('dkl_rupi:client:notify', source, message, notifType or 'inform')
end

-- Alle Online-Spieler einer Gang benachrichtigen
local function NotifyGang(gangName, event, ...)
    local players = exports.qbx_core:GetQBPlayers()
    for playerId, player in pairs(players) do
        if player and player.PlayerData and player.PlayerData.gang then
            if player.PlayerData.gang.name:lower() == gangName:lower() then
                TriggerClientEvent(event, playerId, ...)
            end
        end
    end
end

-- Anzahl der PD-Spieler im aktiven Dienst ermitteln
local function GetPDOnlineCount()
    local count   = 0
    local players = exports.qbx_core:GetQBPlayers()
    for _, player in pairs(players) do
        if player and player.PlayerData and player.PlayerData.job then
            local jobName  = player.PlayerData.job.name
            local onDuty   = player.PlayerData.job.onduty
            if onDuty then
                for _, pdJob in ipairs(Config.PD.jobs) do
                    if jobName == pdJob then
                        count = count + 1
                        break
                    end
                end
            end
        end
    end
    return count
end

-- =====================================================
-- HILFSFUNKTIONEN – REPUTATION
-- =====================================================

-- Aktuellen Rufwert einer Gang aus Cache (oder DB) laden
local function GetReputation(gangName)
    if gangReputation[gangName] ~= nil then
        return gangReputation[gangName]
    end
    -- Aus Datenbank nachladen
    local result = MySQL.scalar.await(
        'SELECT reputation FROM dkl_rupi_reputation WHERE gang_name = ?',
        { gangName }
    )
    gangReputation[gangName] = result or Config.Reputation.startReputation
    return gangReputation[gangName]
end

-- Ruf einer Gang ändern und sofort in DB speichern
local function ChangeReputation(gangName, amount)
    local current = GetReputation(gangName)
    local newRep  = math.max(
        Config.Reputation.minReputation,
        math.min(Config.Reputation.maxReputation, current + amount)
    )
    gangReputation[gangName] = newRep

    MySQL.execute(
        'INSERT INTO dkl_rupi_reputation (gang_name, reputation) VALUES (?, ?) '
        .. 'ON DUPLICATE KEY UPDATE reputation = ?',
        { gangName, newRep, newRep }
    )

    if Config.Debug then
        print(('[dkl_rupi] Ruf geändert – Gang: %s | %d → %d (%+d)')
            :format(gangName, current, newRep, amount))
    end
    return newRep
end

-- =====================================================
-- HILFSFUNKTIONEN – COOLDOWN
-- =====================================================

-- Prüft, ob ein Cooldown noch aktiv ist
local function HasActiveCooldown(gangName)
    if not gangCooldowns[gangName] then return false end
    return os.time() < gangCooldowns[gangName]
end

-- Verbleibende Cooldown-Sekunden
local function GetCooldownRemaining(gangName)
    if not HasActiveCooldown(gangName) then return 0 end
    return gangCooldowns[gangName] - os.time()
end

-- Cooldown setzen und in DB persistieren
local function SetCooldown(gangName, duration)
    local expiry = os.time() + duration
    gangCooldowns[gangName] = expiry

    MySQL.execute(
        'INSERT INTO dkl_rupi_cooldowns (gang_name, expires_at, expires_at_unix) '
        .. 'VALUES (?, FROM_UNIXTIME(?), ?) '
        .. 'ON DUPLICATE KEY UPDATE expires_at = FROM_UNIXTIME(?), expires_at_unix = ?',
        { gangName, expiry, expiry, expiry, expiry }
    )
end

-- =====================================================
-- HILFSFUNKTIONEN – FREIABBRUCH
-- =====================================================

-- Prüft, ob die Gang heute noch einen Freiabbruch hat
local function HasFreeCancel(gangName)
    local today  = os.date('%Y-%m-%d')
    local result = MySQL.scalar.await(
        'SELECT cancel_count FROM dkl_rupi_free_cancels WHERE gang_name = ? AND cancel_date = ?',
        { gangName, today }
    )
    return (result or 0) < Config.FreeCancel.count
end

-- Freiabbruch verbrauchen
local function UseFreeCancel(gangName)
    local today = os.date('%Y-%m-%d')
    MySQL.execute(
        'INSERT INTO dkl_rupi_free_cancels (gang_name, cancel_date, cancel_count) VALUES (?, ?, 1) '
        .. 'ON DUPLICATE KEY UPDATE cancel_count = cancel_count + 1',
        { gangName, today }
    )
    gangFreeCancels[gangName] = (gangFreeCancels[gangName] or 0) + 1
end

-- =====================================================
-- HILFSFUNKTIONEN – MISSIONEN
-- =====================================================

-- Anzahl verfügbarer Missionen für den aktuellen Rufwert
local function GetAvailableMissionsCount(gangName)
    local rep   = GetReputation(gangName)
    local count = 0
    for _, mission in ipairs(Config.Missions) do
        if rep >= mission.minReputation then
            count = count + 1
        end
    end
    return count
end

-- Zufällige Mission basierend auf dem Rufwert auswählen
local function GetRandomMission(gangName)
    local rep       = GetReputation(gangName)
    local available = {}
    for _, mission in ipairs(Config.Missions) do
        if rep >= mission.minReputation then
            available[#available + 1] = mission
        end
    end
    if #available == 0 then return nil end
    return available[math.random(1, #available)]
end

-- Aktive Mission in Cache + DB speichern
local function SaveActiveMission(gangName, missionId, citizenId)
    local startTime = os.time()
    gangMissions[gangName] = {
        missionId       = missionId,
        startTime       = startTime,
        playerCitizenId = citizenId,
    }
    MySQL.execute(
        'INSERT INTO dkl_rupi_active_missions '
        .. '(gang_name, mission_id, start_time_unix, player_citizenid) '
        .. 'VALUES (?, ?, ?, ?) '
        .. 'ON DUPLICATE KEY UPDATE mission_id = ?, start_time_unix = ?, player_citizenid = ?',
        { gangName, missionId, startTime, citizenId, missionId, startTime, citizenId }
    )
end

-- Aktive Mission aus Cache + DB löschen
local function ClearActiveMission(gangName)
    gangMissions[gangName] = nil
    MySQL.execute('DELETE FROM dkl_rupi_active_missions WHERE gang_name = ?', { gangName })
end

-- =====================================================
-- HILFSFUNKTIONEN – BELOHNUNGEN
-- =====================================================

-- Ausgewählte Belohnung an einen Spieler ausgeben
local function GiveReward(source, rewardConfig)
    if not rewardConfig then return nil end

    local player = GetQBXPlayer(source)
    if not player then return nil end

    local given = {}

    if rewardConfig.type == 'money' then
        if not rewardConfig.amount then return nil end
        local amount = math.random(rewardConfig.amount.min or 0, rewardConfig.amount.max or 0)
        player.Functions.AddMoney('cash', amount, 'dkl_rupi_mission')
        given = { type = 'money', amount = amount }

    elseif rewardConfig.type == 'black_money' then
        if not rewardConfig.amount then return nil end
        local amount = math.random(rewardConfig.amount.min or 0, rewardConfig.amount.max or 0)
        player.Functions.AddMoney('black_money', amount, 'dkl_rupi_mission')
        given = { type = 'black_money', amount = amount }

    elseif rewardConfig.type == 'weapon' then
        if not rewardConfig.weapon then return nil end
        -- Waffenname muss klein geschrieben sein (ox_inventory-Konvention)
        local weaponItem = rewardConfig.weapon:lower()
        exports.ox_inventory:AddItem(source, weaponItem, 1, { ammo = rewardConfig.ammo or 0 })
        given = { type = 'weapon', weapon = weaponItem }

    elseif rewardConfig.type == 'item' then
        if not rewardConfig.item or not rewardConfig.count then return nil end
        local count = math.random(rewardConfig.count.min or 1, rewardConfig.count.max or 1)
        exports.ox_inventory:AddItem(source, rewardConfig.item, count)
        given = { type = 'item', item = rewardConfig.item, count = count }
    end

    if Config.Debug then
        print(('[dkl_rupi] Belohnung vergeben – Spieler: %s | Typ: %s'):format(source, given.type or '?'))
    end

    return given
end

-- =====================================================
-- MISSIONS-TIMEOUT HANDLER
-- =====================================================

-- Wird aufgerufen, wenn eine Mission die Zeitgrenze überschritten hat
local function HandleMissionTimeout(gangName)
    if not gangMissions[gangName] then return end

    if Config.Debug then
        print(('[dkl_rupi] Missions-Timeout – Gang: %s'):format(gangName))
    end

    ClearActiveMission(gangName)
    SetCooldown(gangName, Config.Cooldowns.fail)
    ChangeReputation(gangName, -Config.Reputation.failLoss)

    -- Alle Online-Gangmitglieder informieren
    NotifyGang(gangName, 'dkl_rupi:client:missionFailed', Config.Notifications.missionFailed)
end

-- Periodische Prüfung abgelaufener Missionen (alle 30 Sekunden)
CreateThread(function()
    while true do
        Wait(30000)
        local now = os.time()
        for gangName, mission in pairs(gangMissions) do
            if mission and mission.missionId and mission.startTime then
                local cfg     = GetMissionById(mission.missionId)
                local elapsed = now - mission.startTime
                if cfg and elapsed > cfg.timeLimit then
                    HandleMissionTimeout(gangName)
                end
            end
        end
    end
end)

-- =====================================================
-- DATENBANK-INITIALISIERUNG
-- =====================================================
CreateThread(function()
    -- Kurz warten bis oxmysql bereit ist
    Wait(1000)

    -- Reputation laden
    local reps = MySQL.query.await('SELECT gang_name, reputation FROM dkl_rupi_reputation')
    if reps then
        for _, row in ipairs(reps) do
            gangReputation[row.gang_name] = row.reputation
        end
    end

    -- Aktive (nicht abgelaufene) Cooldowns laden
    local cds = MySQL.query.await(
        'SELECT gang_name, expires_at_unix FROM dkl_rupi_cooldowns WHERE expires_at > NOW()'
    )
    if cds then
        for _, row in ipairs(cds) do
            gangCooldowns[row.gang_name] = row.expires_at_unix
        end
    end

    -- Aktive Missionen laden
    local missions = MySQL.query.await(
        'SELECT gang_name, mission_id, start_time_unix, player_citizenid FROM dkl_rupi_active_missions'
    )
    if missions then
        for _, row in ipairs(missions) do
            gangMissions[row.gang_name] = {
                missionId       = row.mission_id,
                startTime       = row.start_time_unix,
                playerCitizenId = row.player_citizenid,
            }
        end
    end

    -- Heutige Freiabbrüche laden
    local freeCancels = MySQL.query.await(
        'SELECT gang_name, cancel_count FROM dkl_rupi_free_cancels WHERE cancel_date = CURDATE()'
    )
    if freeCancels then
        for _, row in ipairs(freeCancels) do
            gangFreeCancels[row.gang_name] = row.cancel_count
        end
    end

    if Config.Debug then
        print(('[dkl_rupi] Daten geladen – Reputationen: %d | Missionen: %d')
            :format(reps and #reps or 0, missions and #missions or 0))
    end
end)

-- =====================================================
-- NETZWERK-EVENTS
-- =====================================================

-- ---------------------------------------------------
-- Menü öffnen – Spieler spricht den NPC an
-- ---------------------------------------------------
RegisterNetEvent('dkl_rupi:server:openMenu', function()
    local src    = source
    local player = GetQBXPlayer(src)
    if not player then return end

    local gangName = GetPlayerGang(player)

    -- Gang-Mitgliedschaft prüfen
    if not IsOfficialGang(gangName) then
        NotifyPlayer(src, Config.Notifications.noGang, 'error')
        return
    end

    -- Menü-Daten zusammenstellen
    local menuData = {
        gangName          = gangName,
        reputation        = GetReputation(gangName),
        cooldown          = GetCooldownRemaining(gangName),
        availableMissions = GetAvailableMissionsCount(gangName),
        activeMission     = nil,
        hasFreeCancel     = false,
        timeRemaining     = 0,
    }

    -- Aktive Mission prüfen
    if gangMissions[gangName] then
        local mission    = gangMissions[gangName]
        local cfg        = GetMissionById(mission.missionId)
        if cfg then
            local elapsed   = os.time() - mission.startTime
            local remaining = math.max(0, cfg.timeLimit - elapsed)

            if remaining > 0 then
                -- Mission ist noch gültig → in Menü-Daten aufnehmen
                menuData.activeMission = {
                    id          = cfg.id,
                    name        = cfg.name,
                    description = cfg.description,
                    type        = cfg.type,
                    returnToNPC = cfg.returnToNPC,
                }
                menuData.timeRemaining = remaining
                menuData.hasFreeCancel = HasFreeCancel(gangName)
            else
                -- Zeit bereits abgelaufen → Timeout-Handler aufrufen
                HandleMissionTimeout(gangName)
            end
        end
    end

    TriggerClientEvent('dkl_rupi:client:openMenu', src, menuData)
end)

-- ---------------------------------------------------
-- Auftrag annehmen
-- ---------------------------------------------------
RegisterNetEvent('dkl_rupi:server:acceptMission', function()
    local src    = source
    local player = GetQBXPlayer(src)
    if not player then return end

    local gangName  = GetPlayerGang(player)
    local citizenId = player.PlayerData.citizenid

    -- Sicherheitsprüfungen
    if not IsOfficialGang(gangName) then
        NotifyPlayer(src, Config.Notifications.noGang, 'error')
        return
    end

    -- Bereits eine Mission aktiv?
    if gangMissions[gangName] then
        local cfg     = GetMissionById(gangMissions[gangName].missionId)
        local elapsed = os.time() - gangMissions[gangName].startTime
        if cfg and elapsed <= cfg.timeLimit then
            NotifyPlayer(src, Config.Notifications.alreadyMission, 'warning')
            return
        end
        -- Abgelaufene Mission aufräumen
        ClearActiveMission(gangName)
    end

    -- Cooldown aktiv?
    if HasActiveCooldown(gangName) then
        NotifyPlayer(src, Config.Notifications.cooldownActive, 'warning')
        return
    end

    -- Zufällige, verfügbare Mission auswählen
    local mission = GetRandomMission(gangName)
    if not mission then
        NotifyPlayer(src, Config.Notifications.reputationTooLow, 'error')
        return
    end

    -- PD-Anforderung prüfen
    if mission.requiresPD then
        if GetPDOnlineCount() < Config.PD.minOnline then
            NotifyPlayer(src, Config.Notifications.pdNotEnough, 'error')
            return
        end
    end

    -- Mission speichern
    SaveActiveMission(gangName, mission.id, citizenId)

    -- Missions-Item an den Spieler ausgeben
    if mission.giveItem then
        exports.ox_inventory:AddItem(src, mission.giveItem.name, mission.giveItem.count or 1)
    end

    -- Missions-Daten an Client senden (sicherheitsunkritische Anzeige-Infos)
    TriggerClientEvent('dkl_rupi:client:missionStarted', src, {
        id            = mission.id,
        name          = mission.name,
        description   = mission.description,
        type          = mission.type,
        timeLimit     = mission.timeLimit,
        targets       = mission.targets,
        giveItem      = mission.giveItem,
        returnToNPC   = mission.returnToNPC,
        requiredItems = mission.requiredItems,
    })

    if Config.Debug then
        print(('[dkl_rupi] Mission angenommen – Gang: %s | Mission: %s | Spieler: %s')
            :format(gangName, mission.id, citizenId))
    end
end)

-- ---------------------------------------------------
-- Auftrag abschließen
-- ---------------------------------------------------
RegisterNetEvent('dkl_rupi:server:completeMission', function(clientMissionId)
    local src    = source
    local player = GetQBXPlayer(src)
    if not player then return end

    local gangName = GetPlayerGang(player)

    -- Sicherheitsprüfungen
    if not IsOfficialGang(gangName) then
        NotifyPlayer(src, Config.Notifications.noGang, 'error')
        return
    end

    if not gangMissions[gangName] then
        NotifyPlayer(src, Config.Notifications.noActiveMission, 'error')
        return
    end

    local cachedMission = gangMissions[gangName]

    -- Missions-ID abgleichen (Anti-Exploit: Client kann keine fremde Mission abschließen)
    if cachedMission.missionId ~= clientMissionId then
        if Config.Debug then
            print(('[dkl_rupi] EXPLOIT-VERSUCH – Spieler %s schickte falsche Mission-ID: %s')
                :format(src, tostring(clientMissionId)))
        end
        NotifyPlayer(src, 'Ungültige Mission.', 'error')
        return
    end

    local cfg = GetMissionById(cachedMission.missionId)
    if not cfg then
        NotifyPlayer(src, 'Mission nicht gefunden.', 'error')
        return
    end

    -- Zeitlimit prüfen (server-seitig)
    local elapsed = os.time() - cachedMission.startTime
    if elapsed > cfg.timeLimit then
        HandleMissionTimeout(gangName)
        return
    end

    -- Typ-spezifische Item-Validierung (server-seitig)
    if cfg.type == 'collect_items' and cfg.requiredItems then
        -- Prüfe ob alle benötigten Items vorhanden sind
        for _, required in ipairs(cfg.requiredItems) do
            local count = exports.ox_inventory:Search(src, 'count', required.name)
            if (count or 0) < required.count then
                NotifyPlayer(src, Config.Notifications.itemNotFound, 'error')
                return
            end
        end
        -- Items serverseitig entfernen
        for _, required in ipairs(cfg.requiredItems) do
            exports.ox_inventory:RemoveItem(src, required.name, required.count)
        end

    elseif (cfg.type == 'deliver_item' or cfg.type == 'place_item') and cfg.giveItem then
        -- Prüfe ob das Missions-Item noch im Inventar ist
        local count = exports.ox_inventory:Search(src, 'count', cfg.giveItem.name)
        if (count or 0) < (cfg.giveItem.count or 1) then
            NotifyPlayer(src, Config.Notifications.itemNotFound, 'error')
            return
        end
        exports.ox_inventory:RemoveItem(src, cfg.giveItem.name, cfg.giveItem.count or 1)
    end

    -- Mission abschließen
    ClearActiveMission(gangName)
    SetCooldown(gangName, Config.Cooldowns.success)

    -- Ruf erhöhen
    local repGain = cfg.repGain or Config.Reputation.successGain
    ChangeReputation(gangName, repGain)

    -- Belohnung auswählen und ausgeben
    local rewardConfig = SelectReward(cfg.rewards)
    local givenReward  = GiveReward(src, rewardConfig)

    -- Client benachrichtigen
    TriggerClientEvent('dkl_rupi:client:missionCompleted', src, givenReward)

    if Config.Debug then
        print(('[dkl_rupi] Mission abgeschlossen – Gang: %s | Mission: %s | Ruf+%d')
            :format(gangName, cfg.id, repGain))
    end
end)

-- ---------------------------------------------------
-- Auftrag abbrechen
-- ---------------------------------------------------
RegisterNetEvent('dkl_rupi:server:cancelMission', function()
    local src    = source
    local player = GetQBXPlayer(src)
    if not player then return end

    local gangName = GetPlayerGang(player)

    -- Sicherheitsprüfungen
    if not IsOfficialGang(gangName) then
        NotifyPlayer(src, Config.Notifications.noGang, 'error')
        return
    end

    if not gangMissions[gangName] then
        NotifyPlayer(src, Config.Notifications.noActiveMission, 'error')
        return
    end

    local cachedMission = gangMissions[gangName]
    local cfg           = GetMissionById(cachedMission.missionId)

    -- Missions-Item zurücknehmen (falls vorhanden)
    if cfg and cfg.giveItem then
        local count = exports.ox_inventory:Search(src, 'count', cfg.giveItem.name)
        if count and count > 0 then
            exports.ox_inventory:RemoveItem(
                src,
                cfg.giveItem.name,
                math.min(count, cfg.giveItem.count or 1)
            )
        end
    end

    -- Freiabbruch prüfen
    local isFree = HasFreeCancel(gangName)

    -- Mission löschen
    ClearActiveMission(gangName)
    SetCooldown(gangName, Config.Cooldowns.cancel)

    if isFree then
        -- Kostenloser Abbruch – kein Rufverlust
        UseFreeCancel(gangName)
    else
        -- Normaler Abbruch – Rufverlust
        ChangeReputation(gangName, -Config.Reputation.cancelLoss)
    end

    -- Client benachrichtigen
    TriggerClientEvent('dkl_rupi:client:missionCancelled', src, isFree)

    if Config.Debug then
        print(('[dkl_rupi] Mission abgebrochen – Gang: %s | Frei: %s')
            :format(gangName, tostring(isFree)))
    end
end)
