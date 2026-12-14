Editor = Editor or {}

local open = false
local uiFocus = false
local draft = nil
local markerPoints = {}
local adminPending = nil

local function deepcopy(tbl)
    if type(tbl) ~= 'table' then
        return tbl
    end
    local copy = {}
    for k, v in pairs(tbl) do
        copy[k] = deepcopy(v)
    end
    return copy
end

local function setNuiFocus(state)
    uiFocus = state
    SetNuiFocus(state, state)
    SetNuiFocusKeepInput(false)
    SendNUIMessage({ action = 'setFocusMode', uiFocus = uiFocus })
end

local function suppressPauseBriefly()
    CreateThread(function()
        local untilTime = GetGameTimer() + 300
        while GetGameTimer() < untilTime do
            DisableControlAction(0, 199, true)
            DisableControlAction(0, 200, true)
            DisableControlAction(0, 322, true)
            SetPauseMenuActive(false)
            Wait(0)
        end
    end)
end

local function closeEditor()
    open = false
    draft = nil
    markerPoints = {}
    setNuiFocus(false)
    SendNUIMessage({ action = 'close' })
    suppressPauseBriefly()
end

local function openList(paths)
    open = true
    setNuiFocus(true)
    SendNUIMessage({
        action = 'openList',
        paths = paths or PathsCache.GetAll(),
        defaults = Config.Defaults,
    })
end

local function openEdit(path)
    draft = deepcopy(path)
    markerPoints = draft.points or {}
    open = true
    setNuiFocus(true)
    SendNUIMessage({
        action = 'openEdit',
        path = draft,
        defaults = Config.Defaults,
    })
end

function Editor.IsOpen()
    return open
end

function Editor.Close()
    if Freecam.IsActive() then
        Freecam.Cancel()
    end
    closeEditor()
end

function Editor.Open(nameOrId)
    if Playback.IsPlaying() then
        Playback.Stop('editor')
    end

    adminPending = function(allowed)
        if not allowed then
            lib.notify({
                description = Config.Locale.noPermission,
                type = 'error',
                position = 'center-left',
            })
            return
        end

        if nameOrId then
            local path = PathsCache.Get(nameOrId)
            if path then
                openEdit(path)
                return
            end
        end

        openList()
    end

    TriggerServerEvent('gk_campath:server:checkAdmin')
end

RegisterNetEvent('gk_campath:client:adminResult', function(allowed)
    if adminPending then
        local cb = adminPending
        adminPending = nil
        cb(allowed and true or false)
    end
end)

-- World markers for draft points
local function drawPointMarker(index, p, cfg)
    -- Outer semi-transparent sphere
    DrawMarker(
        cfg.type,
        p.x, p.y, p.z,
        0.0, 0.0, 0.0,
        0.0, 0.0, 0.0,
        cfg.scale, cfg.scale, cfg.scale,
        cfg.color.r, cfg.color.g, cfg.color.b, cfg.color.a,
        false, false, 2, false, nil, nil, false
    )

    -- Center 3D number marker (FiveM native Marker IDs 10..19 = 0..9)
    local numColor = cfg.numberColor or cfg.color
    local numScale = cfg.numberScale or (cfg.scale * 0.85)
    if index >= 0 and index <= 9 then
        DrawMarker(
            10 + index,
            p.x, p.y, p.z,
            0.0, 0.0, 0.0,
            0.0, 0.0, 0.0,
            numScale, numScale, numScale,
            numColor.r, numColor.g, numColor.b, numColor.a,
            false, true, 2, false, nil, nil, false
        )
    else
        local onScreen, sx, sy = World3dToScreen2d(p.x, p.y, p.z)
        if onScreen then
            SetTextScale(0.55, 0.55)
            SetTextFont(4)
            SetTextProportional(true)
            SetTextColour(numColor.r, numColor.g, numColor.b, numColor.a)
            SetTextCentre(true)
            SetTextOutline()
            BeginTextCommandDisplayText('STRING')
            AddTextComponentSubstringPlayerName(tostring(index))
            EndTextCommandDisplayText(sx, sy - 0.015)
        end
    end
end

CreateThread(function()
    while true do
        local sleep = 500
        if (open or Freecam.IsActive()) and markerPoints and #markerPoints > 0 and not Playback.IsPlaying() then
            sleep = 0
            local cfg = Config.Marker
            local drawDist = cfg.drawDistance
            local refCoords = Freecam.IsActive() and GetFinalRenderedCamCoord() or GetEntityCoords(PlayerPedId())

            for i = 1, #markerPoints do
                local p = markerPoints[i]
                local dist = #(refCoords - vector3(p.x, p.y, p.z))
                if dist < drawDist then
                    drawPointMarker(i, p, cfg)

                    if i < #markerPoints then
                        local n = markerPoints[i + 1]
                        DrawLine(
                            p.x, p.y, p.z,
                            n.x, n.y, n.z,
                            cfg.lineColor.r, cfg.lineColor.g, cfg.lineColor.b, cfg.lineColor.a
                        )
                    end
                end
            end
        end
        Wait(sleep)
    end
end)

-- Press C (INPUT_LOOK_BEHIND = 26) while in movement mode to return focus to UI
CreateThread(function()
    while true do
        if open and not uiFocus and not Freecam.IsActive() and not Playback.IsPlaying() then
            DisableControlAction(0, 26, true) -- C (LookBehind)
            if IsDisabledControlJustPressed(0, 26) then
                setNuiFocus(true)
            end
            Wait(0)
        else
            Wait(250)
        end
    end
end)

-- NUI callbacks
RegisterNUICallback('toggleFocus', function(_, cb)
    if open and not Freecam.IsActive() and not Playback.IsPlaying() then
        setNuiFocus(not uiFocus)
    end
    cb({ ok = true })
end)

RegisterNUICallback('close', function(_, cb)
    Editor.Close()
    cb({ ok = true })
end)

RegisterNUICallback('createPath', function(_, cb)
    openEdit({
        id = nil,
        name = '',
        label = '',
        totalDuration = 0,
        returnDuration = Config.Defaults.returnDuration,
        startMode = Config.Defaults.startMode or 'default',
        returnMode = Config.Defaults.returnMode or 'direct',
        returnFade = Config.Defaults.returnFade == true,
        returnLoopTransition = Config.Defaults.returnLoopTransition or Config.Defaults.transition,
        returnLoopHold = Config.Defaults.returnLoopHold or 0,
        points = {},
    })
    cb({ ok = true })
end)

RegisterNUICallback('editPath', function(data, cb)
    local path = PathsCache.Get(data and (data.id or data.name))
    if path then
        openEdit(path)
        cb({ ok = true })
    else
        cb({ ok = false, error = 'not_found' })
    end
end)

RegisterNUICallback('deletePath', function(data, cb)
    TriggerServerEvent('gk_campath:server:deletePath', data and (data.id or data.name))
    cb({ ok = true })
end)

RegisterNUICallback('backToList', function(_, cb)
    draft = nil
    markerPoints = {}
    openList()
    cb({ ok = true })
end)

RegisterNUICallback('updateDraft', function(data, cb)
    if type(data) ~= 'table' then
        cb({ ok = false })
        return
    end
    draft = draft or {}
    if data.name ~= nil then draft.name = data.name end
    if data.label ~= nil then draft.label = data.label end
    if data.totalDuration ~= nil then draft.totalDuration = tonumber(data.totalDuration) or draft.totalDuration end
    if data.returnDuration ~= nil then draft.returnDuration = tonumber(data.returnDuration) or draft.returnDuration end
    if data.startMode ~= nil then
        draft.startMode = data.startMode == 'at_first_fade' and 'at_first_fade' or 'default'
    end
    if data.returnMode ~= nil then
        draft.returnMode = data.returnMode == 'via_first' and 'via_first' or 'direct'
    end
    if data.returnFade ~= nil then draft.returnFade = data.returnFade == true end
    if data.returnLoopTransition ~= nil then
        draft.returnLoopTransition = tonumber(data.returnLoopTransition) or draft.returnLoopTransition
    end
    if data.returnLoopHold ~= nil then
        draft.returnLoopHold = tonumber(data.returnLoopHold) or draft.returnLoopHold
    end
    if data.points ~= nil then
        draft.points = data.points
        markerPoints = data.points
    end
    cb({ ok = true })
end)

RegisterNUICallback('addPoint', function(data, cb)
    cb({ ok = true })
    setNuiFocus(false)
    SendNUIMessage({ action = 'hideEditor' })

    local editIndex = data and tonumber(data.index) or nil
    local initialPoint = nil
    if editIndex and draft and draft.points and draft.points[editIndex] then
        initialPoint = draft.points[editIndex]
    end

    local existingPoints = (draft and draft.points) or markerPoints or {}

    Freecam.Start(function(point)
        if point then
            draft = draft or { points = {} }
            draft.points = draft.points or {}
            if editIndex and editIndex >= 1 and editIndex <= #draft.points then
                point.transition = draft.points[editIndex].transition or point.transition
                point.hold = draft.points[editIndex].hold or point.hold
                draft.points[editIndex] = point
            else
                draft.points[#draft.points + 1] = point
            end
            markerPoints = draft.points
        end

        open = true
        setNuiFocus(true)
        SendNUIMessage({
            action = 'openEdit',
            path = draft,
            defaults = Config.Defaults,
        })
    end, initialPoint, existingPoints)
end)

RegisterNUICallback('preview', function(data, cb)
    local points = (data and data.points) or (draft and draft.points) or {}
    cb({ ok = true })

    if #points == 0 then
        return
    end

    setNuiFocus(false)
    SendNUIMessage({ action = 'hideEditor' })

    local startMode = (data and data.startMode) or (draft and draft.startMode) or Config.Defaults.startMode or 'default'
    if startMode ~= 'at_first_fade' then
        startMode = 'default'
    end

    local previewPath = {
        name = (data and data.name) or (draft and draft.name) or 'preview',
        id = (data and data.id) or (draft and draft.id) or 0,
        points = points,
        returnDuration = (data and data.returnDuration) or (draft and draft.returnDuration) or Config.Defaults.returnDuration,
        startMode = startMode,
        returnMode = (data and data.returnMode) or (draft and draft.returnMode) or Config.Defaults.returnMode,
        returnFade = ((data and data.returnFade) == true) or ((draft and draft.returnFade) == true),
        returnLoopTransition = (data and data.returnLoopTransition) or (draft and draft.returnLoopTransition) or Config.Defaults.returnLoopTransition,
        returnLoopHold = (data and data.returnLoopHold) or (draft and draft.returnLoopHold) or Config.Defaults.returnLoopHold,
    }

    Playback.PlayPoints(previewPath, previewPath.returnDuration, {
        freezePlayer = true,
        allowSkip = true,
        isPreview = true,
    })

    CreateThread(function()
        while Playback.IsPlaying() do
            Wait(100)
        end
        if draft then
            open = true
            setNuiFocus(true)
            SendNUIMessage({
                action = 'openEdit',
                path = draft,
                defaults = Config.Defaults,
            })
        end
    end)
end)

RegisterNUICallback('savePath', function(data, cb)
    if type(data) ~= 'table' then
        cb({ ok = false, error = 'invalid' })
        return
    end

    draft = {
        id = data.id,
        name = data.name,
        label = data.label,
        totalDuration = tonumber(data.totalDuration) or 0,
        returnDuration = tonumber(data.returnDuration) or Config.Defaults.returnDuration,
        startMode = data.startMode == 'at_first_fade' and 'at_first_fade' or 'default',
        returnMode = data.returnMode == 'via_first' and 'via_first' or 'direct',
        returnFade = data.returnFade == true,
        returnLoopTransition = tonumber(data.returnLoopTransition) or Config.Defaults.returnLoopTransition or Config.Defaults.transition,
        returnLoopHold = tonumber(data.returnLoopHold) or Config.Defaults.returnLoopHold or 0,
        points = data.points or {},
    }
    markerPoints = draft.points

    TriggerServerEvent('gk_campath:server:savePath', draft)
    cb({ ok = true })
end)

RegisterNetEvent('gk_campath:client:pathSaved', function(path)
    if not open then
        return
    end
    draft = deepcopy(path)
    markerPoints = draft.points or {}
    SendNUIMessage({
        action = 'openEdit',
        path = draft,
        defaults = Config.Defaults,
        saved = true,
    })
end)

RegisterNetEvent('gk_campath:client:pathDeleted', function()
    if open then
        openList()
    end
end)
