-- =====================================================
-- dkl_rupi – Konfigurationsdatei
-- =====================================================
-- Alle wichtigen Einstellungen lassen sich hier
-- zentral anpassen, ohne den eigentlichen Code zu
-- berühren.
-- =====================================================

Config = {}

-- =====================================================
-- NPC-KONFIGURATION
-- =====================================================
Config.NPC = {
    -- Ped-Modell des Auftraggebers
    model = 'g_m_y_lost_01',

    -- Modus: 'static' = feste Position | 'dynamic' = wechselnde Positionen
    mode = 'static',

    -- Feste Position (nur bei mode = 'static')
    -- vector4(x, y, z, heading)
    staticPosition = vector4(-2044.45, -1034.33, 9.27, 100.0),

    -- Mehrere Positionen (nur bei mode = 'dynamic')
    dynamicPositions = {
        vector4(-2044.45, -1034.33, 9.27, 100.0),
        vector4(-2068.15, -1024.33,  8.73, 270.0),
        vector4(-2055.55, -1055.43,  8.61, 180.0),
    },

    -- Intervall in Sekunden bis der NPC die nächste Position einnimmt
    dynamicInterval = 300,

    -- Blip auf der Karte
    blip = {
        enabled  = true,
        sprite   = 119,   -- Fragezeichen-Blip
        color    = 1,     -- Rot
        scale    = 0.8,
        label    = 'Gang-Auftraggeber',
    },

    -- ox_target Interaktions-Label und -Icon
    targetLabel    = 'Mit Auftraggeber sprechen',
    targetIcon     = 'fas fa-handshake',
    targetDistance = 2.5,
}

-- =====================================================
-- OFFIZIELLE GANG-WHITELIST
-- =====================================================
-- Nur Spieler dieser Gangs dürfen den NPC ansprechen.
Config.OfficialGangs = {
    'ballas',
    'vagos',
    'families',
    'maranathas',
    'lost',
    'aztecas',
    -- Weitere Gangs hier eintragen
}

-- =====================================================
-- RUHM (REPUTATION)
-- =====================================================
Config.Reputation = {
    startReputation = 0,       -- Startwert für neue Gangs
    maxReputation   = 10000,   -- Maximaler Ruf
    minReputation   = -1000,   -- Minimaler Ruf (darf negativ sein)

    -- Standard-Rufänderungen (werden durch missionsspezifische Werte überschrieben)
    successGain = 50,  -- Gewinn bei Auftragsabschluss
    cancelLoss  = 25,  -- Verlust bei Abbruch
    failLoss    = 40,  -- Verlust bei Zeitüberschreitung / Fehlschlag
}

-- =====================================================
-- COOLDOWNS (in Sekunden)
-- =====================================================
Config.Cooldowns = {
    success = 1800,  -- 30 Minuten nach erfolgreichem Auftrag
    cancel  =  900,  -- 15 Minuten nach Abbruch
    fail    = 1200,  -- 20 Minuten nach Fehlschlag
}

-- =====================================================
-- TÄGLICHER FREIABBRUCH
-- =====================================================
Config.FreeCancel = {
    -- Anzahl kostenloser Abbrüche pro Gang und Tag (kein Rufverlust)
    count     = 1,
    -- Stunde, zu der der Zähler zurückgesetzt wird (0–23, 0 = Mitternacht)
    resetHour = 0,
}

-- =====================================================
-- POLICE DEPARTMENT (PD)
-- =====================================================
Config.PD = {
    -- Mindestanzahl aktiver PD-Spieler für bestimmte Missionen
    minOnline = 2,
    -- PD-Jobs, die gezählt werden
    jobs = { 'police', 'sheriff', 'fbi', 'bcso' },
}

-- =====================================================
-- MISSIONSPOOL
-- =====================================================
-- Jede Mission wird vollständig hier definiert.
-- Felder:
--   id              – eindeutiger Bezeichner (string)
--   name            – Anzeigename
--   description     – Beschreibungstext
--   type            – Missionstyp (siehe unten)
--   minReputation   – benötigter Mindestruf der Gang
--   timeLimit       – Zeitlimit in Sekunden
--   repGain         – Rufgewinn bei Abschluss
--   requiresPD      – (optional) true = nur wenn genug PD online
--   giveItem        – (optional) Item das der Spieler erhält
--   requiredItems   – (optional) Items die der Spieler abgeben muss
--   returnToNPC     – (optional) Abgabe erfolgt beim NPC
--   targets         – Liste von Zielorten
--   rewards         – Belohnungskonfiguration
--
-- Missionstypen:
--   'deliver_item'  – Item erhalten und an Zielort abgeben
--   'collect_items' – Items beschaffen und beim NPC abgeben
--   'place_item'    – Item erhalten und an Zielort platzieren
--   'interact_zone' – Zielzone aufsuchen und interagieren
-- =====================================================
Config.Missions = {

    -- --------------------------------------------------
    -- MISSION A: Finger entsorgen
    -- --------------------------------------------------
    {
        id          = 'mission_finger',
        name        = 'Finger entsorgen',
        description = 'Entsorge belastendes Beweismaterial am Strand. Kein Zeuge darf es sehen.',
        type        = 'deliver_item',
        minReputation = 0,
        timeLimit   = 600,   -- 10 Minuten
        repGain     = 50,

        -- Item, das der Spieler zu Beginn erhält
        giveItem = {
            name  = 'finger',
            label = 'Finger (Beweismittel)',
            count = 1,
        },

        -- Zielort für die Übergabe / das Vergraben
        targets = {
            {
                label      = 'Beweismittel entsorgen',
                coords     = vector3(-1448.23, -1437.85, 0.0),
                radius     = 5.0,
                icon       = 'fas fa-trash',
                marker     = true,
                blip       = true,
                blipSprite = 1,
                blipColor  = 1,
                blipLabel  = 'Entsorgungsort',
            },
        },

        -- Belohnungen
        rewards = {
            type = 'random',  -- 'fixed' oder 'random'
            pool = {
                { type = 'money',       amount = { min = 3000, max = 5000 }, chance = 60 },
                { type = 'black_money', amount = { min = 2000, max = 3500 }, chance = 30 },
                { type = 'weapon',      weapon = 'weapon_snspistol', ammo = 50, chance = 10 },
            },
        },
    },

    -- --------------------------------------------------
    -- MISSION B: Lieferung beschaffen
    -- --------------------------------------------------
    {
        id          = 'mission_collect',
        name        = 'Lieferung beschaffen',
        description = 'Beschaffe die geforderte Ware und bringe sie zum Auftraggeber zurück.',
        type        = 'collect_items',
        minReputation = 100,
        timeLimit   = 900,   -- 15 Minuten
        repGain     = 75,

        -- Benötigte Items für die Abgabe
        requiredItems = {
            { name = 'weed_brick', label = 'Gras-Ziegel', count = 5 },
        },

        -- Abgabe erfolgt beim NPC (kein separater Zielort)
        returnToNPC = true,

        -- Belohnungen
        rewards = {
            type = 'random',
            pool = {
                { type = 'money',       amount = { min = 4000, max = 7000 }, chance = 50 },
                { type = 'black_money', amount = { min = 3000, max = 5000 }, chance = 35 },
                { type = 'item',        item   = 'lockpick', count = { min = 2, max = 5 }, chance = 15 },
            },
        },
    },

    -- --------------------------------------------------
    -- MISSION C: Wanze im PD platzieren
    -- --------------------------------------------------
    {
        id          = 'mission_bug_pd',
        name        = 'Wanze im PD platzieren',
        description = 'Platziere ein Abhörgerät im Police Department. Achte auf Polizisten!',
        type        = 'place_item',
        minReputation = 300,
        timeLimit   = 1200,  -- 20 Minuten
        repGain     = 150,
        requiresPD  = true,  -- Benötigt aktive PD-Spieler im Dienst

        -- Item, das der Spieler zu Beginn erhält
        giveItem = {
            name  = 'bug_device',
            label = 'Abhörgerät',
            count = 1,
        },

        -- Zielort im Police Department
        targets = {
            {
                label      = 'Abhörgerät platzieren',
                coords     = vector3(452.08, -987.05, 30.69),
                radius     = 2.5,
                icon       = 'fas fa-bug',
                marker     = true,
                blip       = true,
                blipSprite = 1,
                blipColor  = 3,   -- Blau
                blipLabel  = 'Zielort PD',
            },
        },

        -- Belohnungen (feste Belohnung)
        rewards = {
            type = 'fixed',
            pool = {
                { type = 'black_money', amount = { min = 8000, max = 12000 }, chance = 100 },
            },
        },
    },

    -- --------------------------------------------------
    -- MISSION D: Zeuge einschüchtern
    -- --------------------------------------------------
    {
        id          = 'mission_intimidate',
        name        = 'Zeuge einschüchtern',
        description = 'Suche den Zeugen auf und überzeuge ihn, den Mund zu halten.',
        type        = 'interact_zone',
        minReputation = 200,
        timeLimit   = 600,   -- 10 Minuten
        repGain     = 100,

        -- Zielort
        targets = {
            {
                label      = 'Zeuge konfrontieren',
                coords     = vector3(316.89, -1264.36, 29.32),
                radius     = 4.0,
                icon       = 'fas fa-user-secret',
                marker     = true,
                blip       = true,
                blipSprite = 1,
                blipColor  = 2,   -- Grün
                blipLabel  = 'Zielort',
            },
        },

        -- Belohnungen
        rewards = {
            type = 'random',
            pool = {
                { type = 'money',       amount = { min = 5000, max = 8000 }, chance = 55 },
                { type = 'black_money', amount = { min = 3500, max = 6000 }, chance = 35 },
                { type = 'item',        item   = 'armor', count = { min = 1, max = 2 }, chance = 10 },
            },
        },
    },

    -- --------------------------------------------------
    -- MISSION E: Fahrzeug umparkieren (Beispiel für neuen Typ)
    -- --------------------------------------------------
    {
        id          = 'mission_vehicle',
        name        = 'Fahrzeug umparken',
        description = 'Bringe das markierte Fahrzeug zu einem sicheren Ort.',
        type        = 'interact_zone',   -- Typ kann für eigene Logik erweitert werden
        minReputation = 150,
        timeLimit   = 900,
        repGain     = 80,

        targets = {
            {
                label      = 'Ablageort erreichen',
                coords     = vector3(-335.78, -936.64, 31.09),
                radius     = 8.0,
                icon       = 'fas fa-car',
                marker     = true,
                blip       = true,
                blipSprite = 225,  -- Fahrzeug-Blip
                blipColor  = 5,
                blipLabel  = 'Ablageort',
            },
        },

        rewards = {
            type = 'random',
            pool = {
                { type = 'money',       amount = { min = 6000, max = 9000 }, chance = 65 },
                { type = 'black_money', amount = { min = 4000, max = 6500 }, chance = 35 },
            },
        },
    },
}

-- =====================================================
-- BENACHRICHTIGUNGEN
-- =====================================================
Config.Notifications = {
    -- Anzeigedauer in Millisekunden
    duration = 5000,

    -- Texte
    noGang            = 'Du bist in keiner offiziellen Gang.',
    cooldownActive    = 'Eure Gang muss noch warten. Cooldown aktiv.',
    reputationTooLow  = 'Euer Gang-Ruf ist zu niedrig für verfügbare Aufträge.',
    missionAssigned   = 'Auftrag angenommen! Viel Erfolg.',
    missionSuccess    = 'Auftrag erfolgreich abgeschlossen! Gut gemacht.',
    missionFailed     = 'Auftrag gescheitert! Der Ruf eurer Gang wurde gesenkt.',
    missionCancelled  = 'Auftrag abgebrochen. Euer Ruf wurde gesenkt.',
    missionCancelFree = 'Auftrag abgebrochen (Freiabbruch genutzt – kein Rufverlust).',
    alreadyMission    = 'Eure Gang hat bereits einen aktiven Auftrag.',
    pdNotEnough       = 'Zu wenige Polizisten im Dienst für diesen Auftrag.',
    noActiveMission   = 'Eure Gang hat keine aktive Mission.',
    itemNotFound      = 'Du hast nicht alle benötigten Items.',
    notAtLocation     = 'Du bist nicht am richtigen Ort.',
}

-- =====================================================
-- MARKER (Missions-Bodenmarkierungen)
-- =====================================================
Config.Marker = {
    type          = 1,                        -- 1 = Pfeil nach unten
    scale         = vector3(1.5, 1.5, 1.5),
    color         = { r = 255, g = 165, b = 0, a = 150 },  -- Orange
    drawDistance  = 50.0,                     -- Ab dieser Entfernung wird der Marker gezeichnet
    interactDist  = 3.0,                      -- Interaktionsradius für Zonen
}

-- =====================================================
-- DEBUG-MODUS
-- =====================================================
-- Auf true setzen für ausführliche Konsolenausgaben
Config.Debug = false
