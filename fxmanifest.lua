fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name        'dkl_rupi'
description 'Gang-Missionssystem für QBX mit ox_inventory und ox_target'
author      'derkleinlord'
version     '1.0.0'

-- Abhängigkeiten
dependencies {
    'qbx_core',
    'ox_inventory',
    'ox_target',
    'ox_lib',
    'oxmysql',
}

-- Gemeinsame Skripte (client + server)
shared_scripts {
    '@ox_lib/init.lua',
    'config.lua',
    'shared/utils.lua',
}

-- Nur client
client_scripts {
    'client/main.lua',
}

-- Nur server
server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/main.lua',
}

-- Dateizugriff für ox_lib Menüs
files {
    'config.lua',
}
