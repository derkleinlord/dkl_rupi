-- =====================================================
-- dkl_rupi – Client-seitige Hauptlogik
-- =====================================================
-- Zuständig für:
--   • NPC Spawning (statisch & dynamisch)
--   • ox_target Interaktion am NPC
--   • ox_lib Kontext-Menü
--   • Missions-Zonen (ox_target Sphere-Zones)
--   • Blips / Wegpunkte / Marker
--   • HUD-Anzeige (verbleibende Zeit)
-- =====================================================

-- =====================================================
-- ZUSTANDSVARIABLEN
-- =====================================================
local npcEntity       = nil   -- Gespawnter Ped
local npcBlip         = nil   -- Blip des NPCs auf der Karte
local activeMission   = nil   -- Aktuelle Missions-Daten (vom Server)
local missionBlip     = nil   -- Blip des Missionsziels
local missionZoneName = nil   -- Name der ox_target Zone (für Cleanup)
local hudText         = nil   -- Text für die Missions-HUD-Anzeige

-- =====================================================
-- NPC VERWALTUNG
-- =====================================================

-- Existierenden NPC entfernen und ox_target lösen
local function RemoveNPC()
    if npcEntity and DoesEntityExist(npcEntity) then
        exports.ox_target:removeLocalEntity(npcEntity)
        DeleteEntity(npcEntity)
        npcEntity = nil
    end
end

-- NPC-Blip erstellen oder erneuern
local function UpdateNPCBlip(coords)
    if npcBlip then
        RemoveBlip(npcBlip)
        npcBlip = nil
    end
    if Config.NPC.blip.enabled then
        npcBlip = AddBlipForCoord(coords.x, coords.y, coords.z)
        SetBlipSprite(npcBlip,       Config.NPC.blip.sprite)
        SetBlipColour(npcBlip,       Config.NPC.blip.color)
        SetBlipScale(npcBlip,        Config.NPC.blip.scale)
        SetBlipAsShortRange(npcBlip, true)
        BeginTextCommandSetBlipName('STRING')
        AddTextComponentString(Config.NPC.blip.label)
        EndTextCommandSetBlipName(npcBlip)
    end
end

-- Ped spawnen, einfrieren und ox_target setzen
local function SpawnNPC(position)
    RemoveNPC()

    local modelHash = GetHashKey(Config.NPC.model)

    -- Modell laden
    RequestModel(modelHash)
    local waited = 0
    while not HasModelLoaded(modelHash) and waited < 5000 do
        Wait(100)
        waited = waited + 100
    end
    if not HasModelLoaded(modelHash) then
        if Config.Debug then
            print('[dkl_rupi] Fehler: NPC-Modell konnte nicht geladen werden – ' .. Config.NPC.model)
        end
        return
    end

    -- Ped erstellen
    npcEntity = CreatePed(4, modelHash, position.x, position.y, position.z, position.w, false, true)

    -- Ped unverwundbar und statisch machen
    SetEntityAsMissionEntity(npcEntity, true, true)
    SetPedDiesWhenInjured(npcEntity, false)
    SetEntityInvincible(npcEntity, true)
    SetPedFleeAttributes(npcEntity, 0, false)
    SetPedCombatAttributes(npcEntity, 46, true)
    SetBlockingOfNonTemporaryEvents(npcEntity, true)
    FreezeEntityPosition(npcEntity, true)
    SetEntityProofs(npcEntity, true, true, true, true, true, true, true, true)

    SetModelAsNoLongerNeeded(modelHash)

    -- ox_target Interaktion am Ped registrieren
    exports.ox_target:addLocalEntity(npcEntity, {
        {
            name     = 'dkl_rupi_talk',
            label    = Config.NPC.targetLabel,
            icon     = Config.NPC.targetIcon,
            distance = Config.NPC.targetDistance,
            onSelect = function()
                TriggerServerEvent('dkl_rupi:server:openMenu')
            end,
        },
    })

    if Config.Debug then
        print(('[dkl_rupi] NPC gespawnt: %.2f / %.2f / %.2f')
            :format(position.x, position.y, position.z))
    end
end

-- NPC beim Ressourcenstart initialisieren
CreateThread(function()
    -- Warten bis das Framework initialisiert ist
    Wait(1000)

    if Config.NPC.mode == 'static' then
        -- Statischer NPC – steht immer an derselben Stelle
        SpawnNPC(Config.NPC.staticPosition)
        UpdateNPCBlip(Config.NPC.staticPosition)

    elseif Config.NPC.mode == 'dynamic' then
        -- Dynamischer NPC – wechselt zwischen mehreren Positionen
        local index = 1
        while true do
            local pos = Config.NPC.dynamicPositions[index]
            SpawnNPC(pos)
            UpdateNPCBlip(pos)

            Wait(Config.NPC.dynamicInterval * 1000)

            index = index + 1
            if index > #Config.NPC.dynamicPositions then
                index = 1
            end
        end
    end
end)

-- =====================================================
-- MISSIONS-UI AUFRÄUMEN
-- =====================================================
local function ClearMissionUI()
    -- Blip entfernen
    if missionBlip then
        RemoveBlip(missionBlip)
        missionBlip = nil
    end
    -- ox_target Zone entfernen
    if missionZoneName then
        exports.ox_target:removeZone(missionZoneName)
        missionZoneName = nil
    end
    -- Wegpunkt löschen
    SetWaypointOff()
    -- HUD-Text löschen
    hudText       = nil
    activeMission = nil
end

-- =====================================================
-- MISSIONSZONE EINRICHTEN
-- =====================================================
local function SetupMissionZone(mission)
    if not mission or not mission.targets or #mission.targets == 0 then
        return
    end

    -- Bei 'collect_items' mit NPC-Rückgabe brauchen wir keine separate Zone
    if mission.type == 'collect_items' and mission.returnToNPC then
        return
    end

    local target   = mission.targets[1]
    local zoneName = 'dkl_rupi_zone_' .. mission.id

    -- Blip auf der Karte
    missionBlip = AddBlipForCoord(target.coords.x, target.coords.y, target.coords.z)
    SetBlipSprite(missionBlip,       target.blipSprite or 1)
    SetBlipColour(missionBlip,       target.blipColor  or 1)
    SetBlipScale(missionBlip,        0.8)
    SetBlipAsShortRange(missionBlip, false)
    BeginTextCommandSetBlipName('STRING')
    AddTextComponentString(target.blipLabel or 'Missionsziel')
    EndTextCommandSetBlipName(missionBlip)

    -- Blip-Route (GPS-Führung)
    SetBlipRoute(missionBlip,       true)
    SetBlipRouteColour(missionBlip, target.blipColor or 1)

    -- Wegpunkt setzen
    SetNewWaypoint(target.coords.x, target.coords.y)

    -- ox_target Sphere-Zone für die Interaktion am Zielort
    missionZoneName = zoneName
    exports.ox_target:addSphereZone({
        name    = zoneName,
        coords  = target.coords,
        radius  = target.radius or Config.Marker.interactDist,
        debug   = Config.Debug,
        options = {
            {
                name     = 'dkl_rupi_complete',
                label    = target.label or 'Auftrag abschließen',
                icon     = target.icon  or 'fas fa-check',
                distance = math.min(target.radius or 3.0, Config.NPC.targetDistance),
                onSelect = function()
                    TriggerServerEvent('dkl_rupi:server:completeMission', mission.id)
                end,
            },
        },
    })

    if Config.Debug then
        print('[dkl_rupi] Missionszone eingerichtet: ' .. zoneName)
    end
end

-- =====================================================
-- HUD – FRAME-RENDER UND TIMER-UPDATE
-- =====================================================

-- Jeder Frame: HUD-Text und Marker zeichnen
CreateThread(function()
    while true do
        Wait(0)

        -- Missions-HUD (verbleibende Zeit)
        if hudText then
            DrawRect(0.5, 0.024, 0.26, 0.036, 10, 10, 10, 190)
            SetTextFont(4)
            SetTextScale(0.0, 0.28)
            SetTextColour(255, 255, 255, 255)
            SetTextDropshadow(0, 0, 0, 0, 255)
            SetTextEntry('STRING')
            AddTextComponentString(hudText)
            SetTextCentre(true)
            DrawText(0.5, 0.008)
        end

        -- Bodenmarker am Missionsziel (nur wenn Marker aktiviert)
        if activeMission and activeMission.targets then
            local playerCoords = GetEntityCoords(PlayerPedId())
            for _, target in ipairs(activeMission.targets) do
                if target.marker then
                    local dist = #(playerCoords - target.coords)
                    if dist < Config.Marker.drawDistance then
                        DrawMarker(
                            Config.Marker.type,
                            target.coords.x, target.coords.y, target.coords.z,
                            0.0, 0.0, 0.0,
                            0.0, 0.0, 0.0,
                            Config.Marker.scale.x, Config.Marker.scale.y, Config.Marker.scale.z,
                            Config.Marker.color.r, Config.Marker.color.g,
                            Config.Marker.color.b, Config.Marker.color.a,
                            false, true, 2, false, nil, nil, false
                        )
                    end
                end
            end
        end
    end
end)

-- Jede Sekunde: HUD-Text aktualisieren
CreateThread(function()
    while true do
        Wait(1000)
        if activeMission and activeMission.endTime then
            local remaining = math.max(0, math.floor((activeMission.endTime - GetGameTimer()) / 1000))
            hudText = ('🎯 %s  |  ⏱ %s'):format(activeMission.name, FormatTime(remaining))
            if remaining <= 0 then
                hudText = nil
                -- Das Timeout erkennt der Server selbst; hier nur HUD aufräumen
            end
        else
            hudText = nil
        end
    end
end)

-- =====================================================
-- KONTEXT-MENÜ (ox_lib)
-- =====================================================

-- Menü-Daten vom Server empfangen und Menü anzeigen
RegisterNetEvent('dkl_rupi:client:openMenu', function(data)
    if not data then return end

    local options = {}

    -- ── Aktive Mission vorhanden ──────────────────────
    if data.activeMission then
        local m   = data.activeMission
        local rem = data.timeRemaining or 0

        -- Mission-Info (nicht anklickbar)
        options[#options + 1] = {
            title       = '📋 ' .. m.name,
            description = m.description .. '\n⏱ Verbleibend: ' .. FormatTime(rem),
            disabled    = true,
        }

        -- Abgabe beim NPC (nur bei collect_items)
        if m.type == 'collect_items' and m.returnToNPC then
            options[#options + 1] = {
                title       = '✅ Auftrag abgeben',
                description = 'Ware abgeben und Auftrag abschließen.',
                icon        = 'fas fa-check-circle',
                onSelect    = function()
                    TriggerServerEvent('dkl_rupi:server:completeMission', m.id)
                end,
            }
        end

        -- Auftrag abbrechen
        options[#options + 1] = {
            title       = '❌ Auftrag abbrechen',
            description = data.hasFreeCancel
                and 'Freiabbruch verfügbar – kein Rufverlust.'
                or  'Achtung: Rufverlust beim Abbrechen!',
            icon        = 'fas fa-times-circle',
            onSelect    = function()
                TriggerServerEvent('dkl_rupi:server:cancelMission')
            end,
        }

    -- ── Cooldown aktiv ────────────────────────────────
    elseif data.cooldown and data.cooldown > 0 then
        options[#options + 1] = {
            title       = '⏳ Cooldown aktiv',
            description = ('Nächster Auftrag in: %s'):format(FormatTime(data.cooldown)),
            disabled    = true,
        }

    -- ── Neuen Auftrag annehmen ────────────────────────
    else
        -- Aktuellen Rufwert anzeigen
        options[#options + 1] = {
            title       = ('📌 Gang-Ruf: %d'):format(data.reputation or 0),
            description = 'Aktueller Ruf eurer Gang.',
            disabled    = true,
        }

        if data.availableMissions and data.availableMissions > 0 then
            options[#options + 1] = {
                title       = '🎯 Auftrag annehmen',
                description = ('Zufälligen Auftrag annehmen. (%d verfügbar)')
                    :format(data.availableMissions),
                icon        = 'fas fa-handshake',
                onSelect    = function()
                    TriggerServerEvent('dkl_rupi:server:acceptMission')
                end,
            }
        else
            options[#options + 1] = {
                title       = '⚠️ Kein Auftrag verfügbar',
                description = 'Euer Ruf ist zu niedrig für alle verfügbaren Aufträge.',
                disabled    = true,
            }
        end
    end

    lib.registerContext({
        id      = 'dkl_rupi_menu',
        title   = 'Gang-Auftraggeber',
        options = options,
    })
    lib.showContext('dkl_rupi_menu')
end)

-- =====================================================
-- MISSIONS-EVENTS (vom Server)
-- =====================================================

-- Mission gestartet
RegisterNetEvent('dkl_rupi:client:missionStarted', function(missionData)
    if not missionData then return end

    -- Endzeit für den lokalen Timer berechnen
    missionData.endTime = GetGameTimer() + (missionData.timeLimit * 1000)
    activeMission       = missionData

    -- Benachrichtigung
    lib.notify({
        title       = 'Auftrag angenommen',
        description = missionData.name .. '\n' .. missionData.description,
        type        = 'inform',
        duration    = Config.Notifications.duration,
    })

    -- Zone und Blip einrichten
    SetupMissionZone(missionData)
end)

-- Mission erfolgreich abgeschlossen
RegisterNetEvent('dkl_rupi:client:missionCompleted', function(reward)
    ClearMissionUI()

    -- Belohnungstext zusammenstellen
    local desc = Config.Notifications.missionSuccess
    if reward then
        if reward.type == 'money' then
            desc = desc .. ('\n💵 +$%d'):format(reward.amount)
        elseif reward.type == 'black_money' then
            desc = desc .. ('\n💰 +$%d (Schwarzgeld)'):format(reward.amount)
        elseif reward.type == 'weapon' then
            desc = desc .. '\n🔫 Waffe erhalten'
        elseif reward.type == 'item' then
            desc = desc .. ('\n📦 %dx %s'):format(reward.count or 1, reward.item or '?')
        end
    end

    lib.notify({
        title    = 'Auftrag abgeschlossen',
        description = desc,
        type     = 'success',
        duration = Config.Notifications.duration,
    })
end)

-- Mission fehlgeschlagen (Timeout oder Server-Fehler)
RegisterNetEvent('dkl_rupi:client:missionFailed', function(reason)
    ClearMissionUI()

    lib.notify({
        title       = 'Auftrag fehlgeschlagen',
        description = reason or Config.Notifications.missionFailed,
        type        = 'error',
        duration    = Config.Notifications.duration,
    })
end)

-- Mission abgebrochen
RegisterNetEvent('dkl_rupi:client:missionCancelled', function(isFree)
    ClearMissionUI()

    lib.notify({
        title       = 'Auftrag abgebrochen',
        description = isFree
            and Config.Notifications.missionCancelFree
            or  Config.Notifications.missionCancelled,
        type        = isFree and 'inform' or 'error',
        duration    = Config.Notifications.duration,
    })
end)

-- Allgemeine Benachrichtigung vom Server
RegisterNetEvent('dkl_rupi:client:notify', function(message, notifType)
    lib.notify({
        title       = 'Gang-System',
        description = message,
        type        = notifType or 'inform',
        duration    = Config.Notifications.duration,
    })
end)

-- =====================================================
-- CLEANUP BEIM RESSOURCEN-STOP
-- =====================================================
AddEventHandler('onResourceStop', function(resourceName)
    if resourceName ~= GetCurrentResourceName() then return end

    RemoveNPC()

    if npcBlip then
        RemoveBlip(npcBlip)
        npcBlip = nil
    end

    ClearMissionUI()
end)
