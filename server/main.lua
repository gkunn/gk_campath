local PathsById = {}
local PathsByName = {}

local function decodePoints(raw)
    if type(raw) == 'table' then
        return raw
    end
    if type(raw) ~= 'string' or raw == '' then
        return {}
    end
    local ok, data = pcall(json.decode, raw)
    if ok and type(data) == 'table' then
        return data
    end
    return {}
end

local function encodePoints(points)
    return json.encode(points or {})
end

local function normalizePath(row)
    if not row then
        return nil
    end

    local returnMode = row.return_mode or Config.Defaults.returnMode or 'direct'
    if returnMode ~= 'via_first' then
        returnMode = 'direct'
    end
    local startMode = row.start_mode or Config.Defaults.startMode or 'default'
    if startMode ~= 'at_first_fade' then
        startMode = 'default'
    end

    return {
        id = row.id,
        name = row.name,
        label = row.label or '',
        totalDuration = row.total_duration or 0,
        returnDuration = row.return_duration or Config.Defaults.returnDuration,
        startMode = startMode,
        returnMode = returnMode,
        returnFade = row.return_fade == true or row.return_fade == 1,
        returnLoopTransition = row.return_loop_transition or Config.Defaults.returnLoopTransition or Config.Defaults.transition,
        returnLoopHold = row.return_loop_hold or Config.Defaults.returnLoopHold or 0,
        points = decodePoints(row.points),
        createdAt = row.created_at,
        updatedAt = row.updated_at,
    }
end

local function cachePath(path)
    if not path then
        return
    end
    PathsById[path.id] = path
    PathsByName[path.name] = path
end

local function uncachePath(path)
    if not path then
        return
    end
    PathsById[path.id] = nil
    PathsByName[path.name] = nil
end

local function findPath(nameOrId)
    if nameOrId == nil then
        return nil
    end

    local asNumber = tonumber(nameOrId)
    if asNumber then
        return PathsById[asNumber]
    end

    return PathsByName[tostring(nameOrId)]
end

local function hasAdminAce(src)
    return IsPlayerAceAllowed(src, Config.AdminAce)
end

local function canPlay(src)
    if Config.RequirePermissionToPlay then
        return hasAdminAce(src)
    end
    return true
end

local function broadcastPaths()
    local list = {}
    for _, path in pairs(PathsById) do
        list[#list + 1] = path
    end
    TriggerClientEvent('gk_campath:client:syncPaths', -1, list)
end

local function loadPaths()
    PathsById = {}
    PathsByName = {}

    local rows = MySQL.query.await('SELECT * FROM gk_campath_paths ORDER BY id ASC')
    if rows then
        for i = 1, #rows do
            cachePath(normalizePath(rows[i]))
        end
    end

    broadcastPaths()
end

MySQL.ready(function()
    loadPaths()
end)

local function validatePoints(points)
    if type(points) ~= 'table' then
        return false, 'points must be a table'
    end
    if #points < 1 then
        return false, '少なくとも1つのポイントが必要です。'
    end

    for i = 1, #points do
        local p = points[i]
        if type(p) ~= 'table'
            or type(p.x) ~= 'number'
            or type(p.y) ~= 'number'
            or type(p.z) ~= 'number' then
            return false, ('invalid point at index %s'):format(i)
        end
    end

    return true
end

local function sanitizeName(name)
    if type(name) ~= 'string' then
        return nil
    end
    name = name:match('^%s*(.-)%s*$') or ''
    name = name:lower():gsub('%s+', '_'):gsub('[^%w_%-]', '')
    if name == '' or #name > 64 then
        return nil
    end
    return name
end

RegisterNetEvent('gk_campath:server:requestPaths', function()
    local src = source
    local list = {}
    for _, path in pairs(PathsById) do
        list[#list + 1] = path
    end
    TriggerClientEvent('gk_campath:client:syncPaths', src, list)
end)

RegisterNetEvent('gk_campath:server:checkAdmin', function()
    local src = source
    TriggerClientEvent('gk_campath:client:adminResult', src, hasAdminAce(src))
end)

RegisterNetEvent('gk_campath:server:savePath', function(payload)
    local src = source
    if not hasAdminAce(src) then
        TriggerClientEvent('gk_campath:client:notify', src, Config.Locale.noPermission, 'error')
        return
    end

    if type(payload) ~= 'table' then
        return
    end

    local name = sanitizeName(payload.name)
    if not name then
        TriggerClientEvent('gk_campath:client:notify', src, '無効なパス名です。', 'error')
        return
    end

    local okPoints, err = validatePoints(payload.points)
    if not okPoints then
        TriggerClientEvent('gk_campath:client:notify', src, err or '無効なポイントです。', 'error')
        return
    end

    local label = type(payload.label) == 'string' and payload.label or name
    local totalDuration = math.max(0, math.floor(tonumber(payload.totalDuration) or 0))
    local returnDuration = math.max(0, math.floor(tonumber(payload.returnDuration) or Config.Defaults.returnDuration))
    local startMode = payload.startMode == 'at_first_fade' and 'at_first_fade' or 'default'
    local returnMode = payload.returnMode == 'via_first' and 'via_first' or 'direct'
    local returnFade = payload.returnFade == true
    local returnLoopTransition = math.max(0, math.floor(tonumber(payload.returnLoopTransition) or Config.Defaults.returnLoopTransition or Config.Defaults.transition))
    local returnLoopHold = math.max(0, math.floor(tonumber(payload.returnLoopHold) or Config.Defaults.returnLoopHold or 0))
    local pointsJson = encodePoints(payload.points)
    local existingId = tonumber(payload.id)

    if existingId and PathsById[existingId] then
        local old = PathsById[existingId]
        local conflict = PathsByName[name]
        if conflict and conflict.id ~= existingId then
            TriggerClientEvent('gk_campath:client:notify', src, '同名のパスが既に存在します。', 'error')
            return
        end

        MySQL.update.await([[
            UPDATE gk_campath_paths
            SET name = ?, label = ?, total_duration = ?, return_duration = ?,
                start_mode = ?, return_mode = ?, return_fade = ?, return_loop_transition = ?, return_loop_hold = ?, points = ?
            WHERE id = ?
        ]], {
            name, label, totalDuration, returnDuration,
            startMode, returnMode, returnFade and 1 or 0, returnLoopTransition, returnLoopHold, pointsJson, existingId
        })

        uncachePath(old)
        local updated = normalizePath({
            id = existingId,
            name = name,
            label = label,
            total_duration = totalDuration,
            return_duration = returnDuration,
            start_mode = startMode,
            return_mode = returnMode,
            return_fade = returnFade and 1 or 0,
            return_loop_transition = returnLoopTransition,
            return_loop_hold = returnLoopHold,
            points = pointsJson,
            created_at = old.createdAt,
            updated_at = os.date('!%Y-%m-%d %H:%M:%S'),
        })
        cachePath(updated)
        TriggerClientEvent('gk_campath:client:upsertPath', -1, updated, old.name)
        TriggerClientEvent('gk_campath:client:notify', src, Config.Locale.saved, 'success')
        TriggerClientEvent('gk_campath:client:pathSaved', src, updated)
        return
    end

    if PathsByName[name] then
        TriggerClientEvent('gk_campath:client:notify', src, '同名のパスが既に存在します。', 'error')
        return
    end

    local insertId = MySQL.insert.await([[
        INSERT INTO gk_campath_paths
          (name, label, total_duration, return_duration, start_mode, return_mode, return_fade, return_loop_transition, return_loop_hold, points)
        VALUES (?, ?, ?, ?, ?, ?, ?, ?, ?, ?)
    ]], {
        name, label, totalDuration, returnDuration,
        startMode, returnMode, returnFade and 1 or 0, returnLoopTransition, returnLoopHold, pointsJson
    })

    if not insertId then
        TriggerClientEvent('gk_campath:client:notify', src, '保存に失敗しました。', 'error')
        return
    end

    local created = normalizePath({
        id = insertId,
        name = name,
        label = label,
        total_duration = totalDuration,
        return_duration = returnDuration,
        start_mode = startMode,
        return_mode = returnMode,
        return_fade = returnFade and 1 or 0,
        return_loop_transition = returnLoopTransition,
        return_loop_hold = returnLoopHold,
        points = pointsJson,
    })
    cachePath(created)
    TriggerClientEvent('gk_campath:client:upsertPath', -1, created, nil)
    TriggerClientEvent('gk_campath:client:notify', src, Config.Locale.saved, 'success')
    TriggerClientEvent('gk_campath:client:pathSaved', src, created)
end)

RegisterNetEvent('gk_campath:server:deletePath', function(nameOrId)
    local src = source
    if not hasAdminAce(src) then
        TriggerClientEvent('gk_campath:client:notify', src, Config.Locale.noPermission, 'error')
        return
    end

    local path = findPath(nameOrId)
    if not path then
        TriggerClientEvent('gk_campath:client:notify', src, Config.Locale.pathNotFound, 'error')
        return
    end

    MySQL.update.await('DELETE FROM gk_campath_paths WHERE id = ?', { path.id })
    uncachePath(path)
    TriggerClientEvent('gk_campath:client:removePath', -1, path.id)
    TriggerClientEvent('gk_campath:client:notify', src, Config.Locale.deleted, 'success')
    TriggerClientEvent('gk_campath:client:pathDeleted', src, path.id)
end)

RegisterNetEvent('gk_campath:server:playFor', function(target, nameOrId, opts)
    local src = source
    if src ~= 0 and not hasAdminAce(src) then
        return
    end
    local targetSrc = tonumber(target) or src
    if not canPlay(targetSrc) then
        TriggerClientEvent('gk_campath:client:notify', targetSrc, Config.Locale.noPermission, 'error')
        return
    end
    local path = findPath(nameOrId)
    if not path then
        TriggerClientEvent('gk_campath:client:notify', targetSrc, Config.Locale.pathNotFound, 'error')
        return
    end
    TriggerClientEvent('gk_campath:client:play', targetSrc, path, opts or {})
end)

-- Exports
exports('GetPath', function(nameOrId)
    return findPath(nameOrId)
end)

exports('GetAllPaths', function()
    local list = {}
    for _, path in pairs(PathsById) do
        list[#list + 1] = path
    end
    return list
end)

exports('PlayFor', function(sourceId, nameOrId, opts)
    local path = findPath(nameOrId)
    if not path then
        return false
    end
    if not canPlay(sourceId) then
        return false
    end
    TriggerClientEvent('gk_campath:client:play', sourceId, path, opts or {})
    return true
end)

exports('HasAdmin', function(sourceId)
    return hasAdminAce(sourceId)
end)

exports('ReloadPaths', function()
    loadPaths()
    return true
end)
