PathsCache = PathsCache or {}

local byId = {}
local byName = {}
local playWaiters = {}

local function indexPaths(list)
    byId = {}
    byName = {}
    if type(list) ~= 'table' then
        return
    end
    for i = 1, #list do
        local path = list[i]
        if path and path.id then
            byId[path.id] = path
        end
        if path and path.name then
            byName[path.name] = path
        end
    end
end

function PathsCache.GetAll()
    local list = {}
    for _, path in pairs(byId) do
        list[#list + 1] = path
    end
    table.sort(list, function(a, b)
        return (a.id or 0) < (b.id or 0)
    end)
    return list
end

function PathsCache.Get(nameOrId)
    if nameOrId == nil then
        return nil
    end
    local asNumber = tonumber(nameOrId)
    if asNumber and byId[asNumber] then
        return byId[asNumber]
    end
    return byName[tostring(nameOrId)]
end

local function notifyEditorPathsChanged()
    if Editor.IsOpen() then
        SendNUIMessage({
            action = 'syncPaths',
            paths = PathsCache.GetAll(),
        })
    end
end

RegisterNetEvent('gk_campath:client:syncPaths', function(list)
    indexPaths(list)
    notifyEditorPathsChanged()
end)

RegisterNetEvent('gk_campath:client:upsertPath', function(path, oldName)
    if type(path) ~= 'table' or not path.id then
        return
    end
    local prev = byId[path.id]
    if prev and prev.name then
        byName[prev.name] = nil
    end
    if oldName then
        byName[oldName] = nil
    end
    byId[path.id] = path
    if path.name then
        byName[path.name] = path
    end
    notifyEditorPathsChanged()
end)

RegisterNetEvent('gk_campath:client:removePath', function(id)
    local numId = tonumber(id)
    if not numId then
        return
    end
    local prev = byId[numId]
    if prev and prev.name then
        byName[prev.name] = nil
    end
    byId[numId] = nil
    notifyEditorPathsChanged()
end)

RegisterNetEvent('gk_campath:client:play', function(path, opts)
    if type(path) == 'string' or type(path) == 'number' then
        path = PathsCache.Get(path)
    end
    if not path then
        lib.notify({
            description = Config.Locale.pathNotFound,
            type = 'error',
            position = 'center-left',
        })
        return
    end
    Playback.Play(path, opts)
end)

RegisterNetEvent('gk_campath:client:stop', function()
    Playback.Stop('event')
end)

RegisterNetEvent('gk_campath:client:notify', function(message, notifType)
    if type(message) ~= 'string' then
        return
    end
    lib.notify({
        description = message,
        type = notifType or 'inform',
        position = 'center-left',
    })
end)

AddEventHandler('gk_campath:client:finished', function(result)
    for i = #playWaiters, 1, -1 do
        local waiter = playWaiters[i]
        playWaiters[i] = nil
        if waiter then
            waiter(result)
        end
    end
end)

RegisterCommand(Config.Command, function()
    Editor.Open()
end, false)

TriggerEvent('chat:addSuggestion', ('/%s'):format(Config.Command), 'カメラパスエディタを開く')

CreateThread(function()
    Wait(500)
    TriggerServerEvent('gk_campath:server:requestPaths')
end)

-- Client exports
exports('Play', function(nameOrId, opts, cb)
    local path = PathsCache.Get(nameOrId)
    if not path then
        if cb then cb({ skipped = true, cancelled = true, reason = 'not_found' }) end
        return false
    end

    if cb then
        playWaiters[#playWaiters + 1] = cb
    end

    return Playback.Play(path, opts)
end)

exports('Stop', function()
    Playback.Stop('export')
end)

exports('IsPlaying', function()
    return Playback.IsPlaying()
end)

exports('OpenEditor', function(nameOrId)
    Editor.Open(nameOrId)
end)

exports('GetPath', function(nameOrId)
    return PathsCache.Get(nameOrId)
end)

exports('GetAllPaths', function()
    return PathsCache.GetAll()
end)

exports('CloseEditor', function()
    Editor.Close()
end)
