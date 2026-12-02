fx_version 'cerulean'
game 'gta5'
lua54 'yes'
name 'vanta-recyclejob'
author 'Vanta Core (based on qb-recyclejob by Kakarot)'
description 'Recycling warehouse job for Vanta Core: packages, materials and the materials counter, all decided by the server'
version '3.0.0'
repository 'https://github.com/Vanta-Core-FiveM/vanta-recyclejob'

-- Resources and configs that refer to qb-recyclejob keep working.
provide 'qb-recyclejob'

shared_scripts {
    '@vanta-core/shared/locale.lua',
    'locales/en.lua',
    'locales/*.lua',
    'config.lua',
}

-- No PolyZone, qb-menu or qb-input needed: lib/zones.lua does the box checks and the counter is in the page.
client_scripts {
    'lib/client.lua',
    'lib/zones.lua',
    'client/main.lua',
}

server_script 'server/main.lua'

ui_page 'html/index.html'

files {
    'html/index.html',
    'html/vanta.css',
    'html/counter.css',
    'html/app.js',
}

dependency 'vanta-core'
