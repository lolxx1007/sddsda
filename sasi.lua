local repo = 'https://raw.githubusercontent.com/violin-suzutsuki/LinoriaLib/main/'
local Library = loadstring(game:HttpGet(repo .. 'Library.lua'))()
local ThemeManager = loadstring(game:HttpGet(repo .. 'addons/ThemeManager.lua'))()
local SaveManager = loadstring(game:HttpGet(repo .. 'addons/SaveManager.lua'))()

local Players = game:GetService("Players")
local RealRunService = game:GetService("RunService")

local function Give(conn)
    if Library.GiveSignal then Library:GiveSignal(conn) end
    return conn
end

local function WrapSignal(signal)
    return {
        Connect = function(_, fn)
            return Give(signal:Connect(fn))
        end
    }
end

local RunService = {
    RenderStepped = WrapSignal(RealRunService.RenderStepped),
    Heartbeat = WrapSignal(RealRunService.Heartbeat),
    Stepped = WrapSignal(RealRunService.Stepped),
    BindToRenderStep = function(_, name, priority, fn) return RealRunService:BindToRenderStep(name, priority, fn) end,
    UnbindFromRenderStep = function(_, name) return RealRunService:UnbindFromRenderStep(name) end
}
local UserInputService = game:GetService("UserInputService")
local Lighting = game:GetService("Lighting")
local Camera = workspace.CurrentCamera
local LocalPlayer = Players.LocalPlayer

local Window = Library:CreateWindow({
    Title = 'Chigur.Hook',
    Center = true,
    AutoShow = true,
    TabPadding = 8
})

local Tabs = {
    Visuals  = Window:AddTab('Visuals'),
    Combat   = Window:AddTab('Combat'),
    Movement = Window:AddTab('Movement'),
    World    = Window:AddTab('World'),
    ['UI Settings'] = Window:AddTab('UI Settings'),
}

local function IsAlive(plr)
    local char = plr.Character
    if not char then return false end
    local hum = char:FindFirstChildOfClass("Humanoid")
    return hum and hum.Health > 0
end

local esp_table = {
    settings = {
        enemy = {
            main_settings = { dist_check = false, max_distance = 3000 },
            enabled = false, box = false, health_bar = false, name = false, health_text = false, distance = false, weapon = false,
            box_color = { Color3.new(1,1,1), Color3.new(1,1,1), 0 },
            health_bar_color = { Color3.new(1,1,1), Color3.new(1,1,1) },
            name_color = { Color3.new(1,1,1), 0 },
            health_text_color = { Color3.new(1,1,1), 0 },
            distance_color = { Color3.new(1,1,1), 0 },
            weapon_color = { Color3.new(1,1,1), 0 },
            chams = false,
            team_colors = true,
            cop_color     = Color3.fromRGB(0, 170, 255),
            neutral_color = Color3.fromRGB(255, 255, 255)
        }
    }
}

local loaded_plrs = {}
local gui_inset  = game:GetService("GuiService"):GetGuiInset()
local container  = Instance.new("Folder", game:GetService("CoreGui").RobloxGui)

local esp = {}
esp.create_obj = function(new, args, tbl)
    local obj = Instance.new(new)
    for i, v in pairs(args) do obj[i] = v end
    if tbl then table.insert(tbl, obj) end
    return obj
end

local ManualCops = {}
local function isCop(plr)
    if ManualCops[plr.Name] then return true end
    if plr.Character then
        for _, v in pairs(plr.Character:GetDescendants()) do
            if v.Name == "RRUniform" then return true end
        end
    end
    return false
end

local ChamSettings = {
    Mode = 'Outline',
    FillColor = Color3.fromRGB(0, 255, 140),
    FillTransparency = 0.6,
    OutlineColor = Color3.fromRGB(0, 255, 140),
    OutlineTransparency = 0,
}

local function GetWeapon(plr)
    local char = plr.Character
    local w = char and char:GetAttribute("Weapon")
    if w == nil then w = plr:GetAttribute("Weapon") end
    return w ~= nil and tostring(w) or nil
end

local WeaponIcon = { Enabled = false, Size = 24 }
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local IconIndex = {}
local IconIndexBuilt = false
local IconIndexBusy = false

local function NormalizeImage(v)
    if v == nil then return nil end
    v = tostring(v)
    if v == "" then return nil end
    if v:match("^%d+$") then return "rbxassetid://" .. v end
    return v
end

local function ImageOf(d)
    if d:IsA("ImageLabel") or d:IsA("ImageButton") then return NormalizeImage(d.Image) end
    if d:IsA("Decal") or d:IsA("Texture") then return NormalizeImage(d.Texture) end
    if d:IsA("Tool") then
        local t = NormalizeImage(d.TextureId)
        if t then return t end
    end
    if d:IsA("StringValue") and d.Value:find("rbxasset", 1, true) then return d.Value end
    for _, k in ipairs({ "Icon", "Image", "Thumbnail", "ImageId", "TextureId" }) do
        local a = d:GetAttribute(k)
        if type(a) == "string" or type(a) == "number" then
            local n = NormalizeImage(a)
            if n then return n end
        end
    end
    return nil
end

local function BuildIconIndex()
    if IconIndexBuilt or IconIndexBusy then return end
    IconIndexBusy = true
    task.spawn(function()
        local roots = { ReplicatedStorage }
        local pg = LocalPlayer:FindFirstChildOfClass("PlayerGui")
        if pg then table.insert(roots, pg) end
        local count = 0
        for _, root in ipairs(roots) do
            for _, d in ipairs(root:GetDescendants()) do
                local img = ImageOf(d)
                if img then
                    local p = d.Parent
                    local keys = { d.Name:lower() }
                    if p then
                        table.insert(keys, p.Name:lower())
                        if p.Parent then table.insert(keys, p.Parent.Name:lower()) end
                    end
                    for _, k in ipairs(keys) do
                        if IconIndex[k] == nil then IconIndex[k] = img end
                    end
                end
                count = count + 1
                if count % 400 == 0 then task.wait() end
            end
        end
        IconIndexBuilt = true
        IconIndexBusy = false
    end)
end

local function GetWeaponIcon(name)
    if not name then return nil end
    if not IconIndexBuilt then
        BuildIconIndex()
        return nil
    end
    local key = name:lower()
    return IconIndex[key] or IconIndex[(key:gsub("_m%d+$", ""))]
end

local function DumpWeaponIcons()
    if not IconIndexBuilt then
        BuildIconIndex()
        Library:Notify("Index is building, press again in a few seconds", 4)
        return
    end
    local lines = { "== weapons seen" }
    local seen = {}
    for _, plr in ipairs(Players:GetPlayers()) do
        local w = GetWeapon(plr)
        if w and not seen[w] then
            seen[w] = true
            lines[#lines + 1] = w .. " -> " .. tostring(GetWeaponIcon(w) or "NO ICON")
        end
    end
    lines[#lines + 1] = "== full index"
    local all = {}
    for k, v in pairs(IconIndex) do all[#all + 1] = k .. " = " .. v end
    table.sort(all)
    for _, l in ipairs(all) do lines[#lines + 1] = l end
    pcall(function() writefile("weapon_icons.txt", table.concat(lines, "\n")) end)
    Library:Notify("Saved weapon_icons.txt", 4)
end

local create_esp, destroy_esp

create_esp = function(plr_instance)
    loaded_plrs[plr_instance] = { obj = {}, connections = {} }
    local plr = loaded_plrs[plr_instance]
    local obj = plr.obj

    local main_holder = esp.create_obj("Frame", { Parent = container, ZIndex = 2, BorderSizePixel = 0, Size = UDim2.fromScale(0,0), Position = UDim2.fromScale(0,0), BackgroundTransparency = 1, Visible = false }, obj)
    local box_holder = esp.create_obj("Frame", { Parent = main_holder, ZIndex = -1, BorderSizePixel = 0, Size = UDim2.new(1,-2,1,-2), Position = UDim2.new(0,1,0,1), BackgroundTransparency = 1 }, obj)
    local main_box = esp.create_obj("UIStroke", { Parent = box_holder, ApplyStrokeMode = Enum.ApplyStrokeMode.Border, LineJoinMode = Enum.LineJoinMode.Miter, Color = Color3.new(1,1,1) }, obj)

    local main_name = esp.create_obj("TextLabel", { Parent = main_holder, TextStrokeTransparency = 0, BorderSizePixel = 0, TextSize = 12, Font = Enum.Font.GothamBold, TextColor3 = Color3.new(1,1,1), BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5,0), Size = UDim2.new(0,10000,0,13), Text = plr_instance.Name, Position = UDim2.new(0.5,0,0,-17) }, obj)
    local main_distance = esp.create_obj("TextLabel", { Parent = main_holder, TextStrokeTransparency = 0, BorderSizePixel = 0, TextSize = 12, Font = Enum.Font.GothamBold, TextColor3 = Color3.new(1,1,1), BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5,0), Size = UDim2.new(0,10000,0,13), Text = "0m", Position = UDim2.new(0.5,0,1,1) }, obj)

    local main_weapon_icon = esp.create_obj("ImageLabel", { Parent = main_holder, BackgroundTransparency = 1, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5,0), Size = UDim2.fromOffset(24, 24), ScaleType = Enum.ScaleType.Fit, Visible = false, Position = UDim2.new(0.5,0,1,1) }, obj)
    local main_weapon = esp.create_obj("TextLabel", { Parent = main_holder, TextStrokeTransparency = 0, BorderSizePixel = 0, TextSize = 12, Font = Enum.Font.GothamBold, TextColor3 = Color3.new(1,1,1), BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5,0), Size = UDim2.new(0,10000,0,13), Text = "", Visible = false, Position = UDim2.new(0.5,0,1,1) }, obj)

    local health_bar_holder  = esp.create_obj("Frame",     { Parent = main_holder, BackgroundColor3 = Color3.new(0,0,0), Size = UDim2.new(0,1,1,0), Position = UDim2.new(0,-5,0,0), BorderSizePixel = 0 }, obj)
    local main_health_bar    = esp.create_obj("Frame",     { Parent = health_bar_holder, ZIndex = 2, BorderSizePixel = 0, BackgroundColor3 = Color3.new(0,0,0), Size = UDim2.new(1,0,0,0) }, obj)
    local main_health_text   = esp.create_obj("TextLabel", { Parent = main_health_bar, TextStrokeTransparency = 0, BorderSizePixel = 0, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Right, Font = Enum.Font.GothamBold, TextColor3 = Color3.new(1,1,1), BackgroundTransparency = 1, AnchorPoint = Vector2.new(1,0), Size = UDim2.new(50,0,0,6), Text = "100", Position = UDim2.new(-2,0,1,0) }, obj)
    local health_bar_thing   = esp.create_obj("Frame",     { Parent = health_bar_holder, BorderSizePixel = 0, BackgroundColor3 = Color3.new(1,1,1), AnchorPoint = Vector2.new(0,1), Size = UDim2.new(1,0,1,0), Position = UDim2.new(0,0,1,0) }, obj)

    local chamHL = Instance.new("Highlight")
    chamHL.FillTransparency = 1
    chamHL.OutlineTransparency = 1
    chamHL.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
    chamHL.Adornee = plr_instance.Character
    chamHL.Parent = container
    table.insert(plr.obj, chamHL)
    plr.connections["cham_respawn"] = plr_instance.CharacterAdded:Connect(function(char)
        chamHL.Adornee = char
    end)

    plr.connections["render"] = RunService.RenderStepped:Connect(function()
        local s = esp_table.settings.enemy
        if not s.enabled then
            main_holder.Visible = false
            chamHL.Adornee = nil
            return
        end

        local character = plr_instance.Character
        if not character then
            main_holder.Visible = false
            chamHL.Adornee = nil
            return
        end

        local root = character:FindFirstChild("HumanoidRootPart")
        local head = character:FindFirstChild("Head")
        local humanoid = character:FindFirstChildOfClass("Humanoid")

        if not humanoid or humanoid.Health <= 0 then
            main_holder.Visible = false
            chamHL.Adornee = nil
            return
        end

        if not root or not head then
            main_holder.Visible = false
            chamHL.Adornee = nil
            return
        end

        local dist = (Camera.CFrame.Position - root.Position).Magnitude
        if s.main_settings.dist_check and dist > s.main_settings.max_distance then
            main_holder.Visible = false
            chamHL.Adornee = nil
            return
        end
        if not s.chams then chamHL.Adornee = nil end

        local headPos, onScreen = Camera:WorldToViewportPoint(head.Position + Vector3.new(0,0.5,0))
        local rootPos, onScreenRoot = Camera:WorldToViewportPoint(root.Position - Vector3.new(0,3,0))
        if not onScreen and not onScreenRoot then
            main_holder.Visible = false
            return
        end

        main_holder.Visible = true
        local height = math.abs(headPos.Y - rootPos.Y) * 1.2
        local width  = height / 2
        main_holder.Position = UDim2.fromOffset(headPos.X - width/2 - gui_inset.X, headPos.Y - gui_inset.Y)
        main_holder.Size = UDim2.fromOffset(width, height)

        main_box.Enabled = s.box
        main_box.Color = s.team_colors and (isCop(plr_instance) and s.cop_color or s.neutral_color) or s.box_color[1]

        main_name.Visible = s.name
        main_name.TextColor3 = s.team_colors and (isCop(plr_instance) and s.cop_color or s.neutral_color) or s.name_color[1]

        main_distance.Text = math.floor(dist) .. "m"
        main_distance.Visible = s.distance
        local y = 1
        local weaponName = s.weapon and GetWeapon(plr_instance) or nil
        local iconId = (s.weapon and WeaponIcon.Enabled and weaponName) and GetWeaponIcon(weaponName) or nil
        if iconId then
            if main_weapon_icon.Image ~= iconId then main_weapon_icon.Image = iconId end
            main_weapon_icon.Size = UDim2.fromOffset(WeaponIcon.Size, WeaponIcon.Size)
            main_weapon_icon.Position = UDim2.new(0.5, 0, 1, y)
            y = y + WeaponIcon.Size + 1
        end
        main_weapon_icon.Visible = iconId ~= nil

        main_weapon.Visible = s.weapon
        if s.weapon then
            main_weapon.Text = weaponName or "-"
            main_weapon.TextColor3 = s.weapon_color[1]
            main_weapon.Position = UDim2.new(0.5, 0, 1, y)
            y = y + 13
        end

        main_distance.Position = UDim2.new(0.5, 0, 1, y)

        health_bar_holder.Visible = s.health_bar
        main_health_text.Visible = s.health_text
        if humanoid then
            main_health_text.Text = tostring(math.floor(humanoid.Health))
            main_health_bar.Size = UDim2.fromScale(1, 1 - (humanoid.Health / humanoid.MaxHealth))
        end

        if s.chams then
            chamHL.Adornee = character
            if ChamSettings.Mode == 'Fill' or ChamSettings.Mode == 'Both' then
                chamHL.FillColor = ChamSettings.FillColor
                chamHL.FillTransparency = ChamSettings.FillTransparency
            else
                chamHL.FillTransparency = 1
            end
            if ChamSettings.Mode == 'Outline' or ChamSettings.Mode == 'Both' then
                chamHL.OutlineColor = ChamSettings.OutlineColor
                chamHL.OutlineTransparency = ChamSettings.OutlineTransparency
            else
                chamHL.OutlineTransparency = 1
            end
        else
            chamHL.Adornee = nil
        end
    end)
end

destroy_esp = function(player)
    if not loaded_plrs[player] then return end
    for _, v in pairs(loaded_plrs[player].connections) do v:Disconnect() end
    for _, v in pairs(loaded_plrs[player].obj) do v:Destroy() end
    loaded_plrs[player] = nil
end

for _, player in pairs(Players:GetPlayers()) do if LocalPlayer ~= player then create_esp(player) end end
Give(Players.PlayerAdded:Connect(create_esp))
Give(Players.PlayerRemoving:Connect(destroy_esp))

local EspGroup    = Tabs.Visuals:AddRightGroupbox('Player ESP')
local BoxSettings = esp_table.settings.enemy

EspGroup:AddToggle('MasterEspToggle',  { Text = 'Enable Player ESP',  Default = false, Callback = function(v) BoxSettings.enabled = v end })
EspGroup:AddSlider('MaxDistanceEsp', { Text = 'Max Distance (Studs)', Default = 3000, Min = 100, Max = 3000, Rounding = 0, Callback = function(v) BoxSettings.main_settings.max_distance = v; BoxSettings.main_settings.dist_check = true end })
EspGroup:AddToggle('BoxesToggle',      { Text = 'Show Boxes',         Default = false, Callback = function(v) BoxSettings.box = v end })
EspGroup:AddToggle('NamesToggle',      { Text = 'Show Names',         Default = false, Callback = function(v) BoxSettings.name = v end })
EspGroup:AddToggle('DistanceToggle',   { Text = 'Show Distance',      Default = false, Callback = function(v) BoxSettings.distance = v end })
EspGroup:AddToggle('HealthToggle',     { Text = 'Show Health',        Default = false, Callback = function(v) BoxSettings.health_bar = v; BoxSettings.health_text = v end })
EspGroup:AddToggle('WeaponToggle',     { Text = 'Show Weapon',        Default = false, Callback = function(v) BoxSettings.weapon = v end })

EspGroup:AddToggle('ChamsToggle', { Text = 'Show Chams', Default = false, Callback = function(v) BoxSettings.chams = v end })
EspGroup:AddDropdown('ChamsMode', { Values = {'Fill','Outline','Both'}, Default = 'Outline', Text = 'Chams Mode', Callback = function(v) ChamSettings.Mode = v end })
EspGroup:AddLabel('Chams Fill Color'):AddColorPicker('ChamsFillColor', { Default = Color3.fromRGB(0,255,140), Callback = function(v) ChamSettings.FillColor = v end })
EspGroup:AddSlider('ChamsFillTransparency', { Text = 'Fill Transparency', Default = 0.6, Min = 0, Max = 1, Rounding = 2, Callback = function(v) ChamSettings.FillTransparency = v end })
EspGroup:AddLabel('Chams Outline Color'):AddColorPicker('ChamsOutlineColor', { Default = Color3.fromRGB(0,255,140), Callback = function(v) ChamSettings.OutlineColor = v end })
EspGroup:AddSlider('ChamsOutlineTransparency', { Text = 'Outline Transparency', Default = 0, Min = 0, Max = 1, Rounding = 2, Callback = function(v) ChamSettings.OutlineTransparency = v end })

EspGroup:AddToggle('WeaponIconToggle', { Text = 'Show Weapon Icon',   Default = false, Callback = function(v) WeaponIcon.Enabled = v; if v then BuildIconIndex() end end })
EspGroup:AddSlider('WeaponIconSize',   { Text = 'Weapon Icon Size',   Default = 24, Min = 12, Max = 64, Rounding = 0, Callback = function(v) WeaponIcon.Size = v end })
EspGroup:AddButton('Dump Weapon Icons', DumpWeaponIcons)

EspGroup:AddLabel('Box Color')      :AddColorPicker('BoxColor',         { Default = Color3.fromRGB(255,255,255), Callback = function(v) BoxSettings.box_color[1] = v; BoxSettings.box_color[2] = v end })
EspGroup:AddLabel('Name Color')     :AddColorPicker('NameColor',        { Default = Color3.fromRGB(255,255,255), Callback = function(v) BoxSettings.name_color[1] = v end })
EspGroup:AddLabel('Distance Color') :AddColorPicker('DistanceColor',    { Default = Color3.fromRGB(255,255,255), Callback = function(v) BoxSettings.distance_color[1] = v end })
EspGroup:AddLabel('Weapon Color')   :AddColorPicker('WeaponColor',      { Default = Color3.fromRGB(255,255,255), Callback = function(v) BoxSettings.weapon_color[1] = v end })

local TeamGroup = Tabs.Visuals:AddLeftGroupbox('Team ESP')
TeamGroup:AddToggle('TeamColorsToggle', { Text = 'Team Colors (Cop = blue)', Default = true, Callback = function(v) BoxSettings.team_colors = v end })
TeamGroup:AddLabel('Cop Color')    :AddColorPicker('CopColor',     { Default = Color3.fromRGB(0,170,255),   Callback = function(v) BoxSettings.cop_color = v end })
TeamGroup:AddLabel('Neutral Color'):AddColorPicker('NeutralColor', { Default = Color3.fromRGB(255,255,255), Callback = function(v) BoxSettings.neutral_color = v end })
TeamGroup:AddLabel('Manual cops (nick, nick):')
TeamGroup:AddInput('CopInput', { Default = '', Text = 'Cops', Placeholder = 'nick1, nick2', Callback = function(Value)
    ManualCops = {}
    for name in string.gmatch(Value or "", "[^,%s]+") do ManualCops[name] = true end
end })

local VisualsMisc = Tabs.Visuals:AddLeftGroupbox('World ESP')
local WorldSettings = { Bags = false, Cars = false, Color = Color3.fromRGB(255, 165, 0), MaxDist = 3000 }

VisualsMisc:AddToggle('BagsEsp', { Text = 'Bags ESP', Default = false, Callback = function(v) WorldSettings.Bags = v end })
VisualsMisc:AddToggle('CarsEsp', { Text = 'Cars ESP', Default = false, Callback = function(v) WorldSettings.Cars = v end })
VisualsMisc:AddSlider('WorldMaxDistance', { Text = 'World ESP Max Distance', Default = 3000, Min = 100, Max = 3000, Rounding = 0, Callback = function(v) WorldSettings.MaxDist = v end })
VisualsMisc:AddLabel('World Color'):AddColorPicker('WorldColor', { Default = Color3.fromRGB(255, 165, 0), Callback = function(v) WorldSettings.Color = v end })

local WorldEspObjects = {}
local BagFolders = { "RRDeathBags", "B_KOPILKY" }
local worldEspTick = 0

local function GetObjectPart(obj)
    if obj:IsA("BasePart") then return obj end
    if obj:IsA("Model") then
        return obj.PrimaryPart or obj:FindFirstChildWhichIsA("BasePart", true)
    end
    return nil
end

local function CollectObjects(root, out)
    for _, child in ipairs(root:GetChildren()) do
        if child:IsA("Model") or child:IsA("BasePart") then
            out[#out + 1] = child
        elseif child:IsA("Folder") then
            CollectObjects(child, out)
        end
    end
end

local function RemoveESP(obj)
    local data = WorldEspObjects[obj]
    if not data then return end
    pcall(function() data.hl:Destroy() end)
    pcall(function() data.bb:Destroy() end)
    WorldEspObjects[obj] = nil
end

local function ApplyESP(obj, part, color, nameText, distText)
    local data = WorldEspObjects[obj]
    if data and (not data.hl.Parent or not data.bb.Parent) then
        RemoveESP(obj)
        data = nil
    end
    if not data then
        local hl = Instance.new("Highlight")
        hl.Name = "ChigurWorldEsp"
        hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
        hl.FillTransparency = 1
        hl.OutlineTransparency = 0
        hl.Adornee = obj
        hl.Parent = container

        local bb = Instance.new("BillboardGui")
        bb.Name = "ChigurWorldEspText"
        bb.Size = UDim2.fromOffset(200, 26)
        bb.StudsOffset = Vector3.new(0, 3, 0)
        bb.AlwaysOnTop = true
        bb.Adornee = part
        bb.Parent = container

        local function MakeLabel(yOffset)
            local l = Instance.new("TextLabel")
            l.Size = UDim2.new(1, 0, 0, 13)
            l.Position = UDim2.fromOffset(0, yOffset)
            l.BackgroundTransparency = 1
            l.BorderSizePixel = 0
            l.TextStrokeTransparency = 0
            l.TextSize = 12
            l.Font = Enum.Font.GothamBold
            l.Parent = bb
            return l
        end

        data = { hl = hl, bb = bb, name = MakeLabel(0), dist = MakeLabel(13) }
        WorldEspObjects[obj] = data
    end
    data.hl.FillColor = color
    data.hl.OutlineColor = color
    data.bb.Adornee = part
    data.name.TextColor3 = color
    data.dist.TextColor3 = color
    data.name.Text = nameText
    data.dist.Text = distText .. "m"
end

local function UpdateWorldESP()
    if tick() - worldEspTick < 0.2 then return end
    worldEspTick = tick()

    local camPos = Camera.CFrame.Position
    local objects = {}
    if WorldSettings.Bags then
        for _, folderName in ipairs(BagFolders) do
            local folder = workspace:FindFirstChild(folderName)
            if folder then CollectObjects(folder, objects) end
        end
    end
    if WorldSettings.Cars then
        local carsFolder = workspace:FindFirstChild("Cars")
        if carsFolder then CollectObjects(carsFolder, objects) end
    end

    local alive = {}
    for _, obj in ipairs(objects) do
        local part = GetObjectPart(obj)
        if part then
            local dist = (camPos - part.Position).Magnitude
            if dist <= WorldSettings.MaxDist then
                ApplyESP(obj, part, WorldSettings.Color, obj.Name, math.floor(dist))
                alive[obj] = true
            end
        end
    end

    for obj in pairs(WorldEspObjects) do
        if not alive[obj] or not obj.Parent then RemoveESP(obj) end
    end
end

RunService.RenderStepped:Connect(UpdateWorldESP)

local Overrides = {}
local function NewOverride(getInst, onDisable)
    local o = { enabled = false, values = {}, backup = {} }
    function o:Set(state)
        if state then
            local inst = getInst(true)
            if not inst then return end
            self.backup = {}
            for k in pairs(self.values) do self.backup[k] = inst[k] end
            self.enabled = true
        else
            if not self.enabled then return end
            self.enabled = false
            local inst = getInst(false)
            if inst then
                for k, v in pairs(self.backup) do pcall(function() inst[k] = v end) end
            end
            if onDisable then onDisable() end
        end
    end
    function o:Step()
        if not self.enabled then return end
        local inst = getInst(true)
        if not inst then return end
        for k, v in pairs(self.values) do
            if inst[k] ~= v then inst[k] = v end
        end
    end
    table.insert(Overrides, o)
    return o
end

local LightStack = { layers = {}, base = {} }
local function lightTop(key)
    for i = #LightStack.layers, 1, -1 do
        local l = LightStack.layers[i]
        if l.enabled and l.values[key] ~= nil then return l.values[key] end
    end
    return nil
end
function LightStack:Apply()
    for k in pairs(self.base) do
        local v = lightTop(k)
        if v ~= nil and Lighting[k] ~= v then pcall(function() Lighting[k] = v end) end
    end
end

-- слой Lighting: запоминает оригинал при включении и возвращает его (или значение слоя ниже) при выключении
local function NewLightOverride(weak)
    local o = { enabled = false, values = {} }
    function o:Set(state)
        state = not not state
        if state == self.enabled then return end
        self.enabled = state
        if state then
            for k in pairs(self.values) do
                if LightStack.base[k] == nil then LightStack.base[k] = Lighting[k] end
            end
        else
            for k in pairs(self.values) do
                local v = lightTop(k)
                if v == nil then
                    local orig = LightStack.base[k]
                    if orig ~= nil then pcall(function() Lighting[k] = orig end) end
                    LightStack.base[k] = nil
                else
                    pcall(function() Lighting[k] = v end)
                end
            end
        end
        LightStack:Apply()
    end
    function o:Step() end
    table.insert(LightStack.layers, weak and 1 or (#LightStack.layers + 1), o)
    table.insert(Overrides, o)
    return o
end

RunService.RenderStepped:Connect(function()
    for _, o in ipairs(Overrides) do o:Step() end
    LightStack:Apply()
end)

local function getLighting() return Lighting end

local FullBrightO = NewLightOverride()
FullBrightO.values = { Ambient = Color3.fromRGB(255,255,255), OutdoorAmbient = Color3.fromRGB(255,255,255), Brightness = 3 }

VisualsMisc:AddToggle('FullBrightToggle', { Text = 'Full Bright', Default = false, Callback = function(v)
    FullBrightO:Set(v)
end })

local OptimizeGroup = Tabs.Visuals:AddRightGroupbox('Optimization')

local LowGfxO = NewLightOverride()
LowGfxO.values = { GlobalShadows = false }
local oldQuality
OptimizeGroup:AddToggle('LowGFXToggle', { Text = 'Low Graphics', Default = false, Callback = function(v)
    LowGfxO:Set(v)
    if v then
        if not oldQuality then
            local ok, q = pcall(function() return settings().Rendering.QualityLevel end)
            if ok then oldQuality = q end
        end
        pcall(function() settings().Rendering.QualityLevel = Enum.QualityLevel.Level01 end)
    elseif oldQuality then
        local q = oldQuality
        pcall(function() settings().Rendering.QualityLevel = q end)
        oldQuality = nil
    end
end })

local NoFogO = NewLightOverride()
NoFogO.values = { FogEnd = 100000 }
OptimizeGroup:AddToggle('RemoveFogToggle', { Text = 'Remove Fog', Default = false, Callback = function(v)
    NoFogO:Set(v)
end })

local particleBackup = {}
OptimizeGroup:AddToggle('RemoveParticlesToggle', { Text = 'Remove Particles', Default = false, Callback = function(v)
    if v then
        for _, obj in pairs(workspace:GetDescendants()) do
            if obj:IsA("ParticleEmitter") or obj:IsA("Smoke") or obj:IsA("Fire") or obj:IsA("Sparkles") then
                if particleBackup[obj] == nil then particleBackup[obj] = obj.Enabled end
                obj.Enabled = false
            end
        end
    else
        for obj, was in pairs(particleBackup) do
            if obj.Parent then obj.Enabled = was end
        end
        particleBackup = {}
    end
end })

local ViewGroup = Tabs.Visuals:AddRightGroupbox('View Settings')

local old_fov = Camera.FieldOfView
local fov_changer, fov_changer_size = false, 100

ViewGroup:AddToggle('FOVChangerToggle', { Text = 'FOV Changer', Default = false, Callback = function(v)
    fov_changer = v
    Camera.FieldOfView = fov_changer and fov_changer_size or old_fov
end })

ViewGroup:AddSlider('FOVChangerSlider', { Text = 'Desired FOV', Default = 100, Min = 10, Max = 120, Rounding = 1, Callback = function(v)
    fov_changer_size = v
    Camera.FieldOfView = fov_changer and fov_changer_size or old_fov
end })

Give(Camera:GetPropertyChangedSignal("FieldOfView"):Connect(function()
    if Camera.FieldOfView ~= fov_changer_size then
        old_fov = Camera.FieldOfView
    end
    if not fov_changer then return end
    Camera.FieldOfView = fov_changer_size
end))

local function GetAimScreenPos()
    if UserInputService.MouseBehavior == Enum.MouseBehavior.LockCenter then
        return Camera.ViewportSize / 2
    end
    return UserInputService:GetMouseLocation()
end

local CrossGroup = Tabs.Visuals:AddLeftGroupbox('Custom Crosshair')
local CrossSettings = {
    Enabled = false,
    Color = Color3.fromRGB(0, 255, 140),
    Length = 8,
    Thickness = 2,
    Gap = 4,
    Dot = false,
    Outline = true,
    HideCursor = false
}

local crossGui = Instance.new("ScreenGui")
crossGui.Name = "ChigurCrosshair"
crossGui.IgnoreGuiInset = true
crossGui.ResetOnSpawn = false
crossGui.Enabled = false
crossGui.Parent = game:GetService("CoreGui")

local function MakeCrossPart()
    local f = Instance.new("Frame")
    f.BorderSizePixel = 0
    f.Parent = crossGui
    local s = Instance.new("UIStroke")
    s.Color = Color3.new(0, 0, 0)
    s.Thickness = 1
    s.Parent = f
    return { frame = f, stroke = s }
end

local crossTop, crossBottom, crossLeft, crossRight, crossDot = MakeCrossPart(), MakeCrossPart(), MakeCrossPart(), MakeCrossPart(), MakeCrossPart()

local function UpdateCrosshair()
    local c = CrossSettings
    crossGui.Enabled = c.Enabled
    if not c.Enabled then return end

    if c.HideCursor then UserInputService.MouseIconEnabled = false end

    local pos = GetAimScreenPos()
    local x, y = math.floor(pos.X + 0.5), math.floor(pos.Y + 0.5)
    local len, th, gap = c.Length, c.Thickness, c.Gap
    local half = th / 2

    crossTop.frame.Size = UDim2.fromOffset(th, len)
    crossTop.frame.Position = UDim2.fromOffset(x - half, y - gap - len)
    crossBottom.frame.Size = UDim2.fromOffset(th, len)
    crossBottom.frame.Position = UDim2.fromOffset(x - half, y + gap)
    crossLeft.frame.Size = UDim2.fromOffset(len, th)
    crossLeft.frame.Position = UDim2.fromOffset(x - gap - len, y - half)
    crossRight.frame.Size = UDim2.fromOffset(len, th)
    crossRight.frame.Position = UDim2.fromOffset(x + gap, y - half)
    crossDot.frame.Size = UDim2.fromOffset(th, th)
    crossDot.frame.Position = UDim2.fromOffset(x - half, y - half)
    crossDot.frame.Visible = c.Dot

    for _, p in ipairs({ crossTop, crossBottom, crossLeft, crossRight, crossDot }) do
        p.frame.BackgroundColor3 = c.Color
        p.stroke.Enabled = c.Outline
    end
end

CrossGroup:AddToggle('CrosshairEnabled', { Text = 'Enable Crosshair', Default = false, Callback = function(v)
    CrossSettings.Enabled = v
    if not v then UserInputService.MouseIconEnabled = true end
    UpdateCrosshair()
end })
CrossGroup:AddLabel('Crosshair Color'):AddColorPicker('CrosshairColor', { Default = CrossSettings.Color, Callback = function(v) CrossSettings.Color = v end })
CrossGroup:AddSlider('CrosshairLength', { Text = 'Length', Default = 8, Min = 1, Max = 40, Rounding = 0, Callback = function(v) CrossSettings.Length = v end })
CrossGroup:AddSlider('CrosshairThickness', { Text = 'Thickness', Default = 2, Min = 1, Max = 10, Rounding = 0, Callback = function(v) CrossSettings.Thickness = v end })
CrossGroup:AddSlider('CrosshairGap', { Text = 'Gap', Default = 4, Min = 0, Max = 30, Rounding = 0, Callback = function(v) CrossSettings.Gap = v end })
CrossGroup:AddToggle('CrosshairDot', { Text = 'Center Dot', Default = false, Callback = function(v) CrossSettings.Dot = v end })
CrossGroup:AddToggle('CrosshairOutline', { Text = 'Outline', Default = true, Callback = function(v) CrossSettings.Outline = v end })
CrossGroup:AddToggle('CrosshairHideCursor', { Text = 'Hide Default Cursor', Default = false, Callback = function(v)
    CrossSettings.HideCursor = v
    if not v then UserInputService.MouseIconEnabled = true end
end })

local BacktrackGroup = Tabs.Visuals:AddLeftGroupbox('My Backtrack')
local BacktrackSettings = {
    Enabled = false,
    Style = 'Chams',
    AutoLatency = true,
    Latency = 100,
    Color = Color3.fromRGB(255, 170, 0)
}

BacktrackGroup:AddToggle('BacktrackEnabled', { Text = 'Show My Backtrack', Default = false, Callback = function(v) BacktrackSettings.Enabled = v end })
BacktrackGroup:AddDropdown('BacktrackStyle', { Values = {'Chams','Skeleton','Both'}, Default = 'Chams', Text = 'Style', Callback = function(v) BacktrackSettings.Style = v end })
BacktrackGroup:AddToggle('BacktrackAuto', { Text = 'Auto Latency (ping)', Default = true, Callback = function(v) BacktrackSettings.AutoLatency = v end })
BacktrackGroup:AddSlider('BacktrackLatency', { Text = 'Manual Latency (ms)', Default = 100, Min = 0, Max = 1000, Rounding = 0, Callback = function(v) BacktrackSettings.Latency = v end })
BacktrackGroup:AddLabel('Backtrack Color'):AddColorPicker('BacktrackColor', { Default = BacktrackSettings.Color, Callback = function(v) BacktrackSettings.Color = v end })

local btGui = Instance.new("ScreenGui")
btGui.Name = "ChigurBacktrack"
btGui.IgnoreGuiInset = true
btGui.ResetOnSpawn = false
btGui.Parent = game:GetService("CoreGui")

local btHistory = {}
local btGhost = nil
local btLines = {}

local R15_BONES = {
    {"Head", "UpperTorso"}, {"UpperTorso", "LowerTorso"},
    {"UpperTorso", "LeftUpperArm"}, {"LeftUpperArm", "LeftLowerArm"}, {"LeftLowerArm", "LeftHand"},
    {"UpperTorso", "RightUpperArm"}, {"RightUpperArm", "RightLowerArm"}, {"RightLowerArm", "RightHand"},
    {"LowerTorso", "LeftUpperLeg"}, {"LeftUpperLeg", "LeftLowerLeg"}, {"LeftLowerLeg", "LeftFoot"},
    {"LowerTorso", "RightUpperLeg"}, {"RightUpperLeg", "RightLowerLeg"}, {"RightLowerLeg", "RightFoot"}
}
local R6_BONES = {
    {"Head", "Torso"}, {"Torso", "Left Arm"}, {"Torso", "Right Arm"}, {"Torso", "Left Leg"}, {"Torso", "Right Leg"}
}

local function GetBtLine(i)
    local l = btLines[i]
    if not l then
        l = Instance.new("Frame")
        l.BorderSizePixel = 0
        l.AnchorPoint = Vector2.new(0.5, 0.5)
        l.Parent = btGui
        btLines[i] = l
    end
    return l
end

local function BtDestroyGhost()
    if btGhost then
        pcall(function() btGhost.model:Destroy() end)
        btGhost = nil
    end
end

local function BacktrackCleanup()
    BtDestroyGhost()
    pcall(function() btGui:Destroy() end)
end

local function BtGetLatency()
    if BacktrackSettings.AutoLatency then
        local ok, ping = pcall(function() return LocalPlayer:GetNetworkPing() end)
        return math.clamp((ok and ping or 0) * 1000, 0, 1500)
    end
    return BacktrackSettings.Latency
end

local function BtSample(target)
    for i = #btHistory, 1, -1 do
        if btHistory[i].t <= target then return btHistory[i] end
    end
    return btHistory[1]
end

local function BtEnsureGhost(char)
    if btGhost and btGhost.char == char and btGhost.model.Parent then return btGhost end
    BtDestroyGhost()
    local model = Instance.new("Model")
    model.Name = "ChigurGhost"
    local parts = {}
    for _, part in ipairs(char:GetChildren()) do
        if part:IsA("BasePart") and part.Name ~= "HumanoidRootPart" then
            local g = Instance.new("Part")
            g.Name = part.Name
            g.Size = part.Size
            g.Anchored = true
            g.CanCollide = false
            g.CanQuery = false
            g.CanTouch = false
            g.Massless = true
            g.CastShadow = false
            g.Material = Enum.Material.ForceField
            g.Transparency = 0.5
            g.Parent = model
            parts[part.Name] = g
        end
    end
    local hl = Instance.new("Highlight")
    hl.FillTransparency = 1
    hl.OutlineTransparency = 0
    hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
    hl.Adornee = model
    hl.Parent = model
    model.Parent = Camera
    btGhost = { model = model, parts = parts, hl = hl, char = char }
    return btGhost
end

RunService.Heartbeat:Connect(function()
    local char = LocalPlayer.Character
    if not BacktrackSettings.Enabled or not char or not IsAlive(LocalPlayer) then
        if #btHistory > 0 then table.clear(btHistory) end
        return
    end
    local now = tick()
    local cfs = {}
    for _, part in ipairs(char:GetChildren()) do
        if part:IsA("BasePart") then cfs[part.Name] = part.CFrame end
    end
    btHistory[#btHistory + 1] = { t = now, cf = cfs }
    while #btHistory > 0 and now - btHistory[1].t > 2.5 do table.remove(btHistory, 1) end
end)

local function UpdateBacktrack()
    local c = BacktrackSettings
    local char = LocalPlayer.Character
    local useChams = c.Enabled and (c.Style == 'Chams' or c.Style == 'Both')
    local useSkel = c.Enabled and (c.Style == 'Skeleton' or c.Style == 'Both')

    local sample = nil
    if c.Enabled and char and #btHistory > 0 then
        sample = BtSample(tick() - BtGetLatency() / 1000)
    end

    if useChams and sample then
        local g = BtEnsureGhost(char)
        for name, gp in pairs(g.parts) do
            local cf = sample.cf[name]
            if cf then gp.CFrame = cf end
            gp.Color = c.Color
        end
        g.hl.OutlineColor = c.Color
    else
        BtDestroyGhost()
    end

    local linesUsed = 0
    if useSkel and sample then
        local bones = sample.cf["UpperTorso"] and R15_BONES or R6_BONES
        for _, bone in ipairs(bones) do
            local a, b = sample.cf[bone[1]], sample.cf[bone[2]]
            if a and b then
                local pa, onA = Camera:WorldToViewportPoint(a.Position)
                local pb, onB = Camera:WorldToViewportPoint(b.Position)
                if onA and onB then
                    linesUsed = linesUsed + 1
                    local p1, p2 = Vector2.new(pa.X, pa.Y), Vector2.new(pb.X, pb.Y)
                    local delta = p2 - p1
                    local line = GetBtLine(linesUsed)
                    line.Position = UDim2.fromOffset((p1.X + p2.X) / 2, (p1.Y + p2.Y) / 2)
                    line.Size = UDim2.fromOffset(delta.Magnitude, 1.5)
                    line.Rotation = math.deg(math.atan2(delta.Y, delta.X))
                    line.BackgroundColor3 = c.Color
                    line.Visible = true
                end
            end
        end
    end
    for i = linesUsed + 1, #btLines do btLines[i].Visible = false end
end

local CombatGroup = Tabs.Combat:AddLeftGroupbox('Anti-Aim')
local AntiAimSettings = {
    Enabled = false,
    IdleMode = 'Spin',
    MoveMode = 'Spin',
    IdleSpeed = 120,
    MoveSpeed = 720,
    Direction = 'Right',
    PauseAiming = false
}

CombatGroup:AddToggle('AAEnabled', { Text = 'Enable Anti-Aim', Default = false, Callback = function(v) AntiAimSettings.Enabled = v end }):AddKeyPicker('AAKey', { Default = 'LeftShift', Mode = 'Always', Text = 'Anti-Aim key', NoUI = false })
CombatGroup:AddDropdown('AAIdleMode', { Values = {'Spin','Jitter','Static','Off'}, Default = 'Spin', Text = 'Standing Mode', Callback = function(v) AntiAimSettings.IdleMode = v end })
CombatGroup:AddSlider('AAIdleSpeed', { Text = 'Standing Speed (deg/s)', Default = 120, Min = 10, Max = 1440, Rounding = 0, Callback = function(v) AntiAimSettings.IdleSpeed = v end })
CombatGroup:AddDropdown('AAMoveMode', { Values = {'Spin','Jitter','Static','Off'}, Default = 'Spin', Text = 'Moving Mode', Callback = function(v) AntiAimSettings.MoveMode = v end })
CombatGroup:AddSlider('AAMoveSpeed', { Text = 'Moving Speed (deg/s)', Default = 720, Min = 10, Max = 1440, Rounding = 0, Callback = function(v) AntiAimSettings.MoveSpeed = v end })
CombatGroup:AddDropdown('AADirection', { Values = {'Right','Left'}, Default = 'Right', Text = 'Spin Direction', Callback = function(v) AntiAimSettings.Direction = v end })
CombatGroup:AddToggle('AAPauseAiming', { Text = 'Pause While Aiming (RMB)', Default = false, Callback = function(v) AntiAimSettings.PauseAiming = v end })

local aaTick = 0
local aaActive = false
local aaOldAutoRotate = true
local aaYaw = nil

local function RestoreAntiAim()
    aaYaw = nil
    if not aaActive then return end
    aaActive = false
    local char = LocalPlayer.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    if hum then hum.AutoRotate = aaOldAutoRotate end
end

local function ApplyAntiAim()
    if not aaYaw or not aaActive then return end
    local char = LocalPlayer.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    local root = char and char:FindFirstChild("HumanoidRootPart")
    if not hum or not root then return end
    hum.AutoRotate = false
    root.CFrame = CFrame.new(root.Position) * CFrame.Angles(0, aaYaw, 0)
end

local aaConn = RunService.Heartbeat:Connect(function(delta)
    local char = LocalPlayer.Character
    local hum  = char and char:FindFirstChildOfClass("Humanoid")
    local root = char and char:FindFirstChild("HumanoidRootPart")
    if not hum or not root then
        aaYaw = nil
        return
    end

    local keyOk = Options.AAKey and Options.AAKey:GetState()
    local aiming = AntiAimSettings.PauseAiming and UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton2)
    local moving = hum.MoveDirection.Magnitude > 0.1
    local mode = moving and AntiAimSettings.MoveMode or AntiAimSettings.IdleMode
    local speed = moving and AntiAimSettings.MoveSpeed or AntiAimSettings.IdleSpeed

    local active = AntiAimSettings.Enabled and keyOk and mode ~= 'Off' and hum.SeatPart == nil and not aiming and hum.Health > 0
    if not active then
        RestoreAntiAim()
        return
    end

    if not aaActive then
        aaActive = true
        aaOldAutoRotate = hum.AutoRotate
    end

    local look = Camera.CFrame.LookVector
    local camYaw = math.atan2(-look.X, -look.Z)
    local sign = AntiAimSettings.Direction == 'Left' and -1 or 1

    if mode == 'Spin' then
        aaTick = (aaTick + sign * speed * delta) % 360
        aaYaw = math.rad(aaTick)
    elseif mode == 'Jitter' then
        aaYaw = camYaw + (tick() % 0.2 < 0.1 and math.rad(90) or math.rad(-90))
    else
        aaYaw = camYaw + math.pi
    end

    ApplyAntiAim()
end)

pcall(function() RunService:UnbindFromRenderStep("ChigurAntiAim") end)
RunService:BindToRenderStep("ChigurAntiAim", Enum.RenderPriority.Camera.Value + 5, ApplyAntiAim)

local SilentGroup    = Tabs.Combat:AddRightGroupbox('Silent Aim')
local SilentSettings = { Enabled = false, FOV = 250, VisibleCheck = true, TargetPart = 'Head', ShowFOV = true, FOVColor = Color3.fromRGB(255,255,255), IgnoreCops = false }

SilentGroup:AddToggle('SAEnabled',  { Text = 'Enable Silent Aim', Default = false, Callback = function(v) SilentSettings.Enabled = v end }):AddKeyPicker('SAKey', { Default = 'None', SyncToggleState = true, Mode = 'Toggle', Text = 'Silent Aim', NoUI = false })
SilentGroup:AddSlider('SAFOV',      { Text = 'FOV Radius', Default = 250, Min = 50, Max = 800, Rounding = 0, Callback = function(v) SilentSettings.FOV = v end })
SilentGroup:AddDropdown('SATarget', { Values = {'Head','HumanoidRootPart','Hitbox_Chest','Hitbox_Legs','RRHitHead'}, Default = 'Head', Text = 'Target Hitbox', Callback = function(v) SilentSettings.TargetPart = v end })
SilentGroup:AddToggle('SAVisible',  { Text = 'Visible Check', Default = true, Callback = function(v) SilentSettings.VisibleCheck = v end })
SilentGroup:AddToggle('SAIgnoreCops', { Text = 'Ignore Cops (Outfit)', Default = false, Callback = function(v) SilentSettings.IgnoreCops = v end })
SilentGroup:AddToggle('SAFOVShow',  { Text = 'Show FOV Circle', Default = true, Callback = function(v) SilentSettings.ShowFOV = v end })
SilentGroup:AddLabel('FOV Color'):AddColorPicker('SAFOVColor', { Default = Color3.fromRGB(255,255,255), Callback = function(v) SilentSettings.FOVColor = v end })

local fovGui = Instance.new("ScreenGui")
fovGui.Name = "ChigurFOV"; fovGui.IgnoreGuiInset = true; fovGui.ResetOnSpawn = false
fovGui.Parent = game:GetService("CoreGui")

local fovCircle = Instance.new("Frame")
fovCircle.AnchorPoint = Vector2.new(0.5,0.5); fovCircle.BackgroundTransparency = 1
fovCircle.Parent = fovGui
Instance.new("UICorner", fovCircle).CornerRadius = UDim.new(1,0)
local fovStroke = Instance.new("UIStroke")
fovStroke.Color = SilentSettings.FOVColor; fovStroke.Thickness = 1.5; fovStroke.Parent = fovCircle

local closestTarget = nil
local function GetClosestPlayer()
    if not SilentSettings.Enabled then return nil end
    local closestDist = math.huge
    local target = nil
    local crosshair = Vector2.new(Camera.ViewportSize.X/2, Camera.ViewportSize.Y/2)

    for _, plr in pairs(Players:GetPlayers()) do
        if plr ~= LocalPlayer and IsAlive(plr) then
            if SilentSettings.IgnoreCops and isCop(plr) then continue end
            local part = plr.Character:FindFirstChild(SilentSettings.TargetPart)
            if part then
                local screenPos, onScreen = Camera:WorldToViewportPoint(part.Position)
                if onScreen then
                    local dist = (Vector2.new(screenPos.X, screenPos.Y) - crosshair).Magnitude
                    if dist <= SilentSettings.FOV and dist < closestDist then
                        if SilentSettings.VisibleCheck then
                            local rp = RaycastParams.new()
                            rp.FilterType = Enum.RaycastFilterType.Exclude
                            local ignore = { Camera }
                            if LocalPlayer.Character then table.insert(ignore, LocalPlayer.Character) end
                            rp.FilterDescendantsInstances = ignore
                            local ray = workspace:Raycast(Camera.CFrame.Position, (part.Position - Camera.CFrame.Position), rp)
                            if ray and not ray.Instance:IsDescendantOf(plr.Character) then continue end
                        end
                        closestDist = dist; target = part
                    end
                end
            end
        end
    end
    return target
end

local AimbotGroup = Tabs.Combat:AddLeftGroupbox('Aimbot')
local AimbotSettings = { Enabled = false, FOV = 150, Smooth = 5, TargetPart = 'Head', VisibleCheck = true, ShowFOV = true, FOVColor = Color3.fromRGB(255, 80, 80), Filter = 'All', IgnoreCops = false }

AimbotGroup:AddToggle('AimbotEnabled', { Text = 'Enable Aimbot', Default = false, Callback = function(v) AimbotSettings.Enabled = v end }):AddKeyPicker('AimbotKey', { Default = 'MB2', Mode = 'Hold', Text = 'Aimbot key', NoUI = false })
AimbotGroup:AddSlider('AimbotFOV', { Text = 'FOV Radius', Default = 150, Min = 20, Max = 800, Rounding = 0, Callback = function(v) AimbotSettings.FOV = v end })
AimbotGroup:AddSlider('AimbotSmooth', { Text = 'Smoothness', Default = 5, Min = 1, Max = 20, Rounding = 0, Callback = function(v) AimbotSettings.Smooth = v end })
AimbotGroup:AddDropdown('AimbotTarget', { Values = {'Head','HumanoidRootPart','Hitbox_Chest','Hitbox_Legs','RRHitHead'}, Default = 'Head', Text = 'Target Hitbox', Callback = function(v) AimbotSettings.TargetPart = v end })
AimbotGroup:AddDropdown('AimbotFilter', { Values = {'All','Cops','Non-Cops'}, Default = 'All', Text = 'Target Filter', Callback = function(v) AimbotSettings.Filter = v end })
AimbotGroup:AddToggle('AimbotIgnoreCops', { Text = 'Ignore Cops (Outfit)', Default = false, Callback = function(v) AimbotSettings.IgnoreCops = v end })
AimbotGroup:AddToggle('AimbotVisible', { Text = 'Visible Check', Default = true, Callback = function(v) AimbotSettings.VisibleCheck = v end })
AimbotGroup:AddToggle('AimbotShowFOV', { Text = 'Show FOV Circle', Default = true, Callback = function(v) AimbotSettings.ShowFOV = v end })
AimbotGroup:AddLabel('Aimbot FOV Color'):AddColorPicker('AimbotFOVColor', { Default = AimbotSettings.FOVColor, Callback = function(v) AimbotSettings.FOVColor = v end })

local aimFovCircle = Instance.new("Frame")
aimFovCircle.AnchorPoint = Vector2.new(0.5, 0.5)
aimFovCircle.BackgroundTransparency = 1
aimFovCircle.Parent = fovGui
Instance.new("UICorner", aimFovCircle).CornerRadius = UDim.new(1, 0)
local aimFovStroke = Instance.new("UIStroke")
aimFovStroke.Color = AimbotSettings.FOVColor
aimFovStroke.Thickness = 1.5
aimFovStroke.Parent = aimFovCircle

local function GetAimbotTarget(center)
    local c = AimbotSettings
    local best, bestDist = nil, math.huge
    for _, plr in ipairs(Players:GetPlayers()) do
        if plr ~= LocalPlayer and IsAlive(plr) then
            local allowed = true
            if c.IgnoreCops and isCop(plr) then continue end
            if c.Filter ~= 'All' then
                local cop = isCop(plr)
                allowed = (c.Filter == 'Cops' and cop) or (c.Filter == 'Non-Cops' and not cop)
            end
            local part = allowed and plr.Character:FindFirstChild(c.TargetPart)
            if part then
                local sp, onScreen = Camera:WorldToViewportPoint(part.Position)
                if onScreen then
                    local d = (Vector2.new(sp.X, sp.Y) - center).Magnitude
                    if d <= c.FOV and d < bestDist then
                        local visible = true
                        if c.VisibleCheck then
                            local rp = RaycastParams.new()
                            rp.FilterType = Enum.RaycastFilterType.Exclude
                            local ignore = { Camera }
                            if LocalPlayer.Character then table.insert(ignore, LocalPlayer.Character) end
                            rp.FilterDescendantsInstances = ignore
                            local hit = workspace:Raycast(Camera.CFrame.Position, part.Position - Camera.CFrame.Position, rp)
                            visible = not hit or hit.Instance:IsDescendantOf(plr.Character)
                        end
                        if visible then best, bestDist = part, d end
                    end
                end
            end
        end
    end
    return best
end

RunService.RenderStepped:Connect(function()
    local c = AimbotSettings
    local center = GetAimScreenPos()
    aimFovCircle.Position = UDim2.fromOffset(center.X, center.Y)
    aimFovCircle.Size = UDim2.fromOffset(c.FOV * 2, c.FOV * 2)
    aimFovCircle.Visible = c.Enabled and c.ShowFOV
    aimFovStroke.Color = c.FOVColor

    if not c.Enabled or Library.Toggled then return end
    if not (Options.AimbotKey and Options.AimbotKey:GetState()) then return end

    local target = GetAimbotTarget(center)
    if not target then return end

    local sp = Camera:WorldToViewportPoint(target.Position)
    local step = (Vector2.new(sp.X, sp.Y) - center) / math.max(c.Smooth, 1)

    if type(mousemoverel) == "function" then
        mousemoverel(step.X, step.Y)
    else
        local goal = CFrame.lookAt(Camera.CFrame.Position, target.Position)
        Camera.CFrame = Camera.CFrame:Lerp(goal, 1 / math.max(c.Smooth, 1))
    end
end)

local NRGroup     = Tabs.Combat:AddRightGroupbox('Accuracy')
local AccSettings = { NoSpread = false, NoRecoil = false, RecoilStrength = 100 }

local GunFeel, GunFeelEase, GunFeelRecoilStep
pcall(function()
    local weapons = ReplicatedStorage:FindFirstChild("RobRushWeapons")
    local mod = weapons and weapons:FindFirstChild("GunFeel")
    if mod then GunFeel = require(mod) end
end)

if GunFeel then
    GunFeelEase = GunFeel.SPREAD_EASE
    GunFeelRecoilStep = GunFeel.recoilStep
    GunFeel.recoilStep = function(...)
        local r = GunFeelRecoilStep(...)
        if AccSettings.NoRecoil and typeof(r) == "Vector2" then
            return r * (1 - AccSettings.RecoilStrength / 100)
        end
        return r
    end
end

local function RestoreGunFeel()
    if not GunFeel then return end
    GunFeel.SPREAD_EASE = GunFeelEase
    GunFeel.recoilStep = GunFeelRecoilStep
end

NRGroup:AddToggle('NoSpreadToggle', { Text = 'No Spread', Default = false, Callback = function(v)
    AccSettings.NoSpread = v
    if GunFeel then GunFeel.SPREAD_EASE = v and 0 or GunFeelEase end
end }):AddKeyPicker('NoSpreadKey', { Default = 'None', SyncToggleState = true, Mode = 'Toggle', Text = 'No Spread', NoUI = false })
NRGroup:AddToggle('NoRecoilToggle', { Text = 'No Recoil', Default = false, Callback = function(v) AccSettings.NoRecoil = v end }):AddKeyPicker('NoRecoilKey', { Default = 'None', SyncToggleState = true, Mode = 'Toggle', Text = 'No Recoil', NoUI = false })
NRGroup:AddSlider('RecoilStrength', { Text = 'Recoil Reduction (%)', Default = 100, Min = 0, Max = 100, Rounding = 0, Callback = function(v) AccSettings.RecoilStrength = v end })

local cachedRootPos = nil

local MagicGroup = Tabs.Combat:AddRightGroupbox('Magic Bullet')
local MagicSettings = { Enabled = false, FOV = 400, TargetPart = 'Head', NoCollide = false, Debug = false }

MagicGroup:AddToggle('MagicEnabled', { Text = 'Enable Magic Bullet', Default = false, Callback = function(v)
    MagicSettings.Enabled = v
end }):AddKeyPicker('MagicKey', { Default = 'None', SyncToggleState = true, Mode = 'Toggle', Text = 'Magic Bullet', NoUI = false })
MagicGroup:AddSlider('MagicFOV', { Text = 'FOV Radius', Default = 400, Min = 50, Max = 1000, Rounding = 0, Callback = function(v) MagicSettings.FOV = v end })
MagicGroup:AddDropdown('MagicTarget', { Values = {'Head','HumanoidRootPart','Hitbox_Chest','Hitbox_Legs','RRHitHead'}, Default = 'Head', Text = 'Target Hitbox', Callback = function(v) MagicSettings.TargetPart = v end })
MagicGroup:AddToggle('BulletNoCollide', { Text = 'Bullets Ignore Walls', Default = false, Callback = function(v) MagicSettings.NoCollide = v end })
MagicGroup:AddToggle('BulletDebug', { Text = 'Debug: print bullet rays', Default = false, Callback = function(v) MagicSettings.Debug = v end })

local magicPart, magicChar = nil, nil

local function GetMagicTarget()
    local best, bestChar, bestDist = nil, nil, math.huge
    local vp = Camera.ViewportSize
    local center = Vector2.new(vp.X / 2, vp.Y / 2)
    for _, plr in ipairs(Players:GetPlayers()) do
        if plr ~= LocalPlayer and IsAlive(plr) then
            local part = plr.Character:FindFirstChild(MagicSettings.TargetPart)
                      or plr.Character:FindFirstChild("HumanoidRootPart")
            if part then
                local sp, onScreen = Camera:WorldToViewportPoint(part.Position)
                if onScreen then
                    local d = (Vector2.new(sp.X, sp.Y) - center).Magnitude
                    if d <= MagicSettings.FOV and d < bestDist then
                        best, bestChar, bestDist = part, plr.Character, d
                    end
                end
            end
        end
    end
    return best, bestChar
end

RunService.RenderStepped:Connect(function()
    if MagicSettings.Enabled then
        magicPart, magicChar = GetMagicTarget()
    else
        magicPart, magicChar = nil, nil
    end
end)

local function IsBulletRay(origin, direction)
    if typeof(origin) ~= "Vector3" or typeof(direction) ~= "Vector3" then return false end
    if (origin - Camera.CFrame.Position).Magnitude < 30 then return true end
    return cachedRootPos ~= nil and (origin - cachedRootPos).Magnitude < 30
end

local function GetAimDirection(origin, length)
    if SilentSettings.Enabled and closestTarget then
        local d = closestTarget.Position - origin
        if d.Magnitude > 0.1 then
            return d.Unit * math.max(length, d.Magnitude + 100)
        end
    end
    return nil
end

local oldNamecall
pcall(function()
    oldNamecall = hookmetamethod(game, "__namecall", newcclosure(function(...)
        if checkcaller() then return oldNamecall(...) end
        local method = getnamecallmethod()
        local self = ...
        if self ~= workspace then return oldNamecall(...) end

        if method == "Raycast" then
            local args = { ... }
            local count = select('#', ...)
            local origin, direction = args[2], args[3]
            if IsBulletRay(origin, direction) then
                if MagicSettings.Debug then
                    print("[Bullet] Raycast origin:", origin, "dir:", direction)
                end
                if MagicSettings.NoCollide then
                    local rp = RaycastParams.new()
                    rp.FilterType = Enum.RaycastFilterType.Include
                    rp.FilterDescendantsInstances = {}
                    args[4] = rp
                    return oldNamecall(table.unpack(args, 1, math.max(count, 4)))
                end
                if magicPart and magicChar and magicChar.Parent then
                    local d = magicPart.Position - origin
                    if d.Magnitude > 0.1 then
                        local rp = RaycastParams.new()
                        rp.FilterType = Enum.RaycastFilterType.Include
                        rp.FilterDescendantsInstances = { magicChar }
                        args[3] = d.Unit * math.max(direction.Magnitude, d.Magnitude + 5)
                        args[4] = rp
                        return oldNamecall(table.unpack(args, 1, math.max(count, 4)))
                    end
                end
                local newDir = GetAimDirection(origin, direction.Magnitude)
                if newDir then
                    args[3] = newDir
                    return oldNamecall(table.unpack(args, 1, count))
                end
            end
        elseif method == "FindPartOnRay" or method == "FindPartOnRayWithIgnoreList" or method == "FindPartOnRayWithWhitelist" then
            local args = { ... }
            local count = select('#', ...)
            local ray = args[2]
            if typeof(ray) == "Ray" and IsBulletRay(ray.Origin, ray.Direction) then
                if MagicSettings.Debug then
                    print("[Bullet] " .. method .. " origin:", ray.Origin, "dir:", ray.Direction)
                end
                if MagicSettings.NoCollide then
                    setnamecallmethod("FindPartOnRayWithWhitelist")
                    return oldNamecall(self, ray, {})
                end
                if magicPart and magicChar and magicChar.Parent then
                    local d = magicPart.Position - ray.Origin
                    if d.Magnitude > 0.1 then
                        setnamecallmethod("FindPartOnRayWithWhitelist")
                        return oldNamecall(self, Ray.new(ray.Origin, d.Unit * math.max(ray.Direction.Magnitude, d.Magnitude + 5)), { magicChar })
                    end
                end
                local newDir = GetAimDirection(ray.Origin, ray.Direction.Magnitude)
                if newDir then
                    args[2] = Ray.new(ray.Origin, newDir)
                    return oldNamecall(table.unpack(args, 1, count))
                end
            end
        end
        return oldNamecall(...)
    end))
end)

local TargetLineSettings = {
    Enabled = false,
    Color = Color3.fromRGB(255, 0, 0),
    Thickness = 1.5,
    Dot = true,
    DotColor = Color3.fromRGB(255, 0, 0),
    DotRadius = 4
}

local TLGroup = Tabs.Combat:AddLeftGroupbox('Target Line')
TLGroup:AddToggle('TLEnabled', { Text = 'Show Target Line', Default = false, Callback = function(v) TargetLineSettings.Enabled = v end })
TLGroup:AddSlider('TLThickness', { Text = 'Line Thickness', Default = 2, Min = 1, Max = 5, Rounding = 0, Callback = function(v) TargetLineSettings.Thickness = v end })
TLGroup:AddLabel('Line Color'):AddColorPicker('TLColor', { Default = Color3.fromRGB(255, 0, 0), Callback = function(v) TargetLineSettings.Color = v end })
TLGroup:AddToggle('TLDot', { Text = 'Show Circle on Target', Default = true, Callback = function(v) TargetLineSettings.Dot = v end })
TLGroup:AddSlider('TLDotRadius', { Text = 'Circle Size', Default = 4, Min = 1, Max = 15, Rounding = 0, Callback = function(v) TargetLineSettings.DotRadius = v end })
TLGroup:AddLabel('Circle Color'):AddColorPicker('TLDotColor', { Default = Color3.fromRGB(255, 0, 0), Callback = function(v) TargetLineSettings.DotColor = v end })

local tlLine, tlDot
pcall(function()
    tlLine = Drawing.new("Line")
    tlLine.Visible = false
    tlLine.Thickness = 1.5
    tlLine.Transparency = 1

    tlDot = Drawing.new("Circle")
    tlDot.Visible = false
    tlDot.NumSides = 30
    tlDot.Filled = true
    tlDot.Thickness = 1.5
end)

local ZoomGroup = Tabs.Combat:AddRightGroupbox('Camera')
local NoZoomSettings = { Enabled = false, Base = Camera.FieldOfView }

ZoomGroup:AddToggle('NoZoomToggle', { Text = 'No Aim Zoom', Default = false, Callback = function(v) NoZoomSettings.Enabled = v end }):AddKeyPicker('NoZoomKey', { Default = 'None', SyncToggleState = true, Mode = 'Toggle', Text = 'No Aim Zoom', NoUI = false })

pcall(function() RunService:UnbindFromRenderStep("ChigurNoZoom") end)
RunService:BindToRenderStep("ChigurNoZoom", Enum.RenderPriority.Last.Value, function()
    if not NoZoomSettings.Enabled then return end
    local char = LocalPlayer.Character
    local aiming = (char and char:GetAttribute("RRAiming")) or UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton2)
    if aiming then
        Camera.FieldOfView = fov_changer and fov_changer_size or NoZoomSettings.Base
    else
        NoZoomSettings.Base = Camera.FieldOfView
    end
end)

local ClimbGroup = Tabs.Movement:AddLeftGroupbox('Wall Climb')
local ClimbSettings = { Enabled = false, Speed = 50 }

ClimbGroup:AddToggle('ClimbToggle', { Text = 'Enable Wall Climb', Default = false, Callback = function(v) ClimbSettings.Enabled = v end }):AddKeyPicker('ClimbKey', { Default = 'None', SyncToggleState = true, Mode = 'Toggle', Text = 'Wall Climb', NoUI = false })
ClimbGroup:AddSlider('ClimbSpeed', { Text = 'Climb Speed', Default = 50, Min = 10, Max = 100, Rounding = 0, Callback = function(v) ClimbSettings.Speed = v end })

RunService.RenderStepped:Connect(function(delta)
    if not ClimbSettings.Enabled then return end
    local char = LocalPlayer.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    local root = char and char:FindFirstChild("HumanoidRootPart")
    if not hum or not root then return end

    local moveDir = hum.MoveDirection
    if moveDir.Magnitude > 0 then
        local rp = RaycastParams.new()
        rp.FilterDescendantsInstances = {char}
        local ray = workspace:Raycast(root.Position, moveDir * 2, rp)
        if ray and ray.Normal.Y < 0.5 then
            root.AssemblyLinearVelocity = Vector3.new(root.AssemblyLinearVelocity.X, ClimbSettings.Speed, root.AssemblyLinearVelocity.Z)
        end
    end
end)

local SlowFallGroup = Tabs.Movement:AddRightGroupbox('SlowFall')
local SlowFallSettings = { Enabled = false, Speed = 10 }

SlowFallGroup:AddToggle('SlowFallToggle', { Text = 'Enable SlowFall', Default = false, Callback = function(v) SlowFallSettings.Enabled = v end }):AddKeyPicker('SlowFallKey', { Default = 'None', SyncToggleState = true, Mode = 'Toggle', Text = 'SlowFall', NoUI = false })
SlowFallGroup:AddSlider('SlowFallSpeed', { Text = 'Fall Speed', Default = 10, Min = 1, Max = 50, Rounding = 0, Callback = function(v) SlowFallSettings.Speed = v end })

RunService.Heartbeat:Connect(function()
    if not SlowFallSettings.Enabled then return end
    local char = LocalPlayer.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    local root = char and char:FindFirstChild("HumanoidRootPart")
    if not hum or not root or hum.Health <= 0 or hum.SeatPart then return end
    if hum.FloorMaterial ~= Enum.Material.Air then return end
    local vel = root.AssemblyLinearVelocity
    if vel.Y < -SlowFallSettings.Speed then
        root.AssemblyLinearVelocity = Vector3.new(vel.X, -SlowFallSettings.Speed, vel.Z)
    end
end)

local FlyGroup = Tabs.Movement:AddLeftGroupbox('Fly / Noclip')
local FlySettings = { Fly = false, Noclip = false, Speed = 60 }
local noclipChanged = setmetatable({}, { __mode = "k" })

local function RestoreNoclip()
    for part in pairs(noclipChanged) do
        if part.Parent then part.CanCollide = true end
    end
    table.clear(noclipChanged)
end

FlyGroup:AddToggle('NoclipToggle', { Text = 'Enable Noclip', Default = false, Callback = function(v)
    FlySettings.Noclip = v
    if not v then RestoreNoclip() end
end }):AddKeyPicker('NoclipKey', { Default = 'None', SyncToggleState = true, Mode = 'Toggle', Text = 'Noclip', NoUI = false })
FlyGroup:AddToggle('FlyToggle', { Text = 'Enable Fly', Default = false, Callback = function(v) FlySettings.Fly = v end }):AddKeyPicker('FlyKey', { Default = 'None', SyncToggleState = true, Mode = 'Toggle', Text = 'Fly', NoUI = false })
FlyGroup:AddSlider('FlySpeed', { Text = 'Fly Speed', Default = 60, Min = 10, Max = 300, Rounding = 0, Callback = function(v) FlySettings.Speed = v end })

RunService.Stepped:Connect(function()
    if not FlySettings.Noclip then return end
    local char = LocalPlayer.Character
    if not char then return end
    for _, part in ipairs(char:GetDescendants()) do
        if part:IsA("BasePart") and part.CanCollide then
            noclipChanged[part] = true
            part.CanCollide = false
        end
    end
end)

RunService.Heartbeat:Connect(function()
    if not FlySettings.Fly then return end
    local char = LocalPlayer.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    local root = char and char:FindFirstChild("HumanoidRootPart")
    if not hum or not root or hum.Health <= 0 or hum.SeatPart then return end

    local dir = Vector3.zero
    if not UserInputService:GetFocusedTextBox() then
        local cf = Camera.CFrame
        if UserInputService:IsKeyDown(Enum.KeyCode.W) then dir = dir + cf.LookVector end
        if UserInputService:IsKeyDown(Enum.KeyCode.S) then dir = dir - cf.LookVector end
        if UserInputService:IsKeyDown(Enum.KeyCode.D) then dir = dir + cf.RightVector end
        if UserInputService:IsKeyDown(Enum.KeyCode.A) then dir = dir - cf.RightVector end
        if UserInputService:IsKeyDown(Enum.KeyCode.Space) then dir = dir + Vector3.yAxis end
        if UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) then dir = dir - Vector3.yAxis end
    end

    root.AssemblyAngularVelocity = Vector3.zero
    if dir.Magnitude > 0 then
        root.AssemblyLinearVelocity = dir.Unit * FlySettings.Speed
    else
        root.AssemblyLinearVelocity = Vector3.zero
    end
end)

local DJGroup = Tabs.Movement:AddRightGroupbox('Double Jump')
local DJSettings = { Enabled = false, Count = 1, Power = 50 }
local djUsed, djLast = 0, 0

DJGroup:AddToggle('DJToggle', { Text = 'Enable Double Jump', Default = false, Callback = function(v) DJSettings.Enabled = v; djUsed = 0 end }):AddKeyPicker('DJKey', { Default = 'None', SyncToggleState = true, Mode = 'Toggle', Text = 'Double Jump', NoUI = false })
DJGroup:AddSlider('DJCount', { Text = 'Extra Jumps', Default = 1, Min = 1, Max = 5, Rounding = 0, Callback = function(v) DJSettings.Count = v end })
DJGroup:AddSlider('DJPower', { Text = 'Jump Power', Default = 50, Min = 20, Max = 120, Rounding = 0, Callback = function(v) DJSettings.Power = v end })

Give(UserInputService.JumpRequest:Connect(function()
    if not DJSettings.Enabled then return end
    local char = LocalPlayer.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    local root = char and char:FindFirstChild("HumanoidRootPart")
    if not hum or not root or hum.Health <= 0 or hum.SeatPart then return end
    if hum.FloorMaterial ~= Enum.Material.Air then
        djUsed = 0
        return
    end
    if djUsed >= DJSettings.Count or tick() - djLast < 0.25 then return end
    djUsed = djUsed + 1
    djLast = tick()
    hum:ChangeState(Enum.HumanoidStateType.Jumping)
    local vel = root.AssemblyLinearVelocity
    root.AssemblyLinearVelocity = Vector3.new(vel.X, DJSettings.Power, vel.Z)
end))

RunService.Heartbeat:Connect(function()
    if djUsed == 0 then return end
    local char = LocalPlayer.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    if hum and hum.FloorMaterial ~= Enum.Material.Air then djUsed = 0 end
end)

RunService.RenderStepped:Connect(function()
    local vp        = Camera.ViewportSize
    local crosshair = Vector2.new(vp.X/2, vp.Y/2)

    fovCircle.Position = UDim2.fromOffset(crosshair.X, crosshair.Y)
    fovCircle.Size     = UDim2.fromOffset(SilentSettings.FOV*2, SilentSettings.FOV*2)
    fovCircle.Visible  = SilentSettings.Enabled and SilentSettings.ShowFOV
    fovStroke.Color    = SilentSettings.FOVColor

    closestTarget = SilentSettings.Enabled and GetClosestPlayer() or nil

    if tlLine and tlDot then
        local show = TargetLineSettings.Enabled and closestTarget ~= nil
        if show then
            local sp, onScreen = Camera:WorldToViewportPoint(closestTarget.Position)
            if onScreen then
                local targetScreen = Vector2.new(sp.X, sp.Y)
                tlLine.From = crosshair
                tlLine.To = targetScreen
                tlLine.Color = TargetLineSettings.Color
                tlLine.Thickness = TargetLineSettings.Thickness
                tlLine.Visible = true
                tlDot.Position = targetScreen
                tlDot.Radius = TargetLineSettings.DotRadius
                tlDot.Color = TargetLineSettings.DotColor
                tlDot.Visible = TargetLineSettings.Dot
            else
                tlLine.Visible = false
                tlDot.Visible = false
            end
        else
            tlLine.Visible = false
            tlDot.Visible = false
        end
    end

    local char = LocalPlayer.Character
    local root = char and char:FindFirstChild("HumanoidRootPart")
    cachedRootPos = root and root.Position or nil

    UpdateCrosshair()
    UpdateBacktrack()
end)

local MovementGroup = Tabs.Movement:AddLeftGroupbox('Movement')
local MoveSettings  = { Speed = false, SpeedValue = 50, Burst = true, BurstOn = 1, BurstOff = 1 }
local speedPhaseStart = tick()

MovementGroup:AddToggle('SpeedToggle', { Text = 'Enable Speedhack', Default = false, Callback = function(v)
    MoveSettings.Speed = v
    speedPhaseStart = tick() -- цикл всегда начинается с "быстро"
end }):AddKeyPicker('SpeedKey', { Default = 'None', SyncToggleState = true, Mode = 'Toggle', Text = 'Speedhack', NoUI = false })
MovementGroup:AddSlider('SpeedValueSlider', { Text = 'Speed Value', Default = 50, Min = 16, Max = 300, Rounding = 0, Callback = function(v) MoveSettings.SpeedValue = v end })
MovementGroup:AddToggle('SpeedBurstToggle', { Text = 'Burst Mode (pulse)', Default = true, Callback = function(v)
    MoveSettings.Burst = v
    speedPhaseStart = tick()
end })
MovementGroup:AddSlider('SpeedBurstOn', { Text = 'Fast Time (s)', Default = 1, Min = 0.1, Max = 5, Rounding = 1, Callback = function(v) MoveSettings.BurstOn = v end })
MovementGroup:AddSlider('SpeedBurstOff', { Text = 'Pause Time (s)', Default = 1, Min = 0.1, Max = 5, Rounding = 1, Callback = function(v) MoveSettings.BurstOff = v end })

RunService.Heartbeat:Connect(function()
    if not MoveSettings.Speed then return end
    local char = LocalPlayer.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    local root = char and char:FindFirstChild("HumanoidRootPart")
    if not hum or not root or hum.Health <= 0 or hum.SeatPart then return end

    -- импульсный режим: первые BurstOn секунд быстро, следующие BurstOff секунд обычная скорость
    if MoveSettings.Burst then
        local cycle = MoveSettings.BurstOn + MoveSettings.BurstOff
        local t = (tick() - speedPhaseStart) % cycle
        if t >= MoveSettings.BurstOn then return end
    end

    local dir = hum.MoveDirection
    if dir.Magnitude < 0.1 then return end
    local vel = root.AssemblyLinearVelocity
    root.AssemblyLinearVelocity = Vector3.new(dir.X * MoveSettings.SpeedValue, vel.Y, dir.Z * MoveSettings.SpeedValue)
end)

local WorldTab = Tabs.World:AddLeftGroupbox('Lighting Settings')

local LightingO = NewLightOverride(true)
LightingO.values = {
    Ambient = Lighting.Ambient,
    OutdoorAmbient = Lighting.OutdoorAmbient,
    Brightness = Lighting.Brightness,
    ColorShift_Bottom = Lighting.ColorShift_Bottom,
    ColorShift_Top = Lighting.ColorShift_Top,
    GlobalShadows = Lighting.GlobalShadows,
    FogColor = Lighting.FogColor,
    FogEnd = Lighting.FogEnd,
    FogStart = Lighting.FogStart,
    ClockTime = Lighting.ClockTime,
}
local LV = LightingO.values

WorldTab:AddToggle('LightingChangerToggle', { Text = 'Lighting changer', Default = false, Callback = function(v) LightingO:Set(v) end })
WorldTab:AddLabel('Ambient'):AddColorPicker('LightingAmbient', { Default = LV.Ambient, Callback = function(v) LV.Ambient = v end })
WorldTab:AddLabel('Outdoor Ambient'):AddColorPicker('LightingOutdoor', { Default = LV.OutdoorAmbient, Callback = function(v) LV.OutdoorAmbient = v end })
WorldTab:AddSlider('LightingBrightness', { Text = 'Brightness', Default = math.clamp(LV.Brightness, -5, 15), Min = -5, Max = 15, Rounding = 2, Callback = function(v) LV.Brightness = v end })
WorldTab:AddLabel('ColorShift Bottom'):AddColorPicker('LightingCSB', { Default = LV.ColorShift_Bottom, Callback = function(v) LV.ColorShift_Bottom = v end })
WorldTab:AddLabel('ColorShift Top'):AddColorPicker('LightingCST', { Default = LV.ColorShift_Top, Callback = function(v) LV.ColorShift_Top = v end })
WorldTab:AddToggle('LightingShadows', { Text = 'Global Shadows', Default = LV.GlobalShadows, Callback = function(v) LV.GlobalShadows = v end })
WorldTab:AddLabel('Fog Color'):AddColorPicker('LightingFogColor', { Default = LV.FogColor, Callback = function(v) LV.FogColor = v end })
WorldTab:AddSlider('LightingFogEnd', { Text = 'Fog End', Default = math.clamp(LV.FogEnd, 0, 100000), Min = 0, Max = 100000, Rounding = 0, Callback = function(v) LV.FogEnd = v end })
WorldTab:AddSlider('LightingFogStart', { Text = 'Fog Start', Default = math.clamp(LV.FogStart, 0, 100000), Min = 0, Max = 100000, Rounding = 0, Callback = function(v) LV.FogStart = v end })
WorldTab:AddSlider('LightingClockTime', { Text = 'Clock Time', Default = math.clamp(LV.ClockTime, 0, 24), Min = 0, Max = 24, Rounding = 1, Callback = function(v) LV.ClockTime = v end })

local WorldTab2 = Tabs.World:AddRightGroupbox('Atmosphere & Bloom')

local atmoCreated = false
local AtmoO = NewOverride(function(create)
    local a = Lighting:FindFirstChildOfClass("Atmosphere")
    if not a and create then
        a = Instance.new("Atmosphere")
        a.Parent = Lighting
        atmoCreated = true
    end
    return a
end, function()
    if atmoCreated then
        local a = Lighting:FindFirstChildOfClass("Atmosphere")
        if a then a:Destroy() end
        atmoCreated = false
    end
end)
AtmoO.values = { Density = 0.28, Offset = 1, Color = Color3.new(1,1,1), Decay = Color3.fromRGB(204,204,204), Glare = 1, Haze = 1 }
local AV = AtmoO.values

WorldTab2:AddToggle('AtmosphereChangerToggle', { Text = 'Atmosphere changer', Default = false, Callback = function(v) AtmoO:Set(v) end })
WorldTab2:AddSlider('AtmosphereDensity', { Text = 'Density', Default = 0.28, Min = 0, Max = 1, Rounding = 2, Callback = function(v) AV.Density = v end })
WorldTab2:AddSlider('AtmosphereOffset', { Text = 'Offset', Default = 1, Min = 0, Max = 1, Rounding = 2, Callback = function(v) AV.Offset = v end })
WorldTab2:AddLabel('Atmosphere Color'):AddColorPicker('AtmosphereColor', { Default = AV.Color, Callback = function(v) AV.Color = v end })
WorldTab2:AddLabel('Atmosphere Decay'):AddColorPicker('AtmosphereDecay', { Default = AV.Decay, Callback = function(v) AV.Decay = v end })
WorldTab2:AddSlider('AtmosphereGlare', { Text = 'Glare', Default = 1, Min = 0, Max = 20, Rounding = 1, Callback = function(v) AV.Glare = v end })
WorldTab2:AddSlider('AtmosphereHaze', { Text = 'Haze', Default = 1, Min = 0, Max = 20, Rounding = 1, Callback = function(v) AV.Haze = v end })

local bloomCreated = false
local BloomO = NewOverride(function(create)
    local b = Lighting:FindFirstChildOfClass("BloomEffect")
    if not b and create then
        b = Instance.new("BloomEffect")
        b.Parent = Lighting
        bloomCreated = true
    end
    return b
end, function()
    if bloomCreated then
        local b = Lighting:FindFirstChildOfClass("BloomEffect")
        if b then b:Destroy() end
        bloomCreated = false
    end
end)
BloomO.values = { Enabled = true, Intensity = 1, Size = 56, Threshold = 2 }
local BV = BloomO.values

WorldTab2:AddToggle('BloomChangerToggle', { Text = 'Bloom changer', Default = false, Callback = function(v) BloomO:Set(v) end })
WorldTab2:AddToggle('BloomEnabled', { Text = 'Bloom Enabled', Default = true, Callback = function(v) BV.Enabled = v end })
WorldTab2:AddSlider('BloomIntensity', { Text = 'Intensity', Default = 1, Min = 0, Max = 5, Rounding = 2, Callback = function(v) BV.Intensity = v end })
WorldTab2:AddSlider('BloomSize', { Text = 'Size', Default = 56, Min = 0, Max = 80, Rounding = 0, Callback = function(v) BV.Size = v end })
WorldTab2:AddSlider('BloomThreshold', { Text = 'Threshold', Default = 2, Min = 0, Max = 10, Rounding = 1, Callback = function(v) BV.Threshold = v end })

local MenuGroup = Tabs['UI Settings']:AddLeftGroupbox('Menu')
MenuGroup:AddButton('Unload', function()
    -- флаги: после Unload ни хуки, ни циклы не должны работать со старым состоянием
    BoxSettings.enabled = false
    WorldSettings.Bags, WorldSettings.Cars = false, false
    SilentSettings.Enabled = false
    MagicSettings.Enabled = false
    closestTarget, magicPart, magicChar = nil, nil, nil
    AccSettings.NoSpread, AccSettings.NoRecoil = false, false
    AntiAimSettings.Enabled = false
    ClimbSettings.Enabled = false
    SlowFallSettings.Enabled = false
    MoveSettings.Speed = false
    FlySettings.Fly, FlySettings.Noclip = false, false
    DJSettings.Enabled = false
    NoZoomSettings.Enabled = false
    CrossSettings.Enabled = false
    BacktrackSettings.Enabled = false

    pcall(function() if tlLine then tlLine:Remove() end end)
    pcall(function() if tlDot then tlDot:Remove() end end)
    pcall(function() for _, o in ipairs(Overrides) do o:Set(false) end end)
    pcall(function() RunService:UnbindFromRenderStep("ChigurAntiAim") end)
    pcall(function() RunService:UnbindFromRenderStep("ChigurNoZoom") end)
    pcall(function() aaConn:Disconnect() end)
    pcall(RestoreAntiAim)
    pcall(RestoreGunFeel)
    pcall(RestoreNoclip)
    pcall(function() fov_changer = false; Camera.FieldOfView = old_fov end)
    pcall(function()
        for obj, was in pairs(particleBackup) do
            if obj.Parent then obj.Enabled = was end
        end
        particleBackup = {}
    end)
    pcall(function()
        if oldQuality then
            local q = oldQuality
            settings().Rendering.QualityLevel = q
            oldQuality = nil
        end
    end)
    pcall(function() UserInputService.MouseIconEnabled = true end)
    pcall(function() crossGui:Destroy() end)
    pcall(BacktrackCleanup)
    pcall(function() fovGui:Destroy() end)
    pcall(function() container:Destroy() end)
    pcall(function() for p in pairs(loaded_plrs) do destroy_esp(p) end end)
    Library:Unload()
end)
MenuGroup:AddLabel('Menu bind'):AddKeyPicker('MenuKeybind', { Default = 'RightShift', NoUI = true, Text = 'Menu keybind' })
Library.ToggleKeybind = Options.MenuKeybind

-- ===== Конфиги =====
local function cfgNotify(msg) pcall(function() Library:Notify(msg, 8) end) end

local CFG_ROOT   = 'ChigurHook'
local CFG_FOLDER = 'ChigurHook/AspectRatio'   -- прежняя папка, старые конфиги остаются доступны

local fsOk = type(writefile) == "function" and type(readfile) == "function"
    and type(isfile) == "function" and type(isfolder) == "function"
    and type(makefolder) == "function" and type(listfiles) == "function"

local function try(label, fn)
    local ok, err = pcall(fn)
    if not ok then cfgNotify(label .. ": " .. tostring(err)) end
    return ok
end

local CarFlyGroup = Tabs.Movement:AddRightGroupbox('Car Fly')
local CarFlySettings = { Enabled = false, Speed = 80, SafeSpeed = 40, Smooth = 8, LockRotation = true, Burst = false, BurstOn = 1, BurstOff = 1 }
local carFlyRoot = nil
local carVel = Vector3.zero
local carOwnerWarned = false
local carPhaseStart = tick()

local function SmoothAlpha(rate, dt)
    return 1 - math.exp(-rate * dt)
end

local function CarFlyStop()
    local root = carFlyRoot
    carFlyRoot = nil
    carVel = Vector3.zero
    carOwnerWarned = false
    if root and root.Parent then
        root.AssemblyLinearVelocity = Vector3.zero
        root.AssemblyAngularVelocity = Vector3.zero
    end
end

CarFlyGroup:AddToggle('CarFlyToggle', { Text = 'Enable Car Fly', Default = false, Callback = function(v)
    CarFlySettings.Enabled = v
    carPhaseStart = tick()
    if not v then CarFlyStop() end
end }):AddKeyPicker('CarFlyKey', { Default = 'None', SyncToggleState = true, Mode = 'Toggle', Text = 'Car Fly', NoUI = false })
CarFlyGroup:AddSlider('CarFlySpeed', { Text = 'Fly Speed', Default = 80, Min = 10, Max = 400, Rounding = 0, Callback = function(v) CarFlySettings.Speed = v end })
CarFlyGroup:AddSlider('CarFlySmooth', { Text = 'Smoothing (higher = snappier)', Default = 8, Min = 1, Max = 30, Rounding = 0, Callback = function(v) CarFlySettings.Smooth = v end })
CarFlyGroup:AddToggle('CarFlyLockRot', { Text = 'Lock Rotation', Default = true, Callback = function(v) CarFlySettings.LockRotation = v end })
CarFlyGroup:AddToggle('CarFlyBurst', { Text = 'Burst Mode (pulse)', Default = false, Callback = function(v)
    CarFlySettings.Burst = v
    carPhaseStart = tick()
end })
CarFlyGroup:AddSlider('CarFlySafeSpeed', { Text = 'Pause Speed (uncalibrated)', Default = 40, Min = 10, Max = 400, Rounding = 0, Callback = function(v) CarFlySettings.SafeSpeed = v end })
CarFlyGroup:AddSlider('CarFlyBurstOn', { Text = 'Fast Time (s)', Default = 1, Min = 0.1, Max = 5, Rounding = 1, Callback = function(v) CarFlySettings.BurstOn = v end })
CarFlyGroup:AddSlider('CarFlyBurstOff', { Text = 'Pause Time (s)', Default = 1, Min = 0.1, Max = 5, Rounding = 1, Callback = function(v) CarFlySettings.BurstOff = v end })
CarFlyGroup:AddButton('Print Car Info', function()
    local char = LocalPlayer.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    local seat = hum and hum.SeatPart
    if not seat then Library:Notify("Sit in a car first", 3) return end
    local root = seat.AssemblyRootPart
    local owner = "isnetworkowner unavailable"
    if root and type(isnetworkowner) == "function" then
        local ok, res = pcall(isnetworkowner, root)
        owner = ok and tostring(res) or "error"
    end
    print("[CarInfo] seat:", seat:GetFullName(), seat.ClassName)
    print("[CarInfo] root:", root and root:GetFullName() or "nil", "mass:", root and root.AssemblyMass or "nil")
    print("[CarInfo] network owner:", owner)
    Library:Notify("Car info printed to console", 3)
end)

RunService.Heartbeat:Connect(function(dt)
    if not CarFlySettings.Enabled then return end
    local char = LocalPlayer.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    local seat = hum and hum.Health > 0 and hum.SeatPart or nil
    local root = seat and seat.AssemblyRootPart
    if not root then
        if carFlyRoot then CarFlyStop() end
        return
    end
    if root ~= carFlyRoot then
        carFlyRoot = root
        carVel = Vector3.zero
        carOwnerWarned = false
    end

    if type(isnetworkowner) == "function" then
        local ok, owned = pcall(isnetworkowner, root)
        if ok and not owned then
            if not carOwnerWarned then
                carOwnerWarned = true
                Library:Notify("Car Fly: you are not the network owner of this car", 5)
            end
            return
        end
    end

    local speed = CarFlySettings.Speed
    if CarFlySettings.Burst then
        local cycle = CarFlySettings.BurstOn + CarFlySettings.BurstOff
        if (tick() - carPhaseStart) % cycle >= CarFlySettings.BurstOn then
            speed = CarFlySettings.SafeSpeed
        end
    end

    local dir = Vector3.zero
    if not UserInputService:GetFocusedTextBox() then
        local cf = Camera.CFrame
        if UserInputService:IsKeyDown(Enum.KeyCode.W) then dir = dir + cf.LookVector end
        if UserInputService:IsKeyDown(Enum.KeyCode.S) then dir = dir - cf.LookVector end
        if UserInputService:IsKeyDown(Enum.KeyCode.D) then dir = dir + cf.RightVector end
        if UserInputService:IsKeyDown(Enum.KeyCode.A) then dir = dir - cf.RightVector end
        if UserInputService:IsKeyDown(Enum.KeyCode.Space) then dir = dir + Vector3.yAxis end
        if UserInputService:IsKeyDown(Enum.KeyCode.LeftControl) then dir = dir - Vector3.yAxis end
    end

    local target = dir.Magnitude > 0 and dir.Unit * speed or Vector3.zero
    carVel = carVel:Lerp(target, SmoothAlpha(CarFlySettings.Smooth, dt))
    root.AssemblyLinearVelocity = carVel
    if CarFlySettings.LockRotation then root.AssemblyAngularVelocity = Vector3.zero end
end)



ThemeManager:SetLibrary(Library)
SaveManager:SetLibrary(Library)
SaveManager:IgnoreThemeSettings()
SaveManager:SetIgnoreIndexes({ 'MenuKeybind' })

if not fsOk then
    cfgNotify("Executor has no file functions (writefile/readfile/listfiles) - configs cannot be saved")
else
    -- папки создаём по одной, родитель раньше потомка
    for _, path in ipairs({
        CFG_ROOT,
        CFG_FOLDER, CFG_FOLDER .. '/themes', CFG_FOLDER .. '/settings',
        CFG_ROOT .. '/themes',
    }) do
        pcall(function() if not isfolder(path) then makefolder(path) end end)
    end

    -- запись/чтение конфига больше не роняет скрипт: причина показывается уведомлением
    local origSave, origLoad = SaveManager.Save, SaveManager.Load
    SaveManager.Save = function(self, name)
        local ok, res, err = pcall(origSave, self, name)
        if not ok then cfgNotify("Save failed: " .. tostring(res)); return false, tostring(res) end
        return res, err
    end
    SaveManager.Load = function(self, name)
        local ok, res, err = pcall(origLoad, self, name)
        if not ok then cfgNotify("Load failed: " .. tostring(res)); return false, tostring(res) end
        return res, err
    end

    try("ThemeManager folder", function() ThemeManager:SetFolder(CFG_ROOT) end)
    try("SaveManager folder",  function() SaveManager:SetFolder(CFG_FOLDER) end)
    try("Config section",      function() SaveManager:BuildConfigSection(Tabs['UI Settings']) end)
    try("Theme section",       function() ThemeManager:ApplyToTab(Tabs['UI Settings']) end)
    try("Autoload",            function() SaveManager:LoadAutoloadConfig() end)
end

Library:Notify("Chigur.Hook loaded!", 5)
