fx_version 'cerulean'
game 'gta5'

author 'Chip'
description 'Street Blackout System For More Random RP'
version '1.0.0'

lua54 'yes'

shared_scripts {
    '@ox_lib/init.lua', 
    'config.lua'
}

client_scripts {
    'client.lua'
}

server_scripts {
    'server.lua'
}

dependencies {
    'ox_lib' 
}