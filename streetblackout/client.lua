local damagedPoles = {}
local nearestPole = nil
local checkThread = false
local lastCollisionTime = 0
local lastCollisionCoords = nil
local isInBlackoutZone = false

if Config.Framework == 'esx' then
    ESX = ESX
    if Config.UseOldESX then
        ESX = nil
        Citizen.CreateThread(function()
            while ESX == nil do
                TriggerEvent('esx:getSharedObject', function(obj) ESX = obj end)
                Citizen.Wait(0)
            end
        end)
    end
end

local function ShowNotification(msg, type)
    if Config.Framework == 'ox' then
        lib.notify({
            title = 'Power Pole',
            description = msg,
            type = type or 'info',
            icon = Config.NotifyIcon
        })
    else
        if ESX then
            ESX.ShowNotification(msg)
        end
    end
end

local function IsRecentCollision(coords)
    if not lastCollisionCoords then return false end
    
    local dist = #(vector3(coords.x, coords.y, coords.z) - lastCollisionCoords)
    local timeSince = GetGameTimer() - lastCollisionTime
    
    return dist < 5.0 and timeSince < 5000
end

local function CheckBlackoutZone()
    if not Config.UseRadiusBlackout then
        local hasPoles = next(damagedPoles) ~= nil
        if hasPoles then
            print('[Pole Damage Client] Map-wide blackout active (UseRadiusBlackout = false)')
        end
        return hasPoles
    end
    
    local playerCoords = GetEntityCoords(PlayerPedId())
    
    for poleId, poleData in pairs(damagedPoles) do
        local dist = #(playerCoords - poleData.coords)
        if dist <= Config.BlackoutRadius then
            print(string.format('[Pole Damage Client] Player in blackout zone! Distance to pole #%d: %.2fm', poleId, dist))
            return true
        end
    end
    
    return false
end

Citizen.CreateThread(function()
    while true do
        Citizen.Wait(500)
        
        local shouldBeBlackedOut = CheckBlackoutZone()
        
        if shouldBeBlackedOut and not isInBlackoutZone then
            isInBlackoutZone = true
            SetArtificialLightsState(true)
            SetArtificialLightsStateAffectsVehicles(false)
            print('[Pole Damage Client] Entered blackout zone')
        elseif not shouldBeBlackedOut and isInBlackoutZone then
            isInBlackoutZone = false
            SetArtificialLightsState(false)
            SetArtificialLightsStateAffectsVehicles(true)
            print('[Pole Damage Client] Exited blackout zone')
        end
    end
end)

local function CheckMapCollision()
    local ped = PlayerPedId()
    if not IsPedInAnyVehicle(ped, false) then return end
    
    local veh = GetVehiclePedIsIn(ped, false)
    local speed = GetEntitySpeed(veh) * 3.6
    
    if speed < Config.MinimumSpeed then return end
    if not HasEntityCollidedWithAnything(veh) then return end
    
    local coords = GetEntityCoords(veh)
    local forwardVector = GetEntityForwardVector(veh)
    
    local rayHandle = StartShapeTestRay(
        coords.x, coords.y, coords.z,
        coords.x + forwardVector.x * 3.0,
        coords.y + forwardVector.y * 3.0,
        coords.z + forwardVector.z * 3.0,
        1,
        veh,
        7
    )
    
    local retval, hit, endCoords, surfaceNormal, materialHash, entityHit = GetShapeTestResultIncludingMaterial(rayHandle)
    
    if hit == 1 and endCoords then
        local hitX, hitY, hitZ = endCoords.x, endCoords.y, endCoords.z
        
        if hitX == 0.0 and hitY == 0.0 and hitZ == 0.0 then
            print('[Pole Damage Client] WARNING: Hit detected but coordinates are zero, using vehicle coords instead')
            hitX, hitY, hitZ = coords.x, coords.y, coords.z
        end
        
        local hitCoords = vector3(hitX, hitY, hitZ)
        
        print(string.format('[Pole Damage Client] Ray hit detected at: %.2f, %.2f, %.2f', hitX, hitY, hitZ))
        
        if IsRecentCollision(hitCoords) then
            return
        end
        
        local normalAngle = math.abs(surfaceNormal.z)
        
        print(string.format('[Pole Damage Client] Surface normal Z: %.2f (vertical if < 0.3)', normalAngle))
        
        if normalAngle < 0.3 then
            if math.random(100) <= Config.DamageChance then
                print('[Pole Damage Client] POLE DAMAGE TRIGGERED!')
                lastCollisionTime = GetGameTimer()
                lastCollisionCoords = hitCoords
                
                TriggerServerEvent('mb_poledamage:reportDamage', hitCoords, 0)
            else
                print('[Pole Damage Client] Hit pole but damage chance failed')
            end
        end
    end
end

Citizen.CreateThread(function()
    print('[Pole Damage Client] Map collision monitoring started')
    
    while true do
        Citizen.Wait(50)
        
        local ped = PlayerPedId()
        if IsPedInAnyVehicle(ped, false) then
            local veh = GetVehiclePedIsIn(ped, false)
            local speed = GetEntitySpeed(veh) * 3.6
            
            if speed > Config.MinimumSpeed and HasEntityCollidedWithAnything(veh) then
                CheckMapCollision()
            end
        else
            Citizen.Wait(450)
        end
    end
end)

RegisterCommand('spawntestpole', function()
    local ped = PlayerPedId()
    local coords = GetEntityCoords(ped)
    local forwardVector = GetEntityForwardVector(ped)
    
    local spawnCoords = vector3(
        coords.x + forwardVector.x * 3.0,
        coords.y + forwardVector.y * 3.0,
        coords.z
    )
    
    print(string.format('[Debug] Manually spawning test pole at: %.2f, %.2f, %.2f', spawnCoords.x, spawnCoords.y, spawnCoords.z))
    TriggerServerEvent('mb_poledamage:reportDamage', spawnCoords, 0)
    
    ShowNotification('Test pole spawn requested. Check F8 console.', 'info')
end, false)

RegisterCommand('checkdamagedpoles', function()
    local count = 0
    print('========================================')
    print('[Pole Damage Debug] Current Damaged Poles:')
    
    for poleId, poleData in pairs(damagedPoles) do
        count = count + 1
        print(string.format('Pole #%d: %.2f, %.2f, %.2f | Has Sparks: %s', 
            poleId, 
            poleData.coords.x, 
            poleData.coords.y, 
            poleData.coords.z,
            poleData.sparkEffects and 'YES' or 'NO'
        ))
    end
    
    if count == 0 then
        print('[Pole Damage Debug] No damaged poles found!')
    end
    
    print(string.format('[Pole Damage Debug] Total: %d damaged poles', count))
    print(string.format('[Pole Damage Debug] Blackout active: %s', isInBlackoutZone and 'YES' or 'NO'))
    print('========================================')
    
    ShowNotification(string.format('Damaged poles: %d\nBlackout: %s\nCheck F8!', count, isInBlackoutZone and 'YES' or 'NO'), 'info')
end, false)

local function CreateSparkEffect(coords)
    print(string.format('[Pole Damage Client] CreateSparkEffect called with coords: %.2f, %.2f, %.2f', coords.x, coords.y, coords.z))
    
    if not Config.SparkEffect then 
        print('[Pole Damage Client] Spark effects disabled in config')
        return nil 
    end
    
    print('[Pole Damage Client] Loading particle asset...')
    RequestNamedPtfxAsset("core")
    local timeout = 0
    while not HasNamedPtfxAssetLoaded("core") and timeout < 100 do
        Citizen.Wait(10)
        timeout = timeout + 1
    end
    
    if not HasNamedPtfxAssetLoaded("core") then
        print('[Pole Damage Client] ERROR: Failed to load particle asset!')
        return nil
    end
    
    print('[Pole Damage Client] Particle asset loaded, creating sparks...')
    UseParticleFxAsset("core")
    
    local spark1 = StartParticleFxLoopedAtCoord("ent_amb_elec_crackle", coords.x, coords.y, coords.z + 3.0, 0.0, 0.0, 0.0, 2.5, false, false, false, false)
    print(string.format('[Pole Damage Client] Spark 1 created: %s', spark1))
    
    local spark2 = StartParticleFxLoopedAtCoord("ent_amb_elec_crackle", coords.x, coords.y, coords.z + 5.0, 0.0, 0.0, 0.0, 2.0, false, false, false, false)
    print(string.format('[Pole Damage Client] Spark 2 created: %s', spark2))
    
    return {spark1, spark2}
end

local function RemoveSparkEffect(effects)
    if effects then
        if type(effects) == "table" then
            for i = 1, #effects do
                if effects[i] then
                    StopParticleFxLooped(effects[i], false)
                end
            end
        else
            StopParticleFxLooped(effects, false)
        end
    end
end

RegisterNetEvent('mb_poledamage:createDamagedPole')
AddEventHandler('mb_poledamage:createDamagedPole', function(poleId, coords)
    local poleCoords = coords
    if type(coords) == "table" and not coords.x then
        poleCoords = vector3(coords[1] or coords.x, coords[2] or coords.y, coords[3] or coords.z)
    elseif type(coords) == "table" then
        poleCoords = vector3(coords.x, coords.y, coords.z)
    end
    
    print(string.format('[Pole Damage Client] *** RECEIVED DAMAGE EVENT *** Pole #%d at %.2f, %.2f, %.2f', poleId, poleCoords.x, poleCoords.y, poleCoords.z))
    
    print('[Pole Damage Client] Creating spark effects...')
    local sparkEffects = CreateSparkEffect(poleCoords)
    print(string.format('[Pole Damage Client] Spark effects created: %s', sparkEffects and 'SUCCESS' or 'FAILED'))
    
    damagedPoles[poleId] = {
        coords = poleCoords,
        sparkEffects = sparkEffects
    }
    
    print(string.format('[Pole Damage Client] Stored pole #%d, total damaged poles: %d', poleId, #damagedPoles))
    
    PlaySoundFrontend(-1, "Power_Down", "DLC_HEIST_HACKING_SNAKE_SOUNDS", 1)
    print('[Pole Damage Client] Played power down sound')
    
    ShowNotification('Power pole damaged! Local blackout in effect.', 'error')
    
    StartProximityCheck()
    print('[Pole Damage Client] Started proximity check thread')
end)

RegisterNetEvent('mb_poledamage:restorePole')
AddEventHandler('mb_poledamage:restorePole', function(poleId)
    print(string.format('[Pole Damage Client] Restoring pole #%d', poleId))
    
    if not damagedPoles[poleId] then return end
    
    local poleData = damagedPoles[poleId]
    
    if poleData.sparkEffects then
        RemoveSparkEffect(poleData.sparkEffects)
    end
    
    damagedPoles[poleId] = nil
    
    local hasDamagedPoles = next(damagedPoles) ~= nil
    
    if not hasDamagedPoles then
        PlaySoundFrontend(-1, "police_notification", "DLC_AS_VNT_Sounds", 1)
        ShowNotification('Power restored to the area!', 'success')
    end
end)

local function GetClosestDamagedPole()
    local ped = PlayerPedId()
    local coords = GetEntityCoords(ped)
    local closest = nil
    local closestDist = Config.RepairDistance
    local closestId = nil
    
    for poleId, poleData in pairs(damagedPoles) do
        local dist = #(coords - poleData.coords)
        if dist < closestDist then
            closest = poleData
            closestDist = dist
            closestId = poleId
        end
    end
    
    return closest, closestId
end

function StartProximityCheck()
    if checkThread then return end
    checkThread = true
    
    Citizen.CreateThread(function()
        while next(damagedPoles) ~= nil do
            local sleep = 500
            local playerCoords = GetEntityCoords(PlayerPedId())
            local pole, poleId = GetClosestDamagedPole()
            nearestPole = {pole = pole, id = poleId}
            
            for id, poleData in pairs(damagedPoles) do
                local dist = #(playerCoords - poleData.coords)
                
                if dist < Config.SparkDistance then
                    sleep = 0
                    if not poleData.sparkEffects and Config.SparkEffect then
                        poleData.sparkEffects = CreateSparkEffect(poleData.coords)
                        damagedPoles[id].sparkEffects = poleData.sparkEffects
                    end
                else
                    if poleData.sparkEffects then
                        RemoveSparkEffect(poleData.sparkEffects)
                        damagedPoles[id].sparkEffects = nil
                    end
                end
            end
            
            if nearestPole.pole then
                sleep = 0
                local coords = nearestPole.pole.coords
                
                DrawMarker(27, coords.x, coords.y, coords.z, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1.5, 1.5, 2.0, 255, 165, 0, 150, false, true, 2, false, nil, nil, false)
                
                DrawMarker(1, coords.x, coords.y, coords.z + 3.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.8, 0.8, 6.0, 255, 50, 50, 100, false, true, 2, false, nil, nil, false)
                
                if Config.Framework == 'ox' then
                    lib.showTextUI('[E] Repair Power Pole', {
                        position = "left-center",
                        icon = 'wrench',
                    })
                else
                    if ESX then
                        ESX.ShowHelpNotification('Press ~INPUT_CONTEXT~ to use ~b~/' .. Config.FixPoleCommand .. '~w~ to repair pole')
                    end
                end
            else
                if Config.Framework == 'ox' then
                    lib.hideTextUI()
                end
            end
            
            Citizen.Wait(sleep)
        end
        
        nearestPole = nil
        checkThread = false
        if Config.Framework == 'ox' then
            lib.hideTextUI()
        end
    end)
end

RegisterCommand(Config.FixPoleCommand, function()
    if not nearestPole or not nearestPole.pole then
        ShowNotification('No damaged power pole nearby', 'error')
        return
    end
    
    local ped = PlayerPedId()
    
    if Config.Framework == 'ox' then
        if lib.progressCircle({
            duration = Config.RepairTime,
            position = 'bottom',
            label = 'Repairing power pole...',
            useWhileDead = false,
            canCancel = true,
            disable = {
                car = true,
                move = true,
                combat = true,
            },
            anim = {
                dict = 'anim@amb@clubhouse@tutorial@bkr_tut_ig3@',
                clip = 'machinic_loop_mechandplayer'
            },
        }) then
            ClearPedTasks(ped)
            TriggerServerEvent('mb_poledamage:repairPole', nearestPole.id)
        else
            ClearPedTasks(ped)
            ShowNotification('Repair cancelled', 'error')
        end
    else
        ShowNotification('Repairing power pole...', 'info')
        
        RequestAnimDict("anim@amb@clubhouse@tutorial@bkr_tut_ig3@")
        while not HasAnimDictLoaded("anim@amb@clubhouse@tutorial@bkr_tut_ig3@") do
            Citizen.Wait(0)
        end
        TaskPlayAnim(ped, "anim@amb@clubhouse@tutorial@bkr_tut_ig3@", "machinic_loop_mechandplayer", 8.0, -8, -1, 16, 0, 0, 0, 0)
        
        Citizen.Wait(Config.RepairTime)
        
        ClearPedTasks(ped)
        TriggerServerEvent('mb_poledamage:repairPole', nearestPole.id)
    end
end, false)

AddEventHandler('onResourceStop', function(resource)
    if resource == GetCurrentResourceName() then
        SetArtificialLightsState(false)
        SetArtificialLightsStateAffectsVehicles(true)
        
        for poleId, poleData in pairs(damagedPoles) do
            if poleData.sparkEffects then
                RemoveSparkEffect(poleData.sparkEffects)
            end
        end
        
        if Config.Framework == 'ox' then
            lib.hideTextUI()
        end
    end
end)