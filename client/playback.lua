Playback = Playback or {}

local activeCam = nil
local playing = false
local skipRequested = false
local freezeActive = false
local fadeActive = false

local function setPlayerFrozen(state)
    local ped = PlayerPedId()
    freezeActive = state
    FreezeEntityPosition(ped, state)
    SetPlayerControl(PlayerId(), not state, 0)
end

local function destroyCam()
    if activeCam and DoesCamExist(activeCam) then
        DestroyCam(activeCam, false)
    end
    activeCam = nil
    RenderScriptCams(false, true, 500, true, true)
end

local function ensureScreenVisible()
    if fadeActive or IsScreenFadedOut() or IsScreenFadingOut() then
        fadeActive = false
        DoScreenFadeIn(0)
    end
end

local function hidePlaybackStatus()
    SendNUIMessage({ action = 'playbackStatus', show = false })
end

local function showPlaybackStatus(payload)
    SendNUIMessage({
        action = 'playbackStatus',
        show = true,
        isPreview = payload.isPreview == true,
        current = payload.current,
        total = payload.total,
        phase = payload.phase,
        allowSkip = payload.allowSkip == true,
    })
end

local function cleanup()
    if freezeActive then
        setPlayerFrozen(false)
    end
    destroyCam()
    ensureScreenVisible()
    hidePlaybackStatus()
    playing = false
    skipRequested = false
end

function Playback.IsPlaying()
    return playing
end

function Playback.Stop(reason)
    if not playing then
        return
    end
    skipRequested = true
    reason = reason or 'stopped'
    cleanup()
    TriggerEvent('gk_campath:client:finished', {
        skipped = true,
        cancelled = true, -- 互換用
        reason = reason,
    })
end

---@param path table
---@param opts table|nil
function Playback.Play(path, opts)
    if playing then
        Playback.Stop('replaced')
        Wait(50)
    end

    if type(path) ~= 'table' or type(path.points) ~= 'table' or #path.points == 0 then
        return false
    end

    opts = opts or {}
    local freezePlayer = opts.freezePlayer
    if freezePlayer == nil then freezePlayer = Config.Playback.freezePlayer end

    -- allowSkip を優先。旧名 allowCancel も互換で受け付ける
    local allowSkip = opts.allowSkip
    if allowSkip == nil then allowSkip = opts.allowCancel end
    if allowSkip == nil then allowSkip = Config.Playback.allowSkip end
    if allowSkip == nil then allowSkip = Config.Playback.allowCancel end

    local isPreview = opts.isPreview == true
    local returnDuration = math.max(0, tonumber(path.returnDuration) or Config.Defaults.returnDuration)
    local startMode = path.startMode == 'at_first_fade' and 'at_first_fade' or 'default'
    local returnMode = path.returnMode == 'via_first' and 'via_first' or 'direct'
    local returnFade = path.returnFade == true
    local returnLoopTransition = math.max(0, math.floor(tonumber(path.returnLoopTransition) or Config.Defaults.returnLoopTransition or Config.Defaults.transition))
    local returnLoopHold = math.max(0, math.floor(tonumber(path.returnLoopHold) or Config.Defaults.returnLoopHold or 0))
    local fadeMs = math.max(0, math.floor(tonumber(Config.FadeMs) or 500))
    local skipKey = Config.Playback.skipKey or Config.Playback.cancelKey or 322

    playing = true
    skipRequested = false
    fadeActive = false

    if freezePlayer then
        setPlayerFrozen(true)
    end

    if allowSkip or isPreview then
        showPlaybackStatus({
            isPreview = isPreview,
            current = 1,
            total = #path.points,
            phase = startMode == 'at_first_fade' and 'start' or 'move',
            allowSkip = allowSkip,
        })
    end

    CreateThread(function()
        local points = path.points
        local startAtFirstFade = startMode == 'at_first_fade'

        local startCoords = GetGameplayCamCoord()
        local startRot = GetGameplayCamRot(2)
        local startFov = GetGameplayCamFov()

        activeCam = CreateCam('DEFAULT_SCRIPTED_CAMERA', true)
        SetCamCoord(activeCam, startCoords.x, startCoords.y, startCoords.z)
        SetCamRot(activeCam, startRot.x, startRot.y, startRot.z, 2)
        SetCamFov(activeCam, startFov)
        SetCamActive(activeCam, true)
        RenderScriptCams(true, false, 0, true, true)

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

        local function waitDuration(duration)
            local waitMs = 0
            while waitMs < duration and playing and not skipRequested do
                DisableControlAction(0, 199, true)
                DisableControlAction(0, 200, true)
                DisableControlAction(0, 322, true)
                SetPauseMenuActive(false)
                if allowSkip and (IsDisabledControlJustPressed(0, skipKey) or IsDisabledControlJustPressed(0, 200)) then
                    skipRequested = true
                    suppressPauseBriefly()
                    break
                end
                Wait(0)
                waitMs = waitMs + GetFrameTime() * 1000
            end
        end

        local function fadeOutScreen()
            if fadeMs <= 0 then
                fadeActive = true
                DoScreenFadeOut(0)
                return
            end
            fadeActive = true
            DoScreenFadeOut(fadeMs)
            local waited = 0
            while playing and not skipRequested and not IsScreenFadedOut() and waited < (fadeMs + 1000) do
                DisableControlAction(0, 199, true)
                DisableControlAction(0, 200, true)
                DisableControlAction(0, 322, true)
                SetPauseMenuActive(false)
                if allowSkip and (IsDisabledControlJustPressed(0, skipKey) or IsDisabledControlJustPressed(0, 200)) then
                    skipRequested = true
                    suppressPauseBriefly()
                    break
                end
                Wait(0)
                waited = waited + GetFrameTime() * 1000
            end
        end

        local function fadeInScreen()
            if not fadeActive and not IsScreenFadedOut() then
                return
            end
            DoScreenFadeIn(math.max(0, fadeMs))
            local waited = 0
            while playing and not IsScreenFadedIn() and waited < (fadeMs + 1000) do
                Wait(0)
                waited = waited + GetFrameTime() * 1000
            end
            fadeActive = false
        end

        local function returnToGameplay()
            if not playing or skipRequested then
                return
            end

            if allowSkip or isPreview then
                showPlaybackStatus({
                    isPreview = isPreview,
                    current = #points,
                    total = #points,
                    phase = 'return',
                    allowSkip = allowSkip,
                })
            end

            if returnFade then
                fadeOutScreen()
                if not playing or skipRequested then
                    return
                end
                RenderScriptCams(false, false, 0, true, true)
                if activeCam and DoesCamExist(activeCam) then
                    DestroyCam(activeCam, false)
                    activeCam = nil
                end
                if returnDuration > 0 then
                    waitDuration(returnDuration)
                end
                if playing and not skipRequested then
                    fadeInScreen()
                end
            elseif returnDuration > 0 then
                RenderScriptCams(false, true, returnDuration, true, true)
                waitDuration(returnDuration)
            else
                RenderScriptCams(false, true, 0, true, true)
            end
        end

        -- at_first_fade: fade out, snap cam to point 1, fade in (no point-1 transition)
        if startAtFirstFade and #points >= 1 then
            local first = points[1]
            local firstFov = tonumber(first.fov) or Config.Defaults.fov

            if allowSkip or isPreview then
                showPlaybackStatus({
                    isPreview = isPreview,
                    current = 1,
                    total = #points,
                    phase = 'start',
                    allowSkip = allowSkip,
                })
            end

            fadeOutScreen()
            if playing and not skipRequested then
                SetCamCoord(activeCam, first.x + 0.0, first.y + 0.0, first.z + 0.0)
                SetCamRot(activeCam, (first.rx or 0.0) + 0.0, (first.ry or 0.0) + 0.0, (first.rz or 0.0) + 0.0, 2)
                SetCamFov(activeCam, firstFov + 0.0)
                fadeInScreen()
            end
        end

        for i = 1, #points do
            if not playing or skipRequested then
                break
            end

            local point = points[i]
            local hold = math.max(0, math.floor(tonumber(point.hold) or 0))
            local fov = tonumber(point.fov) or Config.Defaults.fov
            local skipMove = startAtFirstFade and i == 1
            local duration = skipMove and 0 or math.max(0, math.floor(tonumber(point.transition) or Config.Defaults.transition))

            if not skipMove then
                if allowSkip or isPreview then
                    showPlaybackStatus({
                        isPreview = isPreview,
                        current = i,
                        total = #points,
                        phase = 'move',
                        allowSkip = allowSkip,
                    })
                end

                SetCamParams(
                    activeCam,
                    point.x + 0.0,
                    point.y + 0.0,
                    point.z + 0.0,
                    (point.rx or 0.0) + 0.0,
                    (point.ry or 0.0) + 0.0,
                    (point.rz or 0.0) + 0.0,
                    fov + 0.0,
                    duration,
                    1,
                    1,
                    2
                )

                waitDuration(duration)
            end

            if hold > 0 and playing and not skipRequested then
                if allowSkip or isPreview then
                    showPlaybackStatus({
                        isPreview = isPreview,
                        current = i,
                        total = #points,
                        phase = 'hold',
                        allowSkip = allowSkip,
                    })
                end
                waitDuration(hold)
            end
        end

        -- via_first: last -> first, then return to gameplay
        if playing and not skipRequested and returnMode == 'via_first' and #points >= 1 then
            local first = points[1]
            local fov = tonumber(first.fov) or Config.Defaults.fov

            if allowSkip or isPreview then
                showPlaybackStatus({
                    isPreview = isPreview,
                    current = #points,
                    total = #points,
                    phase = 'loop',
                    allowSkip = allowSkip,
                })
            end

            SetCamParams(
                activeCam,
                first.x + 0.0,
                first.y + 0.0,
                first.z + 0.0,
                (first.rx or 0.0) + 0.0,
                (first.ry or 0.0) + 0.0,
                (first.rz or 0.0) + 0.0,
                fov + 0.0,
                returnLoopTransition,
                1,
                1,
                2
            )
            waitDuration(returnLoopTransition)

            if returnLoopHold > 0 and playing and not skipRequested then
                if allowSkip or isPreview then
                    showPlaybackStatus({
                        isPreview = isPreview,
                        current = #points,
                        total = #points,
                        phase = 'loop_hold',
                        allowSkip = allowSkip,
                    })
                end
                waitDuration(returnLoopHold)
            end
        end

        if playing and not skipRequested then
            returnToGameplay()
        end

        local wasSkipped = skipRequested
        cleanup()
        TriggerEvent('gk_campath:client:finished', {
            skipped = wasSkipped,
            cancelled = wasSkipped, -- 互換用
            reason = wasSkipped and 'skipped' or 'completed',
            pathName = path.name,
            pathId = path.id,
        })
    end)

    return true
end

-- Preview from editor without needing a saved path id
function Playback.PlayPoints(pathOrPoints, returnDuration, opts)
    if type(pathOrPoints) == 'table' and pathOrPoints.points then
        local path = pathOrPoints
        path.returnDuration = path.returnDuration or returnDuration or Config.Defaults.returnDuration
        return Playback.Play(path, opts)
    end

    return Playback.Play({
        name = 'preview',
        id = 0,
        points = pathOrPoints,
        returnDuration = returnDuration or Config.Defaults.returnDuration,
        startMode = opts and opts.startMode or Config.Defaults.startMode,
        returnMode = opts and opts.returnMode or Config.Defaults.returnMode,
        returnFade = opts and opts.returnFade or false,
        returnLoopTransition = opts and opts.returnLoopTransition,
        returnLoopHold = opts and opts.returnLoopHold,
    }, opts)
end
