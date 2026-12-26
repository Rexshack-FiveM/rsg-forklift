fx_version 'cerulean'
game 'gta5'
name 'rsg-forklift'
author 'RexShack'
version '1.0.0'
repository 'https://github.com/Rexshack-FiveM/rsg-forklift'
description 'RSG forklift job for FiveM for GTA V Enhanced: sort crates in the Alpha Mail warehouse and load five vans over the conveyor belt'
shared_scripts { '@rsg-core/shared/locale.lua', '@rsg-core/shared/callback.lua', 'shared/config.lua' }
client_scripts { 'client/room.lua', 'client/main.lua' }
server_scripts { '@rsg-core/shared/economy.lua', '@rsg-core/shared/employment.lua', 'server/main.lua' }
ui_page 'html/index.html'
files { 'html/*', 'locales/*.json' }
dependencies { 'rsg-core' }
