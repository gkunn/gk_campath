fx_version 'cerulean'
game 'gta5'
lua54 'yes'

name 'gk_campath'
author 'gkun'
description 'Reusable cinematic camera path system for location inserts'
version '1.0.0'

shared_scripts {
    '@ox_lib/init.lua',
    'config.lua',
}

client_scripts {
    'client/playback.lua',
    'client/freecam.lua',
    'client/editor.lua',
    'client/main.lua',
}

server_scripts {
    '@oxmysql/lib/MySQL.lua',
    'server/main.lua',
}

ui_page 'html/index.html'

files {
    'html/index.html',
    'html/style.css',
    'html/app.js',
}

dependencies {
    'oxmysql',
    'ox_lib',
}
