Freecam = Freecam or {}

local active = false
local cam = nil
local speed = Config.Freecam.speed
local onResult = nil

local function rotationToDirection(rot)
    local z = math.rad(rot.z)
    local x = math.rad(rot.x)
    local num = math.abs(math.cos(x))
    return vector3(-math.sin(z) * num, math.cos(z) * num, math.sin(x))
end

local function clamp(value, min, max)
    if value < min then return min end
    if value > max then return max end
    return value
end

local function destroy()
    if cam and DoesCamExist(cam) then
        DestroyCam(cam, false)
    end
    cam = nil
    RenderScriptCams(false, true, 300, true, true)
    SetPlayerControl(PlayerId(), true, 0)
    active = false
    SendNUIMessage({ action = 'freecamControls', show = false })
end

local function applyPointToCam(point)
    if not cam or not DoesCamExist(cam) or type(point) ~= 'table' then
        return false
    end
    if not point.x or not point.y or not point.z then
        return false
    end
    SetCamCoord(cam, point.x + 0.0, point.y + 0.0, point.z + 0.0)
    SetCamRot(cam, (point.rx or 0.0) + 0.0, (point.ry or 0.0) + 0.0, (point.rz or 0.0) + 0.0, 2)
    SetCamFov(cam, (point.fov or Config.Defaults.fov) + 0.0)
    return true
end

function Freecam.IsActive()
    return active
end

function Freecam.Cancel()
    if not active then
        return
    end
    local cb = onResult
    onResult = nil
    destroy()
    if cb then
        cb(nil)
    end
end

---@param callback fun(point: table|nil)
---@param initialPoint table|nil
---@param existingPoints table|nil
function Freecam.Start(callback, initialPoint, existingPoints)
    if active then
        Freecam.Cancel()
        Wait(50)
    end

    onResult = callback
    active = true
    speed = Config.Freecam.speed

    local jumpPoints = {}
    if type(existingPoints) == 'table' then
        for i = 1, #existingPoints do
            local p = existingPoints[i]
            if type(p) == 'table' and p.x and p.y and p.z then
                jumpPoints[#jumpPoints + 1] = p
            end
        end
    end
    local jumpIndex = 0
    local jumpTotal = #jumpPoints

    local camX, camY, camZ
    local rotX, rotY, rotZ
    local fov = Config.Defaults.fov + 0.0

    if type(initialPoint) == 'table' and initialPoint.x and initialPoint.y and initialPoint.z then
        camX = initialPoint.x + 0.0
        camY = initialPoint.y + 0.0
        camZ = initialPoint.z + 0.0
        rotX = (initialPoint.rx or 0.0) + 0.0
        rotY = (initialPoint.ry or 0.0) + 0.0
        rotZ = (initialPoint.rz or 0.0) + 0.0
        fov = (initialPoint.fov or Config.Defaults.fov) + 0.0

        -- Prefer starting jump index on the point being edited
        for i = 1, jumpTotal do
            local p = jumpPoints[i]
            if p == initialPoint
                or (p.x == initialPoint.x and p.y == initialPoint.y and p.z == initialPoint.z) then
                jumpIndex = i
                break
            end
        end
    else
        local ped = PlayerPedId()
        local coords = GetEntityCoords(ped)
        local heading = GetEntityHeading(ped)
        camX, camY, camZ = coords.x, coords.y, coords.z + 1.0
        rotX, rotY, rotZ = 0.0, 0.0, heading
    end

    cam = CreateCam('DEFAULT_SCRIPTED_CAMERA', true)
    SetCamCoord(cam, camX, camY, camZ)
    SetCamRot(cam, rotX, rotY, rotZ, 2)
    SetCamFov(cam, fov)
    SetCamActive(cam, true)
    RenderScriptCams(true, true, 300, true, true)
    SetPlayerControl(PlayerId(), false, 0)

    SendNUIMessage({
        action = 'freecamControls',
        show = true,
        pointJump = {
            index = jumpIndex,
            total = jumpTotal,
        },
    })

    local function notifyJump()
        SendNUIMessage({
            action = 'freecamPointJump',
            index = jumpIndex,
            total = jumpTotal,
        })
    end

    local function jumpBy(delta)
        if jumpTotal <= 0 then
            return
        end
        if jumpIndex <= 0 then
            jumpIndex = delta > 0 and 1 or jumpTotal
        else
            jumpIndex = ((jumpIndex - 1 + delta) % jumpTotal) + 1
        end
        if applyPointToCam(jumpPoints[jumpIndex]) then
            notifyJump()
        end
    end

    CreateThread(function()
        while active do
            DisableAllControlActions(0)
            SetPauseMenuActive(false)
            EnableControlAction(0, 1, true)  -- look LR
            EnableControlAction(0, 2, true)  -- look UD
            EnableControlAction(0, 241, true) -- scroll up
            EnableControlAction(0, 242, true) -- scroll down
            EnableControlAction(0, 191, true) -- Enter
            EnableControlAction(0, 201, true) -- Enter alt

            local rot = GetCamRot(cam, 2)
            local pos = GetCamCoord(cam)
            local frameTime = GetFrameTime()

            -- Mouse look
            local mouseX = GetDisabledControlNormal(0, 1)
            local mouseY = GetDisabledControlNormal(0, 2)
            local sens = Config.Freecam.lookSensitivity
            local newX = clamp(rot.x - mouseY * sens, -89.0, 89.0)
            local newZ = rot.z - mouseX * sens
            SetCamRot(cam, newX, 0.0, newZ, 2)
            rot = GetCamRot(cam, 2)

            local forward = rotationToDirection(rot)
            local right = vector3(forward.y, -forward.x, 0.0)

            local move = vector3(0.0, 0.0, 0.0)

            -- WASD
            if IsDisabledControlPressed(0, 32) then -- W
                move = move + forward
            end
            if IsDisabledControlPressed(0, 33) then -- S
                move = move - forward
            end
            if IsDisabledControlPressed(0, 34) then -- A
                move = move - right
            end
            if IsDisabledControlPressed(0, 35) then -- D
                move = move + right
            end

            -- Q / E vertical
            if IsDisabledControlPressed(0, 44) then -- Q
                move = move + vector3(0.0, 0.0, 1.0)
            end
            if IsDisabledControlPressed(0, 38) then -- E
                move = move + vector3(0.0, 0.0, -1.0)
            end

            -- Scroll speed
            if IsDisabledControlJustPressed(0, 241) then
                speed = clamp(speed + Config.Freecam.speedStep, Config.Freecam.minSpeed, Config.Freecam.maxSpeed)
            elseif IsDisabledControlJustPressed(0, 242) then
                speed = clamp(speed - Config.Freecam.speedStep, Config.Freecam.minSpeed, Config.Freecam.maxSpeed)
            end

            local len = #move
            if len > 0.001 then
                move = (move / len) * speed * (frameTime * 60.0)
                SetCamCoord(cam, pos.x + move.x, pos.y + move.y, pos.z + move.z)
            end

            -- Jump to existing points (G / H)
            if IsDisabledControlJustPressed(0, 47) then -- G
                jumpBy(-1)
            elseif IsDisabledControlJustPressed(0, 74) then -- H
                jumpBy(1)
            end

            -- Enter save
            if IsDisabledControlJustPressed(0, 191) or IsDisabledControlJustPressed(0, 201) then
                local finalPos = GetCamCoord(cam)
                local finalRot = GetCamRot(cam, 2)
                local point = {
                    x = tonumber(('%.3f'):format(finalPos.x)),
                    y = tonumber(('%.3f'):format(finalPos.y)),
                    z = tonumber(('%.3f'):format(finalPos.z)),
                    rx = tonumber(('%.3f'):format(finalRot.x)),
                    ry = tonumber(('%.3f'):format(finalRot.y)),
                    rz = tonumber(('%.3f'):format(finalRot.z)),
                    fov = tonumber(('%.1f'):format(GetCamFov(cam))),
                    transition = Config.Defaults.transition,
                    hold = Config.Defaults.hold or 0,
                }
                local cb = onResult
                onResult = nil
                destroy()
                if cb then
                    cb(point)
                end
                break
            end

            -- Esc cancel
            if IsDisabledControlJustPressed(0, 200) or IsDisabledControlJustPressed(0, 322) or IsDisabledControlJustPressed(0, 199) then
                SetPauseMenuActive(false)
                local cb = onResult
                onResult = nil
                destroy()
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
                if cb then
                    cb(nil)
                end
                break
            end

            Wait(0)
        end
    end)
end
