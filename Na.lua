-- Unnamed ESP - generic player-only core
-- GUI, settings menu, colour picker, custom game modules and object ESP removed.
-- Edit the CONFIG table below to change the ESP options.

assert(Drawing, "Drawing API is not supported by this executor")

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local LocalPlayer = Players.LocalPlayer

-- Clean up a previous copy if this script is executed again.
if shared and shared.UnnamedESPCoreStop then
    pcall(shared.UnnamedESPCoreStop)
end

local CONFIG = {
    Enabled = true,

    ShowTeammates = true,
    UseActualTeamColor = false,

    ShowNames = true,
    ShowDistance = true,
    ShowHealth = true,
    ShowBoxes = true,
    ShowTracers = true,
    ShowHeadDot = false,
    VisibilityCheck = false,

    TextOutline = true,
    TextSize = 14,
    MaxDistance = 2500,
    TracerOrigin = "Bottom", -- "Bottom", "Center", or "Top"

    EnemyColor = Color3.fromRGB(255, 0, 0),
    TeamColor = Color3.fromRGB(0, 255, 0),
}

local playerDrawings = {}
local connections = {}
local stopped = false
local raycastParams = RaycastParams.new()
raycastParams.FilterType = Enum.RaycastFilterType.Exclude

local function newDrawing(className, properties)
    local object = Drawing.new(className)
    for property, value in pairs(properties or {}) do
        object[property] = value
    end
    return object
end

local function setVisible(object, visible)
    if object then
        object.Visible = visible
    end
end

local function makePlayerDrawings()
    local drawings = {
        Box = {
            newDrawing("Line", {Thickness = 1, Color = CONFIG.EnemyColor}),
            newDrawing("Line", {Thickness = 1, Color = CONFIG.EnemyColor}),
            newDrawing("Line", {Thickness = 1, Color = CONFIG.EnemyColor}),
            newDrawing("Line", {Thickness = 1, Color = CONFIG.EnemyColor}),
        },
        Tracer = newDrawing("Line", {Thickness = 1, Color = CONFIG.EnemyColor}),
        Name = newDrawing("Text", {
            Center = true,
            Outline = CONFIG.TextOutline,
            Size = CONFIG.TextSize,
            Color = Color3.new(1, 1, 1),
        }),
        Info = newDrawing("Text", {
            Center = true,
            Outline = CONFIG.TextOutline,
            Size = math.max(CONFIG.TextSize - 1, 1),
            Color = Color3.new(1, 1, 1),
        }),
        HeadDot = newDrawing("Circle", {
            Filled = true,
            NumSides = 20,
            Color = CONFIG.EnemyColor,
        }),
    }

    return drawings
end

local function hideDrawings(drawings)
    for _, line in ipairs(drawings.Box) do
        setVisible(line, false)
    end
    setVisible(drawings.Tracer, false)
    setVisible(drawings.Name, false)
    setVisible(drawings.Info, false)
    setVisible(drawings.HeadDot, false)
end

local function removeDrawings(drawings)
    hideDrawings(drawings)
    for _, line in ipairs(drawings.Box) do
        line:Remove()
    end
    drawings.Tracer:Remove()
    drawings.Name:Remove()
    drawings.Info:Remove()
    drawings.HeadDot:Remove()
end

local function getCharacterParts(character)
    if not character then
        return nil
    end

    local humanoid = character:FindFirstChildOfClass("Humanoid")
    local head = character:FindFirstChild("Head")
    local root = character:FindFirstChild("HumanoidRootPart")
        or character:FindFirstChild("Torso")
        or character:FindFirstChild("UpperTorso")

    if not humanoid or not head or not root or humanoid.Health <= 0 then
        return nil
    end

    return humanoid, head, root
end

local function isTeammate(player)
    if player.Neutral and LocalPlayer.Neutral then
        return true
    end
    return player.TeamColor == LocalPlayer.TeamColor
end

local function getPlayerColor(player)
    if CONFIG.UseActualTeamColor then
        return player.TeamColor.Color
    end
    return isTeammate(player) and CONFIG.TeamColor or CONFIG.EnemyColor
end

local function hasLineOfSight(character, targetPosition, camera)
    local origin = camera.CFrame.Position
    local direction = targetPosition - origin
    local ignored = {LocalPlayer.Character, camera}

    -- Transparent and non-collidable parts are skipped, matching the original ESP's
    -- visibility-check behaviour without relying on its deprecated ray API.
    for _ = 1, 20 do
        raycastParams.FilterDescendantsInstances = ignored
        local result = Workspace:Raycast(origin, direction, raycastParams)

        if not result then
            return true
        end
        if result.Instance:IsDescendantOf(character) then
            return true
        end
        if result.Instance.Transparency < 0.3 and result.Instance.CanCollide then
            return false
        end

        table.insert(ignored, result.Instance)
    end

    return false
end

local function getScreenBounds(character, camera)
    local boxCFrame, boxSize = character:GetBoundingBox()
    local half = boxSize / 2
    local minX, minY = math.huge, math.huge
    local maxX, maxY = -math.huge, -math.huge
    local foundInFront = false

    for x = -1, 1, 2 do
        for y = -1, 1, 2 do
            for z = -1, 1, 2 do
                local corner = boxCFrame:PointToWorldSpace(Vector3.new(
                    half.X * x,
                    half.Y * y,
                    half.Z * z
                ))
                local point, onScreen = camera:WorldToViewportPoint(corner)

                if point.Z > 0 then
                    foundInFront = true
                    minX = math.min(minX, point.X)
                    minY = math.min(minY, point.Y)
                    maxX = math.max(maxX, point.X)
                    maxY = math.max(maxY, point.Y)
                end
            end
        end
    end

    if not foundInFront then
        return nil
    end

    return minX, minY, maxX, maxY
end

local function updateBox(box, minX, minY, maxX, maxY, color)
    local topLeft = Vector2.new(minX, minY)
    local topRight = Vector2.new(maxX, minY)
    local bottomLeft = Vector2.new(minX, maxY)
    local bottomRight = Vector2.new(maxX, maxY)

    local segments = {
        {topLeft, topRight},
        {topRight, bottomRight},
        {bottomRight, bottomLeft},
        {bottomLeft, topLeft},
    }

    for index, segment in ipairs(segments) do
        local line = box[index]
        line.From = segment[1]
        line.To = segment[2]
        line.Color = color
        line.Visible = true
    end
end

local function getTracerOrigin(camera)
    local viewport = camera.ViewportSize
    if CONFIG.TracerOrigin == "Top" then
        return Vector2.new(viewport.X / 2, 0)
    elseif CONFIG.TracerOrigin == "Center" then
        return viewport / 2
    end
    return Vector2.new(viewport.X / 2, viewport.Y)
end

local function updatePlayer(player, drawings, camera)
    local character = player.Character
    local humanoid, head, root = getCharacterParts(character)

    if not CONFIG.Enabled or not character or not humanoid then
        hideDrawings(drawings)
        return
    end

    local teammate = isTeammate(player)
    if teammate and not CONFIG.ShowTeammates then
        hideDrawings(drawings)
        return
    end

    local distance = (camera.CFrame.Position - head.Position).Magnitude
    if distance > CONFIG.MaxDistance then
        hideDrawings(drawings)
        return
    end

    if CONFIG.VisibilityCheck and not hasLineOfSight(character, head.Position, camera) then
        hideDrawings(drawings)
        return
    end

    local color = getPlayerColor(player)
    local headPosition, headOnScreen = camera:WorldToViewportPoint(head.Position)
    local minX, minY, maxX, maxY = getScreenBounds(character, camera)
    local inFront = headPosition.Z > 0

    if CONFIG.ShowBoxes and minX and minY and maxX and maxY then
        updateBox(drawings.Box, minX, minY, maxX, maxY, color)
    else
        for _, line in ipairs(drawings.Box) do
            line.Visible = false
        end
    end

    if CONFIG.ShowTracers and inFront then
        local tracer = drawings.Tracer
        tracer.From = getTracerOrigin(camera)
        tracer.To = Vector2.new(headPosition.X, headPosition.Y)
        tracer.Color = color
        tracer.Transparency = math.clamp(1 - distance / 200, 0.25, 0.85)
        tracer.Visible = true
    else
        drawings.Tracer.Visible = false
    end

    if inFront and headOnScreen then
        local name = drawings.Name
        local info = drawings.Info
        local textSize = CONFIG.TextSize

        if CONFIG.ShowNames then
            name.Text = player.Name
            name.Size = textSize
            name.Outline = CONFIG.TextOutline
            name.Color = color
            name.Position = Vector2.new(headPosition.X, minY and minY - textSize - 2 or headPosition.Y - 24)
            name.Visible = true
        else
            name.Visible = false
        end

        local infoParts = {}
        if CONFIG.ShowDistance then
            table.insert(infoParts, string.format("[%d]", math.floor(distance + 0.5)))
        end
        if CONFIG.ShowHealth then
            local health = math.max(0, math.floor(humanoid.Health + 0.5))
            local maxHealth = math.max(0, math.floor(humanoid.MaxHealth + 0.5))
            table.insert(infoParts, string.format("[%d/%d]", health, maxHealth))
        end

        if #infoParts > 0 then
            info.Text = table.concat(infoParts, " ")
            info.Size = math.max(textSize - 1, 1)
            info.Outline = CONFIG.TextOutline
            info.Position = Vector2.new(
                headPosition.X,
                name.Visible and (name.Position.Y + name.TextBounds.Y + 2)
                    or (minY and minY - textSize - 2 or headPosition.Y - 24)
            )
            info.Visible = true
        else
            info.Visible = false
        end
    else
        drawings.Name.Visible = false
        drawings.Info.Visible = false
    end

    if CONFIG.ShowHeadDot and inFront and headOnScreen then
        local top = camera:WorldToViewportPoint(head.Position + Vector3.new(0, head.Size.Y / 2, 0))
        local bottom = camera:WorldToViewportPoint(head.Position - Vector3.new(0, head.Size.Y / 2, 0))
        drawings.HeadDot.Position = Vector2.new(headPosition.X, headPosition.Y)
        drawings.HeadDot.Radius = math.max(2, math.abs(top.Y - bottom.Y) / 2)
        drawings.HeadDot.Color = color
        drawings.HeadDot.Visible = true
    else
        drawings.HeadDot.Visible = false
    end
end

local function stop()
    if stopped then
        return
    end
    stopped = true

    for _, connection in ipairs(connections) do
        connection:Disconnect()
    end

    for _, drawings in pairs(playerDrawings) do
        removeDrawings(drawings)
    end
    table.clear(playerDrawings)
    if shared and shared.UnnamedESPCoreStop == stop then
        shared.UnnamedESPCoreStop = nil
    end
end

local function onPlayerRemoving(player)
    local drawings = playerDrawings[player]
    if drawings then
        removeDrawings(drawings)
        playerDrawings[player] = nil
    end
end

connections[#connections + 1] = Players.PlayerRemoving:Connect(onPlayerRemoving)
connections[#connections + 1] = RunService.RenderStepped:Connect(function()
    if stopped then
        return
    end

    local camera = Workspace.CurrentCamera
    if not camera then
        return
    end

    for _, player in ipairs(Players:GetPlayers()) do
        if player ~= LocalPlayer then
            local drawings = playerDrawings[player]
            if not drawings then
                drawings = makePlayerDrawings()
                playerDrawings[player] = drawings
            end
            updatePlayer(player, drawings, camera)
        end
    end
end)

-- Exposes a stop function for manual cleanup if required.
if shared then
    shared.UnnamedESPCoreStop = stop
end
