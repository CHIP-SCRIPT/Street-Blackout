local activePoles = {}
local poleIdCounter = 0

if Config.Framework == 'esx' then
    ESX = ESX
    if Config.UseOldESX then
        ESX = nil
        TriggerEvent('esx:getSharedObject', function(obj) ESX = obj end)
    end
end

RegisterServerEvent('mb_poledamage:reportDamage')
AddEventHandler('mb_poledamage:reportDamage', function(coords, poleEntity)
    local source = source
    
    poleIdCounter = poleIdCounter + 1
    local poleId = poleIdCounter
    
    activePoles[poleId] = {
        coords = coords,
        damagedBy = source,
        timestamp = os.time()
    }
    
    print(string.format('[Pole Damage] Pole #%d damaged at coords: %.2f, %.2f, %.2f', poleId, coords.x, coords.y, coords.z))
    
    print(string.format('[Pole Damage] Broadcasting damage event to all clients for pole #%d', poleId))
    TriggerClientEvent('mb_poledamage:createDamagedPole', -1, poleId, {x = coords.x, y = coords.y, z = coords.z})
    
    if Config.DiscordLog then
        local playerName = GetPlayerName(source)
        local identifier = GetPlayerIdentifiers(source)[1] or 'Unknown'
        SendDiscordLog('⚡ Power Pole Damaged', string.format(
            '**Player:** %s (%s)\n**Location:** %d, %d, %d\n**Pole ID:** %d',
            playerName, identifier, math.floor(coords.x), math.floor(coords.y), math.floor(coords.z), poleId
        ))
    end
    
    if Config.Framework == 'ox' then
        TriggerClientEvent('ox_lib:notify', source, {
            title = 'Power Pole Damaged',
            description = 'You crashed into a power pole! Local power grid affected.',
            type = 'warning',
            icon = Config.NotifyIcon
        })
    else
        TriggerClientEvent('esx:showNotification', source, '~y~You crashed into a power pole! Local power grid affected.')
    end
end)

RegisterServerEvent('mb_poledamage:repairPole')
AddEventHandler('mb_poledamage:repairPole', function(poleId)
    local source = source
    
    if not activePoles[poleId] then
        print(string.format('[Pole Damage] Pole #%d not found or already repaired', poleId))
        return
    end
    
    local duration = os.time() - activePoles[poleId].timestamp
    local minutes = math.floor(duration / 60)
    local seconds = duration % 60
    
    print(string.format('[Pole Damage] Pole #%d repaired after %dm %ds', poleId, minutes, seconds))
    
    local coords = activePoles[poleId].coords
    activePoles[poleId] = nil
    
    TriggerClientEvent('mb_poledamage:restorePole', -1, poleId)
    
    if Config.Framework == 'ox' then
        TriggerClientEvent('ox_lib:notify', source, {
            title = 'Pole Repaired',
            description = 'Power pole repaired! Power restored to the area.',
            type = 'success',
            icon = Config.NotifyIcon
        })
    else
        TriggerClientEvent('esx:showNotification', source, '~g~Power pole repaired! Power restored to the area.')
    end
    
    if Config.DiscordLog then
        local playerName = GetPlayerName(source)
        local identifier = GetPlayerIdentifiers(source)[1] or 'Unknown'
        SendDiscordLog('✅ Power Pole Repaired', string.format(
            '**Repaired By:** %s (%s)\n**Location:** %d, %d, %d\n**Pole ID:** %d\n**Duration:** %dm %ds',
            playerName, identifier, math.floor(coords.x), math.floor(coords.y), math.floor(coords.z), poleId, minutes, seconds
        ))
    end
end)

function SendDiscordLog(title, message)
    if not Config.DiscordWebhook or Config.DiscordWebhook == 'INSERT_WEBHOOK_HERE' then
        return
    end
    
    local embed = {
        {
            ["color"] = 3158326,
            ["title"] = title,
            ["description"] = message,
            ["footer"] = {
                ["text"] = os.date("%d/%m/%Y - %X")
            }
        }
    }
    
    PerformHttpRequest(Config.DiscordWebhook, function(err, text, headers) end, 'POST', json.encode({username = 'Power Pole System', embeds = embed}), {['Content-Type'] = 'application/json'})
end

RegisterCommand('checkpoles', function(source, args, rawCommand)
    local hasPermission = false
    
    if Config.Framework == 'ox' then
        hasPermission = IsPlayerAceAllowed(source, 'command.checkpoles')
    else
        local xPlayer = ESX.GetPlayerFromId(source)
        if xPlayer then
            hasPermission = IsPlayerAceAllowed(source, 'command.checkpoles') or xPlayer.getGroup() == 'admin' or xPlayer.getGroup() == 'superadmin'
        end
    end
    
    if not hasPermission then return end
    
    local count = 0
    for poleId, data in pairs(activePoles) do
        count = count + 1
        print(string.format('[Pole Damage] Pole #%d at %d, %d, %d', poleId, math.floor(data.coords.x), math.floor(data.coords.y), math.floor(data.coords.z)))
    end
    
    if count == 0 then
        print('[Pole Damage] No damaged poles')
    end
    
    if Config.Framework == 'ox' then
        TriggerClientEvent('ox_lib:notify', source, {
            title = 'Pole Status',
            description = 'Damaged poles: ' .. count .. '\nCheck console for details',
            type = 'info',
            icon = Config.NotifyIcon
        })
    else
        TriggerClientEvent('esx:showNotification', source, 'Damaged poles: ' .. count .. '\nCheck console')
    end
end, false)