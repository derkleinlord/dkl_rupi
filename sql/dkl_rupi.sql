-- =====================================================
-- dkl_rupi – Datenbankschema
-- =====================================================
-- Führe diese Datei einmalig in deiner FiveM-Datenbank
-- aus, um alle nötigen Tabellen anzulegen.
-- =====================================================

-- Gang-Reputation
-- Speichert den Rufwert jeder Gang dauerhaft.
CREATE TABLE IF NOT EXISTS `dkl_rupi_reputation` (
    `id`         INT          NOT NULL AUTO_INCREMENT,
    `gang_name`  VARCHAR(50)  NOT NULL,
    `reputation` INT          NOT NULL DEFAULT 0,
    `updated_at` TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
    PRIMARY KEY (`id`),
    UNIQUE KEY `uq_gang_name` (`gang_name`),
    KEY `idx_gang_name` (`gang_name`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Aktive Missionen pro Gang
-- Jede Gang kann maximal eine aktive Mission haben.
CREATE TABLE IF NOT EXISTS `dkl_rupi_active_missions` (
    `id`               INT          NOT NULL AUTO_INCREMENT,
    `gang_name`        VARCHAR(50)  NOT NULL,
    `mission_id`       VARCHAR(100) NOT NULL,
    `start_time`       TIMESTAMP    NOT NULL DEFAULT CURRENT_TIMESTAMP,
    `start_time_unix`  BIGINT       NOT NULL,
    `player_citizenid` VARCHAR(50)      NULL,
    PRIMARY KEY (`id`),
    UNIQUE KEY `uq_gang_name` (`gang_name`),
    KEY `idx_gang_name` (`gang_name`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Cooldowns pro Gang
-- Hält fest, bis wann eine Gang keine neue Mission annehmen darf.
CREATE TABLE IF NOT EXISTS `dkl_rupi_cooldowns` (
    `id`              INT         NOT NULL AUTO_INCREMENT,
    `gang_name`       VARCHAR(50) NOT NULL,
    `expires_at`      TIMESTAMP   NOT NULL,
    `expires_at_unix` BIGINT      NOT NULL,
    PRIMARY KEY (`id`),
    UNIQUE KEY `uq_gang_name` (`gang_name`),
    KEY `idx_gang_name` (`gang_name`),
    KEY `idx_expires_at` (`expires_at`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;

-- Tägliche Freiabbrüche pro Gang
-- Einmal pro Tag darf eine Gang einen Auftrag ohne Rufverlust abbrechen.
CREATE TABLE IF NOT EXISTS `dkl_rupi_free_cancels` (
    `id`           INT         NOT NULL AUTO_INCREMENT,
    `gang_name`    VARCHAR(50) NOT NULL,
    `cancel_date`  DATE        NOT NULL,
    `cancel_count` INT         NOT NULL DEFAULT 0,
    PRIMARY KEY (`id`),
    UNIQUE KEY `uq_gang_date` (`gang_name`, `cancel_date`),
    KEY `idx_gang_name` (`gang_name`)
) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci;
