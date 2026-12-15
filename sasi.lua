local Library, ThemeManager, SaveManager = (function()
    local AtlantaLib, AtlantaThemes = loadstring(game:HttpGet("https://raw.githubusercontent.com/i77lhm/Libraries/refs/heads/main/Atlanta/Library.lua"))()
    local UIS = game:GetService("UserInputService")
    local genv = getgenv()
    local Toggles, Options = {}, {}
    genv.Toggles = Toggles
    genv.Options = Options

    local Lib = { Toggled = true, Toggles = Toggles, Options = Options, UnloadFns = {}, Signals = {} }
    Lib.AccentColor = (AtlantaThemes and AtlantaThemes.preset and AtlantaThemes.preset.accent) or Color3.fromRGB(96, 120, 190)

    local seenErrors = {}
    local TogglePolls = {}
    task.spawn(function()
        local last = 0
        while task.wait(0.2) and not Lib.Dead do
            local flags = AtlantaLib.flags
            if type(flags) == "table" then
                for id, rec in pairs(TogglePolls) do
                    local f = flags[id]
                    if type(f) == "boolean" and f ~= rec.obj.Value then
                        if not seenErrors["poll-sync"] then
                            seenErrors["poll-sync"] = true
                            pcall(function() Lib:Notify("Toggle sync fallback used: " .. tostring(id), 6) end)
                        end
                        rec.apply(f)
                    end
                end
            end
        end
    end)
    local function safe(fn, ...)
        if type(fn) ~= "function" then return end
        local ok, err = pcall(fn, ...)
        if not ok then
            warn("[Chigur] callback error: " .. tostring(err))
            local key = tostring(err)
            if not seenErrors[key] then
                seenErrors[key] = true
                pcall(function() Lib:Notify("Callback error: " .. key, 10) end)
            end
        end
    end

    function Lib:Notify(text, time)
        pcall(function() AtlantaLib:notification({ text = tostring(text), time = tonumber(time) or 5 }) end)
    end
    function Lib:OnUnload(fn)
        table.insert(self.UnloadFns, fn)
    end
    function Lib:GiveSignal(conn)
        table.insert(self.Signals, conn)
        return conn
    end
    function Lib:Unload()
        self.Dead = true
        for _, fn in ipairs(self.UnloadFns) do safe(fn) end
        for _, c in ipairs(self.Signals) do pcall(function() c:Disconnect() end) end
        pcall(function()
            for _, g in pairs(AtlantaLib.guis) do pcall(function() g:Destroy() end) end
            for _, c in pairs(AtlantaLib.connections) do pcall(function() c:Disconnect() end) end
        end)
    end

    table.insert(Lib.Signals, UIS.InputBegan:Connect(function(input, gp)
        if input.KeyCode == Enum.KeyCode.Insert then Lib.Toggled = not Lib.Toggled end
    end))

    local function parseKey(k)
        if k == nil or k == "None" or k == "none" then return nil end
        if k == "MB1" then return Enum.UserInputType.MouseButton1 end
        if k == "MB2" then return Enum.UserInputType.MouseButton2 end
        if k == "MB3" then return Enum.UserInputType.MouseButton3 end
        local ok, v = pcall(function() return Enum.KeyCode[k] end)
        if ok then return v end
        return nil
    end

    local function setFlag(id, ...)
        local setter = AtlantaLib.config_flags and AtlantaLib.config_flags[id]
        if setter then safe(setter, ...) end
    end

    local function addKeyPicker(el, parentObj, id, info)
        local mode = string.lower(info.Mode or "Toggle")
        local ko = { Type = "KeyPicker", Value = info.Default, Mode = info.Mode or "Toggle", State = (mode == "always"), _changed = {} }
        Options[id] = ko
        function ko:GetState() return self.State end
        function ko:SetValue(v) setFlag(id, v) end
        function ko:OnChanged(fn) table.insert(self._changed, fn) end
        if id == "MenuKeybind" then return ko end
        local ready = false
        local ok = pcall(function()
            el:keybind({
                name = info.Text or id,
                flag = id,
                key = parseKey(info.Default),
                mode = mode,
                callback = function(v)
                    if not ready then return end
                    if type(v) ~= "boolean" then return end
                    ko.State = v
                    if info.SyncToggleState and parentObj and parentObj.SetValue then
                        parentObj:SetValue(v)
                    end
                    if info.Callback then safe(info.Callback, v) end
                    for _, f in ipairs(ko._changed) do safe(f, v) end
                end,
            })
        end)
        ready = true
        if not ok then warn("[Chigur] keybind failed: " .. tostring(id)) end
        return ko
    end

    local function addColorPicker(el, id, info)
        local co = { Type = "ColorPicker", Value = info.Default or Color3.new(1, 1, 1), _changed = {} }
        Options[id] = co
        function co:SetValue(c) setFlag(id, c, 1) end
        function co:OnChanged(fn) table.insert(self._changed, fn) end
        local ready = false
        local ok = pcall(function()
            el:colorpicker({
                name = info.Title or id,
                flag = id,
                color = co.Value,
                alpha = 1,
                callback = function(c)
                    if not ready then return end
                    if typeof(c) ~= "Color3" then return end
                    co.Value = c
                    if info.Callback then safe(info.Callback, c) end
                    for _, f in ipairs(co._changed) do safe(f, c) end
                end,
            })
        end)
        ready = true
        if not ok then warn("[Chigur] colorpicker failed: " .. tostring(id)) end
        return co
    end

    local Groupbox = {}
    Groupbox.__index = Groupbox

    function Groupbox:AddLabel(text, wrap)
        local el
        pcall(function() el = self.section:label({ name = tostring(text) }) end)
        local obj = { Type = "Label", el = el }
        function obj:SetText(t) pcall(function() el.set(t) end) end
        function obj:AddColorPicker(id, info) return addColorPicker(el, id, info or {}) end
        function obj:AddKeyPicker(id, info) return addKeyPicker(el, nil, id, info or {}) end
        return obj
    end

    function Groupbox:AddToggle(id, info)
        local obj = { Type = "Toggle", Value = info.Default == true, _changed = {} }
        Toggles[id] = obj
        local ready = false
        local el
        local function apply(v)
            obj.Value = v
            if info.Callback then safe(info.Callback, v) end
            for _, f in ipairs(obj._changed) do safe(f, v) end
        end
        TogglePolls[id] = { obj = obj, apply = apply }
        local ok = pcall(function()
            el = self.section:toggle({
                name = info.Text or id,
                flag = id,
                default = obj.Value,
                callback = function(v)
                    if not ready then return end
                    if type(v) ~= "boolean" then
                        local raw = v
                        if type(raw) == "table" then
                            v = raw.Value
                            if type(v) ~= "boolean" then v = raw.value end
                            if type(v) ~= "boolean" then v = raw.Enabled end
                            if type(v) ~= "boolean" then v = raw.enabled end
                        end
                        if type(v) ~= "boolean" then v = not obj.Value end
                        if not seenErrors["toggle-arg"] then
                            seenErrors["toggle-arg"] = true
                            pcall(function() Lib:Notify("Toggle callback got " .. typeof(raw) .. " (coerced)", 8) end)
                        end
                    end
                    apply(v)
                end,
            })
        end)
        ready = true
        if not ok then warn("[Chigur] toggle failed: " .. tostring(id)) end
        obj.el = el
        function obj:SetValue(v)
            if self.Value == v then return end
            if el and el.set then safe(el.set, v) else setFlag(id, v) end
        end
        function obj:OnChanged(fn) table.insert(self._changed, fn) end
        function obj:AddKeyPicker(kid, kinfo) return addKeyPicker(el, obj, kid, kinfo or {}) end
        function obj:AddColorPicker(cid, cinfo) return addColorPicker(el, cid, cinfo or {}) end
        return obj
    end

    function Groupbox:AddSlider(id, info)
        local rounding = info.Rounding or 0
        local obj = { Type = "Slider", Value = info.Default or info.Min or 0, _changed = {} }
        Options[id] = obj
        local ready = false
        local el
        local ok = pcall(function()
            el = self.section:slider({
                name = info.Text or id,
                flag = id,
                min = info.Min or 0,
                max = info.Max or 100,
                default = obj.Value,
                interval = 10 ^ (-rounding),
                suffix = info.Suffix or "",
                callback = function(v)
                    if not ready then return end
                    if type(v) ~= "number" then return end
                    obj.Value = v
                    if info.Callback then safe(info.Callback, v) end
                    for _, f in ipairs(obj._changed) do safe(f, v) end
                end,
            })
        end)
        ready = true
        if not ok then warn("[Chigur] slider failed: " .. tostring(id)) end
        function obj:SetValue(v) setFlag(id, v) end
        function obj:OnChanged(fn) table.insert(self._changed, fn) end
        return obj
    end

    function Groupbox:AddDropdown(id, info)
        local obj = { Type = "Dropdown", Value = info.Default, Values = info.Values, _changed = {} }
        Options[id] = obj
        local ready = false
        local el
        local ok = pcall(function()
            el = self.section:dropdown({
                name = info.Text or id,
                flag = id,
                items = info.Values,
                default = info.Default,
                multi = info.Multi == true,
                callback = function(v)
                    if not ready then return end
                    obj.Value = v
                    if info.Callback then safe(info.Callback, v) end
                    for _, f in ipairs(obj._changed) do safe(f, v) end
                end,
            })
        end)
        ready = true
        if not ok then warn("[Chigur] dropdown failed: " .. tostring(id)) end
        function obj:SetValue(v) setFlag(id, v) end
        function obj:OnChanged(fn) table.insert(self._changed, fn) end
        return obj
    end

    function Groupbox:AddButton(a, b)
        local text, fn = a, b
        if type(a) == "table" then text, fn = a.Text, a.Func end
        pcall(function()
            self.section:button_holder({})
            self.section:button({ name = tostring(text), callback = function() safe(fn) end })
        end)
        return { Type = "Button" }
    end

    function Groupbox:AddInput(id, info)
        local obj = { Type = "Input", Value = info.Default or "", _changed = {} }
        Options[id] = obj
        if info.Text then pcall(function() self.section:label({ name = tostring(info.Text) }) end) end
        local ready = false
        local pending = 0
        local ok = pcall(function()
            self.section:textbox({
                flag = id,
                default = obj.Value,
                placeholder = info.Placeholder or "",
                callback = function(v)
                    if not ready then return end
                    if type(v) ~= "string" then return end
                    obj.Value = v
                    pending = pending + 1
                    local mine = pending
                    task.delay(0.5, function()
                        if mine ~= pending then return end
                        if info.Callback then safe(info.Callback, v) end
                        for _, f in ipairs(obj._changed) do safe(f, v) end
                    end)
                end,
            })
        end)
        ready = true
        if not ok then warn("[Chigur] textbox failed: " .. tostring(id)) end
        function obj:SetValue(v) setFlag(id, v) end
        function obj:OnChanged(fn) table.insert(self._changed, fn) end
        return obj
    end

    function Groupbox:AddDivider() end

    local Tab = {}
    Tab.__index = Tab
    local Titles = {
        Visuals = { "ESP", "View & HUD" }, Aim = { "Aim Assist", "Self & Anti-Aim" }, Weapon = { "Weapon Mods", "Shooting Feedback" },
        Movement = { "Movement", "Exploits" }, World = { "Lighting", "Atmosphere" }, Misc = { "Tools", "Extras" }, ["UI Settings"] = { "Menu", "Menu" },
    }
    local function header(g, title)
        pcall(function() g.section:label({ name = title }) end)
    end
    function Tab:AddLeftGroupbox(title)
        if self.lg then header(self.lg, title) end
        if not self.lg then
            local t = Titles[self.name] or {}
            self.lg = setmetatable({ section = self.left:section({ name = t[1] or title }) }, Groupbox)
        end
        return self.lg
    end
    function Tab:AddRightGroupbox(title)
        if self.rg then header(self.rg, title) end
        if not self.rg then
            local t = Titles[self.name] or {}
            self.rg = setmetatable({ section = self.right:section({ name = t[2] or title }) }, Groupbox)
        end
        return self.rg
    end

    local Window = {}
    Window.__index = Window
    function Window:AddTab(name)
        local t = self.win:tab({ name = name })
        local tab = setmetatable({ name = name, tab = t, left = t:column(), right = t:column() }, Tab)
        table.insert(self.tabs, tab)
        return tab
    end

    function Lib:CreateWindow(info)
        local win = AtlantaLib:window({ name = info.Title or "Chigur.Hook", size = UDim2.new(0, 750, 0, 782) })
        return setmetatable({ win = win, tabs = {} }, Window)
    end

    function Lib.Finish(window)
        pcall(function() window.tabs[1].tab.open_tab() end)
        pcall(function() AtlantaLib:config_list_update() end)
        pcall(function()
            for index, value in pairs(AtlantaThemes.preset) do
                pcall(function() AtlantaLib:update_theme(index, value) end)
            end
        end)
        task.wait()
        pcall(function() AtlantaLib.old_config = AtlantaLib:get_config() end)
    end

    local Stub = {}
    Stub.__index = function() return function() return true end end
    local TM = setmetatable({}, Stub)
    local SM = setmetatable({}, Stub)
    return Lib, TM, SM
end)()


local Players = game:GetService("Players")
local RealRunService = game:GetService("RunService")

local function Give(conn)
    if Library.GiveSignal then Library:GiveSignal(conn) end
    return conn
end

Library.Guard = function(name, fn)
    local told = false
    return function(...)
        local ok, err = pcall(fn, ...)
        if not ok and not told then
            told = true
            pcall(function() Library:Notify(name .. " error: " .. tostring(err), 12) end)
        end
    end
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
local TweenService = game:GetService("TweenService")
local Debris = game:GetService("Debris")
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
    Aim      = Window:AddTab('Aim'),
    Weapon   = Window:AddTab('Weapon'),
    Movement = Window:AddTab('Movement'),
    World    = Window:AddTab('World'),
    Misc     = Window:AddTab('Misc'),
    ['UI Settings'] = Window:AddTab('UI Settings'),
}

local function IsAlive(plr)
    local char = plr.Character
    if not char then return false end
    local hum = char:FindFirstChildOfClass("Humanoid")
    return hum and hum.Health > 0
end

do
    local TextService = game:GetService("TextService")
    local CoreGui = game:GetService("CoreGui")
    local HudGroup = Tabs.Misc:AddLeftGroupbox('HUD')

    local HUD = { Features = false, Keys = false, Scale = 1, TestUntil = 0 }

    local FEATURES = {
        { 'Silent Aim',      'SAEnabled' },
        { 'Aimbot',          'AimbotEnabled' },
        { 'Anti-Aim',        'AAEnabled' },
        { 'Phase Noclip',    'PhaseToggle' },
        { 'Inventory ESP',   'InvEspToggle' },
        { 'Target HUD',      'TargetHudToggle' },
        { 'Hit Marker',      'HitMarkerToggle' },
        { 'Hit Sound',       'HitSoundToggle' },
        { 'Bunny Hop',       'BhopToggle' },
        { 'Anti-AFK',        'AntiAfkToggle' },
        { 'No Recoil',       'NoRecoilToggle' },
        { 'No Spread',       'NoSpreadToggle' },
        { 'Target Line',     'TLEnabled' },
        { 'Bullet Tracer',   'TracerEnabled' },
        { 'Player ESP',      'MasterEspToggle' },
        { 'Bags ESP',        'BagsEsp' },
        { 'Cars ESP',        'CarsEsp' },
        { 'Arrows',          'ArrowEnabled' },
        { 'Crosshair',       'CrosshairEnabled' },
        { 'Backtrack',       'BacktrackEnabled' },
        { 'Full Bright',     'FullBrightToggle' },
        { 'FOV Changer',     'FOVChangerToggle' },
        { 'No Aim Zoom',     'NoZoomToggle' },
        { 'Speedhack',       'SpeedToggle' },
        { 'Fly',             'FlyToggle' },
        { 'Noclip',          'NoclipToggle' },
        { 'Double Jump',     'DJToggle' },
        { 'Wall Climb',      'ClimbToggle' },
        { 'Slow Fall',       'SlowFallToggle' },
        { 'No Fall Damage',  'NFToggle' },
        { 'Car Fly',         'CarFlyToggle' },
        { 'Jitter Strafe',   'JitterToggle' },
        { 'Custom Model',    'CMEnabled' },
        { 'Low Graphics',    'LowGFXToggle' },
    }

    local function ToggleOn(id)
        local ok, res = pcall(function()
            local T = (getgenv and getgenv().Toggles) or Toggles
            local t = T and T[id]
            if not t and Library.Toggles then t = Library.Toggles[id] end
            return t ~= nil and t.Value == true
        end)
        return ok and res or false
    end

    local gui = Instance.new("ScreenGui")
    gui.Name = "ChigurHUD"
    gui.ResetOnSpawn = false
    gui.IgnoreGuiInset = true
    gui.DisplayOrder = 10000
    gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
    local attempts = {
        function() return CoreGui end,
        function() return gethui and gethui() end,
        function() return LocalPlayer:WaitForChild("PlayerGui") end,
    }
    for _, get in ipairs(attempts) do
        local okGet, target = pcall(get)
        if okGet and target then
            pcall(function() gui.Parent = target end)
            if gui.Parent then break end
        end
    end
    pcall(function() Library:OnUnload(function() gui:Destroy() end) end)
    Library.HudHost = gui.Parent and gui.Parent.Name or "none"

    local function accent()
        return Library.AccentColor or Color3.fromRGB(184, 64, 47)
    end

    local function dragging(panel, onDrop)
        local active, startPos, startMouse = false, nil, nil
        Give(panel.InputBegan:Connect(function(i)
            if i.UserInputType ~= Enum.UserInputType.MouseButton1 then return end
            if Library.Toggled == false then return end
            active, startPos, startMouse = true, panel.Position, i.Position
        end))
        Give(UserInputService.InputChanged:Connect(function(i)
            if not active or i.UserInputType ~= Enum.UserInputType.MouseMovement then return end
            local d = i.Position - startMouse
            panel.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y)
        end))
        Give(UserInputService.InputEnded:Connect(function(i)
            if i.UserInputType == Enum.UserInputType.MouseButton1 and active then
                active = false
                if onDrop then onDrop() end
            end
        end))
    end

    local ROW_H, ROW_GAP, ROW_TEXT = 18, 1, 13
    local ROW_FONT = Enum.Font.GothamMedium

    local list = Instance.new("Frame")
    list.Name = "ActiveFeatures"
    list.Active = true
    list.BackgroundTransparency = 1
    list.BorderSizePixel = 0
    list.AnchorPoint = Vector2.new(1, 0)
    list.Position = UDim2.new(1, -8, 0, 160)
    list.Size = UDim2.fromOffset(10, 10)
    list.Visible = false
    list.Parent = gui
    local listScale = Instance.new("UIScale")
    listScale.Parent = list

    local rightSide = true
    local rows = {}
    local names = {}

    local function textWidth(text)
        local okW, w = pcall(function()
            return TextService:GetTextSize(text, ROW_TEXT, ROW_FONT, Vector2.new(1000, 100)).X
        end)
        if okW and type(w) == "number" then return w end
        return #text * 7.5
    end

    local function layoutList()
        for _, r in ipairs(rows) do r:Destroy() end
        rows = {}
        local maxW = 0
        local widths = {}
        for i, name in ipairs(names) do
            widths[i] = math.ceil(textWidth(name)) + 14
            if widths[i] > maxW then maxW = widths[i] end
        end
        if maxW == 0 then maxW = 10 end
        list.Size = UDim2.fromOffset(maxW, math.max(1, #names * (ROW_H + ROW_GAP)))
        for i, name in ipairs(names) do
            local t = Instance.new("TextLabel")
            t.Name = "Row"
            t.BackgroundColor3 = Color3.fromRGB(40, 40, 40)
            t.BackgroundTransparency = 0.4
            t.BorderSizePixel = 0
            t.Font = ROW_FONT
            t.TextSize = ROW_TEXT
            t.TextColor3 = Color3.fromRGB(255, 255, 255)
            t.Text = name
            t.TextXAlignment = Enum.TextXAlignment.Center
            t.Size = UDim2.fromOffset(widths[i], ROW_H)
            t.Position = UDim2.fromOffset(rightSide and (maxW - widths[i]) or 0, (i - 1) * (ROW_H + ROW_GAP))
            t.Parent = list
            rows[#rows + 1] = t
        end
    end

    local function setSide(right)
        if right == rightSide then return end
        rightSide = right
        local ax = list.AbsolutePosition.X + (right and list.AbsoluteSize.X or 0)
        list.AnchorPoint = Vector2.new(right and 1 or 0, 0)
        list.Position = UDim2.fromOffset(ax, list.AbsolutePosition.Y)
        layoutList()
    end

    dragging(list, function()
        local cx = list.AbsolutePosition.X + list.AbsoluteSize.X / 2
        setSide(cx >= gui.AbsoluteSize.X / 2)
    end)

    local lastKey = nil
    local function refreshFeatures()
        local on = {}
        for _, f in ipairs(FEATURES) do
            if ToggleOn(f[2]) then on[#on + 1] = f[1] end
        end
        local k = table.concat(on, "|")
        if k == lastKey then return end
        lastKey = k
        names = on
        layoutList()
    end

    local keys = Instance.new("Frame")
    keys.Name = "Keystrokes"
    keys.Active = true
    keys.BackgroundTransparency = 1
    keys.BorderSizePixel = 0
    keys.Size = UDim2.fromOffset(98, 118)
    keys.Position = UDim2.new(0, 14, 1, -150)
    keys.Visible = false
    keys.Parent = gui
    local keysScale = Instance.new("UIScale")
    keysScale.Parent = keys
    dragging(keys)

    local U, GAP, WIDE_H = 30, 4, 24
    local KEYCAPS = {}
    local function cap(text, x, y, w, h, bind)
        local b = Instance.new("Frame")
        b.Position = UDim2.fromOffset(x, y)
        b.Size = UDim2.fromOffset(w, h)
        b.BackgroundColor3 = Color3.fromRGB(34, 28, 48)
        b.BackgroundTransparency = 0.3
        b.BorderSizePixel = 0
        b.Parent = keys
        local c = Instance.new("UICorner")
        c.CornerRadius = UDim.new(0, 6)
        c.Parent = b
        local t = Instance.new("TextLabel")
        t.BackgroundTransparency = 1
        t.Size = UDim2.new(1, 0, 1, 0)
        t.Font = Enum.Font.GothamMedium
        t.TextSize = 12
        t.TextColor3 = Color3.fromRGB(255, 255, 255)
        t.Text = text
        t.Parent = b
        KEYCAPS[#KEYCAPS + 1] = { frame = b, bind = bind }
    end
    local totalW = 3 * U + 2 * GAP
    local halfW = (totalW - GAP) / 2
    cap("W", U + GAP, 0, U, U, Enum.KeyCode.W)
    cap("A", 0, U + GAP, U, U, Enum.KeyCode.A)
    cap("S", U + GAP, U + GAP, U, U, Enum.KeyCode.S)
    cap("D", 2 * (U + GAP), U + GAP, U, U, Enum.KeyCode.D)
    cap("LMB", 0, 2 * (U + GAP), halfW, WIDE_H, Enum.UserInputType.MouseButton1)
    cap("RMB", halfW + GAP, 2 * (U + GAP), halfW, WIDE_H, Enum.UserInputType.MouseButton2)
    cap("SPACE", 0, 2 * (U + GAP) + WIDE_H + GAP, totalW, WIDE_H, Enum.KeyCode.Space)

    local function paintKey(k, down)
        if down then
            k.frame.BackgroundColor3 = accent()
            k.frame.BackgroundTransparency = 0.1
        else
            k.frame.BackgroundColor3 = Color3.fromRGB(34, 28, 48)
            k.frame.BackgroundTransparency = 0.3
        end
    end
    local function setKey(input, down)
        for _, k in ipairs(KEYCAPS) do
            if input.KeyCode == k.bind or input.UserInputType == k.bind then
                paintKey(k, down)
            end
        end
    end
    Give(UserInputService.InputBegan:Connect(function(i) setKey(i, true) end))
    Give(UserInputService.InputEnded:Connect(function(i) setKey(i, false) end))

    local acc = 0
    Give(RealRunService.Heartbeat:Connect(Library.Guard("HUD", function(dt)
        acc = acc + dt
        if acc < 0.15 then return end
        acc = 0
        local forced = os.clock() < HUD.TestUntil
        if HUD.Features and not forced then refreshFeatures() end
        list.Visible = forced or (HUD.Features and #names > 0)
        keys.Visible = forced or HUD.Keys
    end)))

    HudGroup:AddToggle('HudFeatures', { Text = 'Active Features list', Default = false, Callback = Library.Guard("HUD list", function(v)
        HUD.Features = v
        lastKey = nil
        if v then refreshFeatures() end
        list.Visible = v and #names > 0
    end) })
    HudGroup:AddToggle('HudKeys', { Text = 'Keystrokes', Default = false, Callback = Library.Guard("HUD keys", function(v)
        HUD.Keys = v
        keys.Visible = v
        if v then
            pcall(function()
                Library:Notify("HUD host: " .. tostring(Library.HudHost) .. " | screen " .. tostring(math.floor(gui.AbsoluteSize.X)) .. "x" .. tostring(math.floor(gui.AbsoluteSize.Y)), 6)
            end)
        end
    end) })
    HudGroup:AddSlider('HudScale', { Text = 'HUD Scale', Default = 1, Min = 0.6, Max = 1.6, Rounding = 2, Callback = function(v)
        HUD.Scale = v
        if type(v) == "number" and v >= 0.5 then
            listScale.Scale = v
            keysScale.Scale = v
        end
    end })
    HudGroup:AddLabel('Drag the panels while the menu is open', true)
end

do
    local PPS = game:GetService("ProximityPromptService")
    local FL = { On = false, Time = 1 }
    local saved = setmetatable({}, { __mode = "k" })
    local function isLoot(pp)
        return pp.Name == "RRLootPrompt" or pp:GetAttribute("RRLoot") ~= nil
    end
    local function instant(pp)
        if not FL.On or not pp:IsA("ProximityPrompt") or not isLoot(pp) then return end
        local rec = saved[pp]
        if not rec then
            local attr = pp:GetAttribute("RRHoldTime")
            if pp.HoldDuration <= 0 and (type(attr) ~= "number" or attr <= 0) then return end
            rec = { hold = pp.HoldDuration, attr = attr }
            saved[pp] = rec
        end
        if type(rec.attr) == "number" and rec.attr > 0 then
            pp:SetAttribute("RRHoldTime", math.min(rec.attr, FL.Time))
        end
        if rec.hold > 0 then
            local target = math.min(rec.hold, FL.Time)
            if pp.HoldDuration ~= target then pp.HoldDuration = target end
        end
    end
    local function sweep()
        local total, loot, patched = 0, 0, 0
        for _, d in ipairs(workspace:GetDescendants()) do
            if d:IsA("ProximityPrompt") then
                total = total + 1
                if isLoot(d) then loot = loot + 1 end
                instant(d)
                if saved[d] then patched = patched + 1 end
            end
        end
        return total, loot, patched
    end
    local function restoreAll()
        for pp, rec in pairs(saved) do
            saved[pp] = nil
            pcall(function()
                if rec.attr ~= nil then pp:SetAttribute("RRHoldTime", rec.attr) end
                pp.HoldDuration = rec.hold
            end)
        end
    end
    local G = Tabs.Misc:AddLeftGroupbox('Fast Loot')
    G:AddToggle('FastLootToggle', { Text = 'Fast Loot', Default = false, Callback = function(v)
        FL.On = v
        if v then
            local ok, total, loot, patched = pcall(sweep)
            Library:Notify(ok and ("Fast Loot ON: prompts " .. tostring(total) .. ", loot " .. tostring(loot) .. ", patched " .. tostring(patched)) or ("Fast Loot error: " .. tostring(total)), 6)
        else
            restoreAll()
        end
    end })
    G:AddSlider('FastLootTime', { Text = 'Loot Time (s)', Default = 1, Min = 0, Max = 2.25, Rounding = 2, Callback = function(v)
        FL.Time = v
        if FL.On then pcall(sweep) end
    end })
    Give(PPS.PromptShown:Connect(function(pp)
        if FL.On then instant(pp) end
    end))
    Give(PPS.PromptButtonHoldBegan:Connect(function(pp)
        if FL.On and FL.Time <= 0.01 and fireproximityprompt and isLoot(pp) then pcall(fireproximityprompt, pp) end
    end))
    Give(workspace.DescendantAdded:Connect(function(d)
        if FL.On and d:IsA("ProximityPrompt") then task.defer(instant, d) end
    end))
    pcall(function() Library:OnUnload(function() restoreAll() end) end)
end


do
    local OS = { On = false, normal = 0, sprint = 0, ours = 0, lastPress = 0, held = false }
    local VIM = game:GetService("VirtualInputManager")
    local G = Tabs.Movement:AddLeftGroupbox('Omni Sprint')
    G:AddToggle('OmniSprintToggle', { Text = 'Omni Sprint', Default = false, Callback = function(v)
        OS.On = v
        if not v and OS.held then
            OS.held = false
            pcall(function() VIM:SendKeyEvent(false, Enum.KeyCode.LeftShift, false, game) end)
        end
    end })
    local function bind(char)
        local hum = char:WaitForChild("Humanoid", 5)
        if not hum then return end
        if hum.WalkSpeed > 0 and not char:GetAttribute("RRSprint") then OS.normal = hum.WalkSpeed end
        Give(hum:GetPropertyChangedSignal("WalkSpeed"):Connect(function()
            local ws = hum.WalkSpeed
            if ws <= 0 or math.abs(ws - OS.ours) < 0.01 then return end
            if char:GetAttribute("RRSprint") then OS.sprint = ws else OS.normal = ws end
        end))
    end
    if LocalPlayer.Character then task.spawn(bind, LocalPlayer.Character) end
    Give(LocalPlayer.CharacterAdded:Connect(function(c) task.spawn(bind, c) end))
    local osTold = false
    local function osStep()
        if not OS.On then return end
        local char = LocalPlayer.Character
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        if not hum or hum.Health <= 0 or hum.SeatPart then return end
        if OS.normal <= 0 and hum.WalkSpeed > 0 and not char:GetAttribute("RRSprint") then OS.normal = hum.WalkSpeed end
        local airborne = hum.FloorMaterial == Enum.Material.Air
        local moving = hum.MoveDirection.Magnitude > 0.05
        if moving and not airborne and not char:GetAttribute("RRSprint") then
            local now = os.clock()
            if now - OS.lastPress > 0.6 then
                OS.lastPress = now
                OS.held = true
                pcall(function()
                    VIM:SendKeyEvent(false, Enum.KeyCode.LeftShift, false, game)
                    VIM:SendKeyEvent(true, Enum.KeyCode.LeftShift, false, game)
                end)
            end
        end
        if char:GetAttribute("RRSprint") and not airborne then return end
        if char:GetAttribute("RRState") and not airborne then return end
        local tg = getgenv().Toggles or Toggles
        if tg and tg.SpeedToggle and tg.SpeedToggle.Value then return end
        if hum.MoveDirection.Magnitude < 0.05 or OS.normal <= 0 then return end
        local mult = (OS.sprint > 0) and (OS.sprint / OS.normal) or 1.6
        local target = OS.normal * mult
        if math.abs(hum.WalkSpeed - target) > 0.05 then
            OS.ours = target
            hum.WalkSpeed = target
            if not osTold then
                osTold = true
                Library:Notify("Omni Sprint: speed " .. tostring(math.floor(target * 10) / 10) .. " (base " .. tostring(OS.normal) .. ")", 5)
            end
        end
    end
    local osGuarded = Library.Guard("Omni Sprint", osStep)
    Give(RealRunService.Stepped:Connect(osGuarded))
    Give(RealRunService.Heartbeat:Connect(osGuarded))
end

do
    local HttpService = game:GetService("HttpService")
    local DIR = "Chigur"
    local FILE = DIR .. "/rpc.json"
    local RPC = { enabled = false, name = "Chigur Hook", details = "Playing Roblox", state = "with Chigur.Hook", image = "logo.png", media = true }

    local function fs(fn, ...)
        if type(fn) ~= "function" then return false end
        return pcall(fn, ...)
    end
    local function ensureFolders()
        if isfolder and not isfolder(DIR) then fs(makefolder, DIR) end
        if isfolder and not isfolder(DIR .. "/images") then fs(makefolder, DIR .. "/images") end
    end
    local function save()
        ensureFolders()
        local okEnc, json = pcall(function() return HttpService:JSONEncode(RPC) end)
        if okEnc then fs(writefile, FILE, json) end
    end
    ensureFolders()
    local PY_SRC = [==[
import asyncio
import ctypes
import json
import os
import sys
import time
import urllib.request
import uuid

import subprocess


def ensure(module, package):
    try:
        __import__(module)
    except Exception:
        print("Installing", package, "...")
        subprocess.call([sys.executable, "-m", "pip", "install", "--user", package])


def stop_old_instances():
    if sys.platform != "win32":
        return
    cmd = (
        "Get-CimInstance Win32_Process | Where-Object { $_.CommandLine -like '*Chigur_RPC.py*' "
        "-and $_.ProcessId -ne %d -and $_.ProcessId -ne %d } | ForEach-Object { Stop-Process -Id $_.ProcessId -Force }"
    ) % (os.getpid(), os.getppid())
    try:
        subprocess.call(["powershell", "-NoProfile", "-Command", cmd], creationflags=0x08000000)
    except Exception:
        pass


stop_old_instances()
print("Updating pypresence...")
subprocess.call([sys.executable, "-m", "pip", "install", "--user", "--upgrade", "-q", "pypresence"])
ensure("pypresence", "pypresence")


def try_media_packages():
    try:
        from winrt.windows.media.control import GlobalSystemMediaTransportControlsSessionManager
        return
    except Exception:
        pass
    print("Installing media support (optional)...")
    subprocess.call(
        [
            sys.executable, "-m", "pip", "install", "--user", "--only-binary", ":all:", "-q",
            "winrt-runtime",
            "winrt-Windows.Foundation",
            "winrt-Windows.Foundation.Collections",
            "winrt-Windows.Storage.Streams",
            "winrt-Windows.Media.Control",
        ]
    )


try_media_packages()

from pypresence import Presence, ActivityType

CLIENT_ID = "1581598756615356418"
WORKSPACE_DIR = ""
UPLOAD_LOCAL_IMAGES = True
BUTTONS = [
    {"label": "Telegram", "url": "https://t.me/+0DvvhxNNNFsyZWUy"},
    {"label": "Discord", "url": "https://discord.gg/vshXN3Sjhg"},
]
REFRESH_SECONDS = 3

try:
    from winrt.windows.media.control import (
        GlobalSystemMediaTransportControlsSessionManager as MediaManager,
    )
except Exception:
    MediaManager = None

PLAYING = 4
BROWSERS = ("Chrome", "Edge", "Firefox", "Opera", "Brave", "VLC")
APP_NAMES = {
    "chrome": "Chrome",
    "msedge": "Edge",
    "firefox": "Firefox",
    "opera": "Opera",
    "brave": "Brave",
    "spotify": "Spotify",
    "vlc": "VLC",
    "yandexmusic": "Yandex Music",
    "applemusic": "Apple Music",
    "musicbee": "MusicBee",
}


def pretty_app(app_id):
    low = (app_id or "").lower()
    for key, name in APP_NAMES.items():
        if key in low:
            return name
    return (app_id or "").split(".")[0].replace("!", "") or "Player"


def find_config_dir():
    here = os.path.dirname(os.path.abspath(__file__))
    if os.path.basename(here) == "Chigur" and os.path.isfile(os.path.join(here, "rpc.json")):
        return here
    if WORKSPACE_DIR:
        return os.path.join(WORKSPACE_DIR, "Chigur")
    if len(sys.argv) > 1:
        return os.path.join(sys.argv[1], "Chigur")
    home = os.path.expanduser("~")
    roots = [
        os.path.join(home, "Desktop"),
        os.path.join(home, "Downloads"),
        os.path.join(home, "Documents"),
        os.environ.get("LOCALAPPDATA", ""),
        os.environ.get("APPDATA", ""),
        os.path.join(home, "OneDrive"),
    ]
    best = None
    best_time = 0
    for root in roots:
        if not root or not os.path.isdir(root):
            continue
        base_depth = root.rstrip(os.sep).count(os.sep)
        for cur, dirs, files in os.walk(root):
            if cur.count(os.sep) - base_depth >= 6:
                dirs[:] = []
                continue
            if os.path.basename(cur) == "Chigur" and "rpc.json" in files:
                t = os.path.getmtime(os.path.join(cur, "rpc.json"))
                if t > best_time:
                    best, best_time = cur, t
                dirs[:] = []
    return best


def load_json(path, default):
    try:
        with open(path, "r", encoding="utf-8") as f:
            return json.load(f)
    except Exception:
        return default


def save_json(path, data):
    try:
        with open(path, "w", encoding="utf-8") as f:
            json.dump(data, f)
    except Exception:
        pass


def upload_catbox(path):
    boundary = uuid.uuid4().hex
    with open(path, "rb") as f:
        payload = f.read()
    name = os.path.basename(path)
    body = (
        ("--%s\r\nContent-Disposition: form-data; name=\"reqtype\"\r\n\r\nfileupload\r\n" % boundary).encode()
        + ("--%s\r\nContent-Disposition: form-data; name=\"fileToUpload\"; filename=\"%s\"\r\nContent-Type: application/octet-stream\r\n\r\n" % (boundary, name)).encode()
        + payload
        + ("\r\n--%s--\r\n" % boundary).encode()
    )
    req = urllib.request.Request(
        "https://catbox.moe/user/api.php",
        data=body,
        headers={
            "Content-Type": "multipart/form-data; boundary=" + boundary,
            "User-Agent": "Mozilla/5.0 (Windows NT 10.0; Win64; x64) Chrome/120.0 Safari/537.36",
        },
    )
    with urllib.request.urlopen(req, timeout=30) as r:
        return r.read().decode().strip()


def find_logo(cfg_dir, image):
    folder = os.path.join(cfg_dir, "images")
    names = []
    if image:
        names.append(image)
    for ext in ("png", "jpg", "jpeg", "gif", "webp"):
        names.append("logo." + ext)
    for n in names:
        path = os.path.join(folder, n)
        if os.path.isfile(path):
            return path
    return None


def resolve_image(cfg_dir, image):
    image = (image or "").strip()
    if image.startswith("http://") or image.startswith("https://"):
        return image
    path = find_logo(cfg_dir, image)
    if not path:
        return "logo"
    if not UPLOAD_LOCAL_IMAGES:
        return "logo"
    cache_path = os.path.join(cfg_dir, "rpc_cache.json")
    cache = load_json(cache_path, {})
    key = os.path.basename(path)
    stamp = "%s:%s" % (os.path.getmtime(path), os.path.getsize(path))
    entry = cache.get(key)
    if entry and entry.get("stamp") == stamp:
        return entry["url"]
    try:
        url = upload_catbox(path)
    except Exception as e:
        print("Image upload failed:", repr(e))
        return "logo"
    if url.startswith("https://"):
        cache[key] = {"stamp": stamp, "url": url}
        save_json(cache_path, cache)
        print("Image uploaded:", url)
        return url
    print("Image upload rejected:", url)
    return "logo"


async def read_media():
    manager = await MediaManager.request_async()
    for session in manager.get_sessions():
        if session.get_playback_info().playback_status != PLAYING:
            continue
        props = await session.try_get_media_properties_async()
        title = (props.title or "").strip()
        if title:
            return {
                "title": title,
                "artist": (props.artist or "").strip(),
                "app": pretty_app(session.source_app_user_model_id),
            }
    return None


BROWSER_SUFFIXES = (
    " - Google Chrome", " - Microsoft Edge", " - Mozilla Firefox", " - Opera", " - Brave", " - Yandex",
)
VIDEO_SITES = ("YouTube", "Twitch", "Netflix", "Kinopoisk", "Rutube", "Vimeo")


def window_titles():
    user32 = ctypes.windll.user32
    kernel32 = ctypes.windll.kernel32
    out = []

    def exe_of(hwnd):
        pid = ctypes.c_ulong()
        user32.GetWindowThreadProcessId(hwnd, ctypes.byref(pid))
        h = kernel32.OpenProcess(0x1000, False, pid.value)
        if not h:
            return ""
        buf = ctypes.create_unicode_buffer(520)
        size = ctypes.c_ulong(520)
        kernel32.QueryFullProcessImageNameW(h, 0, buf, ctypes.byref(size))
        kernel32.CloseHandle(h)
        return os.path.basename(buf.value).lower()

    def cb(hwnd, _):
        if user32.IsWindowVisible(hwnd):
            n = user32.GetWindowTextLengthW(hwnd)
            if n:
                buf = ctypes.create_unicode_buffer(n + 1)
                user32.GetWindowTextW(hwnd, buf, n + 1)
                out.append((buf.value, exe_of(hwnd)))
        return True

    proto = ctypes.WINFUNCTYPE(ctypes.c_bool, ctypes.c_void_p, ctypes.c_void_p)
    user32.EnumWindows(proto(cb), 0)
    return out


def media_from_titles():
    for title, exe in window_titles():
        if exe == "spotify.exe" and " - " in title:
            artist, song = title.split(" - ", 1)
            return {"title": song.strip(), "artist": artist.strip(), "app": "Spotify"}
    for title, exe in window_titles():
        for suffix in BROWSER_SUFFIXES:
            if title.endswith(suffix):
                page = title[: -len(suffix)]
                for site in VIDEO_SITES:
                    if page.endswith(" - " + site) or page.startswith(site):
                        clean = page.replace(" - " + site, "").strip()
                        if clean and clean != site:
                            return {"title": clean, "artist": "", "app": site}
    return None


def get_media():
    if MediaManager is not None:
        try:
            found = asyncio.run(read_media())
            if found:
                return found
        except Exception:
            pass
    try:
        return media_from_titles()
    except Exception:
        return None


def has_console():
    return sys.stdin is not None and sys.stdin.isatty()


def write_status(cfg_dir, state):
    save_json(os.path.join(cfg_dir, "rpc_status.json"), {"alive": int(time.time()), "state": state})


def ask_folder():
    while True:
        raw = input("Chigur folder not found. Paste the full path of your executor workspace folder: ").strip().strip('"')
        if os.path.isdir(os.path.join(raw, "Chigur")):
            return os.path.join(raw, "Chigur")
        if os.path.basename(raw) == "Chigur" and os.path.isdir(raw):
            return raw
        print("No Chigur folder inside that path. Run the script in Roblox first, then try again.")


def build_kwargs(name, activity, details, state, image, started):
    kwargs = dict(name=name, activity_type=activity, start=started, buttons=BUTTONS)
    if details:
        kwargs["details"] = details
    if state:
        kwargs["state"] = state
    if image:
        kwargs["large_image"] = image
        kwargs["large_text"] = name
    return kwargs


NAME_OK = True


def push(rpc, kwargs):
    global NAME_OK
    try:
        rpc.update(**kwargs)
        NAME_OK = True
    except TypeError:
        NAME_OK = False
        print("This pypresence version does not support a custom name. Run: python -m pip install --user --upgrade pypresence")
        for k in ("name", "activity_type"):
            kwargs.pop(k, None)
        rpc.update(**kwargs)


def get_client_id():
    return CLIENT_ID


def self_test():
    get_client_id()
    print("Test mode: checking pypresence and Discord only")
    try:
        import pypresence
        print("pypresence version:", getattr(pypresence, "__version__", "unknown"))
    except Exception as e:
        print("pypresence import failed:", repr(e))
        return
    rpc = Presence(CLIENT_ID)
    rpc.connect()
    print("Connected to Discord")
    push(rpc, build_kwargs("Chigur Hook", ActivityType.PLAYING, "Test status", "It works", None, int(time.time() * 1000)))
    print("Status sent. Look at your Discord profile. Press Ctrl+C to stop.")
    while True:
        time.sleep(10)


def maybe_autostart(cfg_dir):
    flag = os.path.join(cfg_dir, "autostart_asked.txt")
    if os.path.isfile(flag) or sys.stdin is None or not sys.stdin.isatty():
        return
    answer = input("Start Chigur RPC automatically with Windows? (y/n): ").strip().lower()
    with open(flag, "w", encoding="utf-8") as f:
        f.write(answer)
    if answer != "y":
        return
    startup = os.path.join(os.environ.get("APPDATA", ""), "Microsoft", "Windows", "Start Menu", "Programs", "Startup")
    if not os.path.isdir(startup):
        print("Startup folder not found")
        return
    pyw = os.path.join(os.path.dirname(sys.executable), "pythonw.exe")
    runner = pyw if os.path.isfile(pyw) else sys.executable
    target = os.path.join(startup, "Chigur_RPC.bat")
    with open(target, "w", encoding="utf-8") as f:
        f.write('@echo off\r\nstart "" "%s" "%s"\r\n' % (runner, os.path.abspath(__file__)))
    print("Autostart added:", target)


def main():
    if "--test" in sys.argv:
        sys.argv.remove("--test")
        self_test()
        return
    get_client_id()
    if MediaManager is None:
        print("Media API unavailable, using window titles for music and video")
    print("Looking for the Chigur folder...")
    cfg_dir = None
    tries = 0
    while not cfg_dir:
        cfg_dir = find_config_dir()
        if cfg_dir:
            break
        tries += 1
        if tries >= 5 and has_console():
            cfg_dir = ask_folder()
            break
        time.sleep(5)
    print("Config folder:", cfg_dir)
    maybe_autostart(cfg_dir)
    cfg_path = os.path.join(cfg_dir, "rpc.json")

    rpc = None
    connected = False
    last = None
    started = int(time.time() * 1000)
    told_off = False

    run_state = "idle"
    while True:
        cfg = load_json(cfg_path, {})
        write_status(cfg_dir, run_state)
        if cfg.get("enabled"):
            told_off = False
            if not connected:
                try:
                    rpc = Presence(CLIENT_ID)
                    rpc.connect()
                    connected = True
                    run_state = "connected"
                    last = None
                    started = int(time.time() * 1000)
                    print("Connected to Discord")
                except Exception as e:
                    run_state = "discord error: " + str(e)[:80]
                    print("Cannot connect to Discord (is the desktop app open? is CLIENT_ID right?):", repr(e))
                    rpc = None
            if connected:
                media = get_media() if cfg.get("media", True) else None
                name = (cfg.get("name") or "Chigur Hook")[:128]
                if media:
                    video = media["app"] in BROWSERS + VIDEO_SITES and not media["artist"]
                    activity = ActivityType.WATCHING if video else ActivityType.LISTENING
                    details = media["title"][:128]
                    state = ("on " + media["app"]) if video else (media["artist"] or media["app"])[:128]
                else:
                    activity = ActivityType.PLAYING
                    details = (cfg.get("details") or "")[:128]
                    state = (cfg.get("state") or "")[:128]
                image = resolve_image(cfg_dir, cfg.get("image"))
                key = (name, activity, details, state, image)
                if key != last:
                    try:
                        push(rpc, build_kwargs(name, activity, details, state, image, started))
                        last = key
                        run_state = "connected" if NAME_OK else "connected, custom name not supported by pypresence"
                        print("Status:", name, "|", details, "|", state)
                        print("Image:", image)
                        print("Images folder:", os.path.join(cfg_dir, "images"), "->", os.listdir(os.path.join(cfg_dir, "images")) if os.path.isdir(os.path.join(cfg_dir, "images")) else "missing")
                    except Exception as e:
                        run_state = "update error: " + str(e)[:80]
                        print("Update failed:", repr(e))
                        connected = False
        else:
            if not told_off:
                told_off = True
                print("RPC is off in the menu. Turn on Discord RPC in Misc.")
            if connected:
                try:
                    rpc.clear()
                except Exception:
                    pass
                try:
                    rpc.close()
                except Exception:
                    pass
                connected = False
                rpc = None
            run_state = "idle"
        time.sleep(REFRESH_SECONDS)


if __name__ == "__main__":
    if sys.platform != "win32":
        print("Windows only.")
        sys.exit(1)
    try:
        main()
    except KeyboardInterrupt:
        pass
    except Exception as e:
        if "Client ID is Invalid" in repr(e):
            store = os.path.join(os.path.dirname(os.path.abspath(__file__)), "client_id.txt")
            if os.path.isfile(store):
                os.remove(store)
            print("Discord rejected this Application ID. Run the program again and paste the correct one.")
        else:
            print("Crashed:", repr(e))
        try:
            input("Press Enter to close")
        except Exception:
            pass
]==]
    local BAT_SRC = "@echo off\r\ncd /d \"%~dp0\"\r\npython Chigur_RPC.py\r\nif errorlevel 1 py Chigur_RPC.py\r\npause\r\n"
    fs(writefile, DIR .. "/Chigur_RPC.py", PY_SRC)
    fs(writefile, DIR .. "/Start_RPC.bat", BAT_SRC)
    if isfile and isfile(FILE) then
        local okRead, raw = pcall(readfile, FILE)
        if okRead then
            local okDec, data = pcall(function() return HttpService:JSONDecode(raw) end)
            if okDec and type(data) == "table" then
                for k in pairs(RPC) do
                    if data[k] ~= nil then RPC[k] = data[k] end
                end
            end
        end
    end
    if RPC.name == "Chigur.Hook" then RPC.name = "Chigur Hook" end
    RPC.enabled = false
    save()

    local function rpcStatus()
        if not (isfile and isfile(DIR .. "/rpc_status.json")) then return nil end
        local okR, raw = pcall(readfile, DIR .. "/rpc_status.json")
        if not okR then return nil end
        local okD, data = pcall(function() return HttpService:JSONDecode(raw) end)
        if okD and type(data) == "table" then return data end
        return nil
    end
    local function rpcAlive(d)
        return d ~= nil and type(d.alive) == "number" and math.abs(os.time() - d.alive) < 15
    end
    local function tryLaunch()
        local cmd = 'start "" "Chigur\\Start_RPC.bat"'
        local osAny: any = os
        if type(osAny) == "table" and type(osAny.execute) == "function" then
            if pcall(osAny.execute, cmd) then return true end
        end
        if type(io) == "table" and type(io.popen) == "function" then
            if pcall(io.popen, cmd) then return true end
        end
        return false
    end
    local function checkRpc()
        if rpcAlive(rpcStatus()) then
            Library:Notify("Chigur RPC: " .. tostring((rpcStatus() or {}).state), 6)
            return
        end
        local launched = tryLaunch()
        for _ = 1, 12 do
            task.wait(1)
            if not RPC.enabled then return end
            local st = rpcStatus()
            if rpcAlive(st) then
                Library:Notify("Chigur RPC: " .. tostring(st.state), 6)
                return
            end
        end
        if launched then
            Library:Notify("Chigur RPC: launch was sent but the program did not answer. Open workspace/Chigur/Start_RPC.bat", 10)
        else
            Library:Notify("Chigur RPC program is not running. Executor cannot start programs: open workspace/Chigur/Start_RPC.bat once and answer y to autostart.", 12)
        end
    end

    local G = Tabs.Misc:AddRightGroupbox('Discord RPC')
    G:AddToggle('RpcEnabled', { Text = 'Discord RPC', Default = false, Callback = function(v)
        RPC.enabled = v
        save()
        if v then task.spawn(checkRpc) end
    end })
    G:AddToggle('RpcMedia', { Text = 'Show music / video', Default = true, Callback = function(v)
        RPC.media = v
        save()
    end })
    G:AddInput('RpcName', { Text = 'Name', Default = RPC.name, Numeric = false, Finished = true, Placeholder = 'Chigur Hook', Callback = function(v)
        RPC.name = v
        save()
    end })
    G:AddLabel('Name the photo logo.png and put it into workspace/Chigur/images. Keep Chigur_RPC.py running.', true)
    pcall(function() Library:OnUnload(function() RPC.enabled = false; save() end) end)
end

do
    local CoreGui = game:GetService("CoreGui")
    local G = Tabs.Misc:AddRightGroupbox('Custom Image')
    local IMG = { On = false, Id = "", W = 200, H = 200, T = 0 }

    local gui = Instance.new("ScreenGui")
    gui.Name = "ChigurImage"
    gui.ResetOnSpawn = false
    gui.IgnoreGuiInset = true
    gui.DisplayOrder = 10001
    gui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
    local attempts = {
        function() return CoreGui end,
        function() return gethui and gethui() end,
        function() return LocalPlayer:WaitForChild("PlayerGui") end,
    }
    for _, get in ipairs(attempts) do
        local okGet, target = pcall(get)
        if okGet and target then
            pcall(function() gui.Parent = target end)
            if gui.Parent then break end
        end
    end
    pcall(function() Library:OnUnload(function() gui:Destroy() end) end)

    local img = Instance.new("ImageLabel")
    img.Name = "CustomImage"
    img.Active = true
    img.BackgroundTransparency = 1
    img.BorderSizePixel = 0
    img.ScaleType = Enum.ScaleType.Stretch
    img.Size = UDim2.fromOffset(IMG.W, IMG.H)
    img.Position = UDim2.new(0, 24, 0.5, -100)
    img.Visible = false
    img.BackgroundColor3 = Color3.fromRGB(30, 30, 30)
    img.BackgroundTransparency = 0.5
    img.Parent = gui
    local note = Instance.new("TextLabel")
    note.BackgroundTransparency = 1
    note.Size = UDim2.new(1, 0, 1, 0)
    note.Font = Enum.Font.GothamMedium
    note.TextSize = 13
    note.TextColor3 = Color3.fromRGB(255, 255, 255)
    note.TextWrapped = true
    note.Text = "Loading image..."
    note.Parent = img
    local token = 0

    local function normalize(id)
        id = tostring(id or ""):gsub("%s", "")
        if id == "" then return "" end
        if id:match("^%d+$") then return "rbxassetid://" .. id end
        local digits = id:match("(%d+)")
        if id:find("rbxassetid") or id:find("roblox.com") then
            if digits then return "rbxassetid://" .. digits end
        end
        return id
    end
    local resolved = {}
    local function resolveDecal(url)
        if resolved[url] then return resolved[url] end
        local okG, objs = pcall(function() return game:GetObjects(url) end)
        if okG and type(objs) == "table" then
            for _, o in ipairs(objs) do
                local tex
                pcall(function()
                    if o:IsA("Decal") or o:IsA("Texture") then tex = o.Texture
                    elseif o:IsA("ImageLabel") or o:IsA("ImageButton") then tex = o.Image
                    else
                        local d = o:FindFirstChildWhichIsA("Decal", true) or o:FindFirstChildWhichIsA("Texture", true)
                        if d then tex = d.Texture end
                    end
                end)
                if type(tex) == "string" and tex ~= "" then
                    resolved[url] = tex
                    return tex
                end
            end
        end
        return url
    end
    local function apply()
        local rawUrl = normalize(IMG.Id)
        img.Image = resolved[rawUrl] or rawUrl
        if rawUrl ~= "" and not resolved[rawUrl] then
            local want = IMG.Id
            task.spawn(function()
                local final = resolveDecal(rawUrl)
                if want == IMG.Id and final ~= img.Image then img.Image = final end
            end)
        end
        img.Size = UDim2.fromOffset(IMG.W, IMG.H)
        img.ImageTransparency = IMG.T
        img.Visible = IMG.On
        token = token + 1
        local mine = token
        if IMG.Id == "" then
            note.Text = "Type a Decal ID"
            note.Visible = true
            img.BackgroundTransparency = 0.5
            return
        end
        note.Text = "Loading image..."
        note.Visible = true
        img.BackgroundTransparency = 0.5
        task.spawn(function()
            local t0 = os.clock()
            while mine == token and os.clock() - t0 < 6 do
                local okL, loaded = pcall(function() return img.IsLoaded end)
                if okL and loaded then
                    note.Visible = false
                    img.BackgroundTransparency = 1
                    return
                end
                task.wait(0.2)
            end
            if mine == token then
                note.Text = "Image failed. Check the ID and that the asset is public."
            end
        end)
    end

    local active, startPos, startMouse = false, nil, nil
    Give(img.InputBegan:Connect(function(i)
        if i.UserInputType ~= Enum.UserInputType.MouseButton1 then return end
        if Library.Toggled == false then return end
        active, startPos, startMouse = true, img.Position, i.Position
    end))
    Give(UserInputService.InputChanged:Connect(function(i)
        if not active or i.UserInputType ~= Enum.UserInputType.MouseMovement then return end
        local d = i.Position - startMouse
        img.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y)
    end))
    Give(UserInputService.InputEnded:Connect(function(i)
        if i.UserInputType == Enum.UserInputType.MouseButton1 then active = false end
    end))

    G:AddToggle('ImgEnabled', { Text = 'Show image', Default = false, Callback = function(v)
        IMG.On = v
        apply()
    end })
    G:AddInput('ImgId', { Text = 'Decal ID', Default = '', Numeric = false, Finished = false, Placeholder = '123456789', Callback = function(v)
        IMG.Id = v
        apply()
    end })
    G:AddSlider('ImgWidth', { Text = 'Width', Default = 200, Min = 20, Max = 1200, Rounding = 0, Callback = function(v)
        IMG.W = v
        apply()
    end })
    G:AddSlider('ImgHeight', { Text = 'Height', Default = 200, Min = 20, Max = 1200, Rounding = 0, Callback = function(v)
        IMG.H = v
        apply()
    end })
    G:AddSlider('ImgTransparency', { Text = 'Transparency', Default = 0, Min = 0, Max = 1, Rounding = 2, Callback = function(v)
        IMG.T = v
        apply()
    end })
    G:AddLabel('Drag the image while the menu is open', true)
end

do
    local AH = { On = false, Threshold = 50, busy = false }
    local function pocketSlot()
        local p = LocalPlayer:GetAttribute("RRPockets")
        if type(p) ~= "string" then return nil end
        local i = 0
        for item in (p .. ","):gmatch("([^,]*),") do
            i = i + 1
            if item:find("afak", 1, true) then return i end
        end
        return nil
    end
    local G = Tabs.Misc:AddLeftGroupbox('Auto Heal')
    G:AddToggle('AutoHealToggle', { Text = 'Auto Heal', Default = false, Callback = function(v) AH.On = v end })
    G:AddSlider('AutoHealHP', { Text = 'Heal Below HP %', Default = 50, Min = 10, Max = 90, Rounding = 0, Callback = function(v) AH.Threshold = v end })
    local acc = 0
    Give(RealRunService.Heartbeat:Connect(function(dt)
        if not AH.On or AH.busy then return end
        acc = acc + dt
        if acc < 0.25 then return end
        acc = 0
        local char = LocalPlayer.Character
        local hum = char and char:FindFirstChildOfClass("Humanoid")
        if not hum or hum.Health <= 0 or hum.SeatPart then return end
        if hum.Health / hum.MaxHealth * 100 >= AH.Threshold then return end
        local slot = pocketSlot()
        if not slot then return end
        AH.busy = true
        task.spawn(function()
            local keys = { Enum.KeyCode.Three, Enum.KeyCode.Four, Enum.KeyCode.Five, Enum.KeyCode.Six }
            local key = keys[slot]
            if key then
                local vim = game:GetService("VirtualInputManager")
                pcall(function() vim:SendKeyEvent(true, key, false, game) end)
                task.wait(0.08)
                pcall(function() vim:SendKeyEvent(false, key, false, game) end)
            end
            task.wait(6)
            AH.busy = false
        end)
    end))
end

local esp_table = {
    settings = {
        enemy = {
            main_settings = { dist_check = false, max_distance = 3000 },
            enabled = false, box = false, health_bar = false, name = false, health_text = false, distance = false, weapon = false,
            box_color = { Color3.new(1,1,1), Color3.new(1,1,1), 0 },
            health_bar_color = { Color3.fromRGB(0,255,90), Color3.fromRGB(255,40,40) },
            box_fill = false, box_fill_color = Color3.new(1,1,1), box_fill_transparency = 0.75,
            box_glow = false, box_glow_size = 2, bounding_box = 'Fast',
            name_color = { Color3.new(1,1,1), 0 },
            health_text_color = { Color3.new(1,1,1), 0 },
            distance_color = { Color3.new(1,1,1), 0 },
            weapon_color = { Color3.new(1,1,1), 0 },
            chams = false,
            team_colors = false,
            cop_color     = Color3.fromRGB(0, 170, 255),
            criminal_color = Color3.fromRGB(255, 70, 70),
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
local isCop
do
    local cache = setmetatable({}, { __mode = "k" })
    isCop = function(plr)
        if ManualCops[plr.Name] then return true end
        if plr:GetAttribute("RRRole") == "Police" then return true end
        local char = plr.Character
        if not char then return false end
        local c = cache[plr]
        local now = os.clock()
        if c and c.char == char and now - c.t < 1 then return c.v end
        local found = false
        for _, v in ipairs(char:GetDescendants()) do
            if v.Name == "RRUniform" then found = true break end
        end
        cache[plr] = { v = found, t = now, char = char }
        return found
    end
end

local TeamCheck = { Enabled = false, Mode = 'Party + Police' }
function TeamCheck.IsCriminal(plr)
    return plr:GetAttribute("RRRole") == "Criminal"
end
function TeamCheck.RoleColor(plr, st)
    if isCop(plr) then return st.cop_color end
    if TeamCheck.IsCriminal(plr) then return st.criminal_color end
    return st.neutral_color
end
function TeamCheck.IsTeammate(plr)
    if not TeamCheck.Enabled then return false end
    local mode = TeamCheck.Mode
    local okM, myRole = pcall(function() return LocalPlayer:GetAttribute("RRRole") end)
    local theirRole = plr:GetAttribute("RRRole")
    if mode == 'Party' or mode == 'Party + Police' then
        local myParty = LocalPlayer:GetAttribute("RRParty")
        if myParty ~= nil and myParty ~= "" and plr:GetAttribute("RRParty") == myParty then return true end
    end
    if mode == 'Police' or mode == 'Party + Police' then
        if okM and myRole == "Police" and theirRole == "Police" then return true end
    end
    if mode == 'Same Role' then
        if okM and myRole ~= nil and myRole == theirRole then return true end
    end
    return false
end

local ChamSettings = {
    Mode = 'Outline',
    FillColor = Color3.fromRGB(0, 255, 140),
    FillTransparency = 0.6,
    OutlineColor = Color3.fromRGB(0, 255, 140),
    OutlineTransparency = 0,
    NoHead = false,
    Wall = true,
}

local function GetWeapon(plr)
    local char = plr.Character
    local w = char and char:GetAttribute("Weapon")
    if w == nil then w = plr:GetAttribute("Weapon") end
    return w ~= nil and tostring(w) or nil
end

local WeaponIcon = { Enabled = false, Size = 24 }
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local WeaponIconSet
do
local cfgMod
local modelCache = {}
local state = setmetatable({}, { __mode = "k" })

local function famOf(n) return (n:lower():gsub("_m%d+$", "")) end

local function FindModel(id)
    local cached = modelCache[id]
    if cached ~= nil then return cached or nil end
    local weapons = ReplicatedStorage:FindFirstChild("RobRushWeapons")
    local models = weapons and weapons:FindFirstChild("Models")
    if not models then return nil end
    if cfgMod == nil then
        cfgMod = false
        local c = weapons:FindFirstChild("Config")
        if c then
            local ok, t = pcall(require, c)
            if ok and type(t) == "table" then cfgMod = t end
        end
    end
    local found
    local entry = cfgMod and cfgMod[id]
    if type(entry) == "table" and type(entry.model) == "string" then found = models:FindFirstChild(entry.model) end
    if not found then
        local lid = id:lower()
        for _, m in ipairs(models:GetChildren()) do
            if m.Name:lower() == lid then found = m break end
        end
    end
    if not found then
        local fam = famOf(id)
        for _, m in ipairs(models:GetChildren()) do
            if famOf(m.Name) == fam then found = m break end
        end
    end
    modelCache[id] = found or false
    return found
end

WeaponIconSet = function(vp, id)
    local st = state[vp]
    if not st then
        local cam = Instance.new("Camera")
        cam.FieldOfView = 30
        cam.Parent = vp
        vp.CurrentCamera = cam
        vp.Ambient = Color3.fromRGB(200, 200, 200)
        vp.LightColor = Color3.fromRGB(255, 255, 255)
        vp.LightDirection = Vector3.new(-1, -1, -1)
        st = { cam = cam, id = nil, ok = false }
        state[vp] = st
    end
    if st.id == id then return st.ok end
    st.id = id
    st.ok = false
    for _, c in ipairs(vp:GetChildren()) do
        if c ~= st.cam then c:Destroy() end
    end
    local src = FindModel(id)
    if not src then return false end
    local clone = src:Clone()
    for _, d in ipairs(clone:GetDescendants()) do
        if d:IsA("LuaSourceContainer") or d:IsA("Sound") then d:Destroy() end
    end
    clone.Parent = vp
    local cf, size
    if clone:IsA("Model") then
        clone:PivotTo(CFrame.new())
        cf, size = clone:GetBoundingBox()
    elseif clone:IsA("BasePart") then
        clone.CFrame = CFrame.new()
        cf, size = clone.CFrame, clone.Size
    else
        return false
    end
    local len = math.max(size.X, size.Y, size.Z)
    local tanV = math.tan(math.rad(st.cam.FieldOfView / 2))
    local dist = (len / 2) / (2 * tanV) * 1.15 + len / 2
    st.cam.CFrame = CFrame.lookAt(cf.Position + Vector3.new(dist, 0, 0), cf.Position)
    st.ok = true
    return true
end
end

local create_esp, destroy_esp

esp.is_body = function(name)
    return name == "Head" or name:find("Torso") ~= nil or name:find("Leg") ~= nil or name:find("Arm") ~= nil or name:find("Hand") ~= nil or name:find("Foot") ~= nil
end

esp.place_accurate = function(character, holder)
    local minV, maxV
    for _, part in ipairs(character:GetChildren()) do
        if part:IsA("BasePart") and esp.is_body(part.Name) then
            local cf, sz = part.CFrame, part.Size * 0.5
            local r, u, l = cf.RightVector, cf.UpVector, cf.LookVector
            local ex = Vector3.new(
                math.abs(r.X) * sz.X + math.abs(u.X) * sz.Y + math.abs(l.X) * sz.Z,
                math.abs(r.Y) * sz.X + math.abs(u.Y) * sz.Y + math.abs(l.Y) * sz.Z,
                math.abs(r.Z) * sz.X + math.abs(u.Z) * sz.Y + math.abs(l.Z) * sz.Z
            )
            local pos = cf.Position
            local lo, hi = pos - ex, pos + ex
            if minV then
                minV = Vector3.new(math.min(minV.X, lo.X), math.min(minV.Y, lo.Y), math.min(minV.Z, lo.Z))
                maxV = Vector3.new(math.max(maxV.X, hi.X), math.max(maxV.Y, hi.Y), math.max(maxV.Z, hi.Z))
            else
                minV, maxV = lo, hi
            end
        end
    end
    if not minV then return false end
    local minX, minY, maxX, maxY = math.huge, math.huge, -math.huge, -math.huge
    for xi = 0, 1 do
        for yi = 0, 1 do
            for zi = 0, 1 do
                local corner = Vector3.new(xi == 0 and minV.X or maxV.X, yi == 0 and minV.Y or maxV.Y, zi == 0 and minV.Z or maxV.Z)
                local sp = Camera:WorldToViewportPoint(corner)
                if sp.Z <= 0 then return false end
                if sp.X < minX then minX = sp.X end
                if sp.X > maxX then maxX = sp.X end
                if sp.Y < minY then minY = sp.Y end
                if sp.Y > maxY then maxY = sp.Y end
            end
        end
    end
    holder.Position = UDim2.fromOffset(minX - gui_inset.X, minY - gui_inset.Y)
    holder.Size = UDim2.fromOffset(maxX - minX, maxY - minY)
    return true
end

create_esp = function(plr_instance)
    loaded_plrs[plr_instance] = { obj = {}, connections = {} }
    local plr = loaded_plrs[plr_instance]
    local obj = plr.obj

    local main_holder = esp.create_obj("Frame", { Parent = container, ZIndex = 2, BorderSizePixel = 0, Size = UDim2.fromScale(0,0), Position = UDim2.fromScale(0,0), BackgroundTransparency = 1, Visible = false }, obj)
    local box_holder = esp.create_obj("Frame", { Parent = main_holder, ZIndex = -1, BorderSizePixel = 0, Size = UDim2.new(1,-2,1,-2), Position = UDim2.new(0,1,0,1), BackgroundTransparency = 1 }, obj)
    local main_box = esp.create_obj("UIStroke", { Parent = box_holder, ApplyStrokeMode = Enum.ApplyStrokeMode.Border, LineJoinMode = Enum.LineJoinMode.Miter, Color = Color3.new(1,1,1) }, obj)
    local box_fill = esp.create_obj("Frame", { Parent = main_holder, ZIndex = -2, BorderSizePixel = 0, Size = UDim2.new(1,0,1,0), BackgroundColor3 = Color3.new(1,1,1), BackgroundTransparency = 1, Visible = false }, obj)
    local box_outline_holder = esp.create_obj("Frame", { Parent = main_holder, ZIndex = -1, BorderSizePixel = 0, Size = UDim2.new(1,-4,1,-4), Position = UDim2.new(0,2,0,2), BackgroundTransparency = 1 }, obj)
    local outline_in = esp.create_obj("UIStroke", { Parent = box_outline_holder, ApplyStrokeMode = Enum.ApplyStrokeMode.Border, LineJoinMode = Enum.LineJoinMode.Miter, Color = Color3.new(0,0,0), Transparency = 0.15 }, obj)
    local outline_out = esp.create_obj("UIStroke", { Parent = main_holder, ApplyStrokeMode = Enum.ApplyStrokeMode.Border, LineJoinMode = Enum.LineJoinMode.Miter, Color = Color3.new(0,0,0), Transparency = 0.15 }, obj)
    local glow_particles = {}
    for i = 1, 12 do
        local pf = esp.create_obj("Frame", { Parent = main_holder, ZIndex = -3, BorderSizePixel = 0, Size = UDim2.fromOffset(3,3), AnchorPoint = Vector2.new(0.5,0.5), BackgroundColor3 = Color3.new(1,1,1), BackgroundTransparency = 1, Visible = false }, obj)
        esp.create_obj("UICorner", { Parent = pf, CornerRadius = UDim.new(1,0) }, obj)
        local ps = esp.create_obj("UIStroke", { Parent = pf, ApplyStrokeMode = Enum.ApplyStrokeMode.Border, Color = Color3.new(1,1,1), Thickness = 3, Transparency = 1 }, obj)
        glow_particles[i] = { f = pf, s = ps, u = math.random(), age = math.random(), rate = 0.35 + math.random() * 0.5, sway = math.random() * 6.28 }
    end
    local glowClock, glowShown = os.clock(), false

    local main_name = esp.create_obj("TextLabel", { Parent = main_holder, TextStrokeTransparency = 0, BorderSizePixel = 0, TextSize = 12, Font = Enum.Font.GothamBold, TextColor3 = Color3.new(1,1,1), BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5,0), Size = UDim2.new(0,10000,0,13), Text = plr_instance.Name, Position = UDim2.new(0.5,0,0,-17) }, obj)
    local main_distance = esp.create_obj("TextLabel", { Parent = main_holder, TextStrokeTransparency = 0, BorderSizePixel = 0, TextSize = 12, Font = Enum.Font.GothamBold, TextColor3 = Color3.new(1,1,1), BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5,0), Size = UDim2.new(0,10000,0,13), Text = "0m", Position = UDim2.new(0.5,0,1,1) }, obj)

    local main_weapon_icon = esp.create_obj("ViewportFrame", { Parent = main_holder, BackgroundTransparency = 1, BorderSizePixel = 0, AnchorPoint = Vector2.new(0.5,0), Size = UDim2.fromOffset(48, 24), Visible = false, Position = UDim2.new(0.5,0,1,1) }, obj)
    local main_weapon = esp.create_obj("TextLabel", { Parent = main_holder, TextStrokeTransparency = 0, BorderSizePixel = 0, TextSize = 12, Font = Enum.Font.GothamBold, TextColor3 = Color3.new(1,1,1), BackgroundTransparency = 1, AnchorPoint = Vector2.new(0.5,0), Size = UDim2.new(0,10000,0,13), Text = "", Visible = false, Position = UDim2.new(0.5,0,1,1) }, obj)

    local health_bar_holder  = esp.create_obj("Frame",     { Parent = main_holder, BackgroundColor3 = Color3.new(0,0,0), Size = UDim2.new(0,2,1,0), Position = UDim2.new(0,-6,0,0), BorderSizePixel = 0 }, obj)
    local main_health_bar    = esp.create_obj("Frame",     { Parent = health_bar_holder, ZIndex = 2, BorderSizePixel = 0, BackgroundColor3 = Color3.new(0,0,0), Size = UDim2.new(1,0,0,0) }, obj)
    local main_health_text   = esp.create_obj("TextLabel", { Parent = main_health_bar, TextStrokeTransparency = 0, BorderSizePixel = 0, TextSize = 12, TextXAlignment = Enum.TextXAlignment.Right, Font = Enum.Font.GothamBold, TextColor3 = Color3.new(1,1,1), BackgroundTransparency = 1, AnchorPoint = Vector2.new(1,0), Size = UDim2.new(50,0,0,6), Text = "100", Position = UDim2.new(-2,0,1,0) }, obj)
    local health_bar_thing   = esp.create_obj("Frame",     { Parent = health_bar_holder, BorderSizePixel = 0, BackgroundColor3 = Color3.new(1,1,1), AnchorPoint = Vector2.new(0,1), Size = UDim2.new(1,0,1,0), Position = UDim2.new(0,0,1,0) }, obj)
    local health_gradient = esp.create_obj("UIGradient", { Parent = health_bar_thing, Rotation = 90, Color = ColorSequence.new(Color3.fromRGB(0,255,90), Color3.fromRGB(255,40,40)) }, obj)
    local lastHealthTop, lastHealthBottom

    local chamHL = Instance.new("Highlight")
    chamHL.FillTransparency = 1
    chamHL.OutlineTransparency = 1
    chamHL.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
    chamHL.Adornee = plr_instance.Character
    chamHL.Parent = container
    table.insert(plr.obj, chamHL)

    local ghost = Instance.new("Model")
    ghost.Name = "ChigurGhost"
    table.insert(plr.obj, ghost)
    local ghostPairs, ghostChar, ghostBuilt, ghostCount = {}, nil, 0, 0
    local function isHeadAccessory(acc)
        local h = acc:FindFirstChild("Handle")
        if not h then return false end
        for _, a in ipairs(h:GetChildren()) do
            if a:IsA("Attachment") and (a.Name:find("Hat") or a.Name:find("Hair") or a.Name:find("Face")) then return true end
        end
        return false
    end
    local function buildGhost(char)
        ghost:ClearAllChildren()
        ghostPairs = {}
        local n = 0
        for _, d in ipairs(char:GetDescendants()) do
            if d:IsA("BasePart") then n = n + 1 end
            if d:IsA("BasePart") and d.Name ~= "HumanoidRootPart" and d.Name ~= "Head" and d.Transparency < 0.99 then
                local acc = d:FindFirstAncestorWhichIsA("Accessory")
                if not (acc and isHeadAccessory(acc)) and not d:FindFirstAncestorWhichIsA("Tool") then
                    local ok, c = pcall(function() return d:Clone() end)
                    if ok and c then
                        c:ClearAllChildren()
                        c.Anchored = true; c.CanCollide = false; c.CanQuery = false; c.CanTouch = false
                        c.Massless = true; c.CastShadow = false; c.Transparency = 0.99
                        c.Parent = ghost
                        ghostPairs[#ghostPairs + 1] = { d, c }
                    end
                end
            end
        end
        local head = char:FindFirstChild("Head")
        if head then
            local b = Instance.new("Part")
            b.Shape = Enum.PartType.Ball
            b.Size = Vector3.new(1.3, 1.3, 1.3)
            b.Anchored = true; b.CanCollide = false; b.CanQuery = false; b.CanTouch = false
            b.CastShadow = false; b.Transparency = 0.99
            b.Parent = ghost
            ghostPairs[#ghostPairs + 1] = { head, b }
        end
        ghostChar, ghostBuilt, ghostCount = char, os.clock(), n
    end
    local function updateGhost(char)
        local now = os.clock()
        if ghostChar ~= char then
            buildGhost(char)
        elseif now - ghostBuilt > 1.5 then
            local n = 0
            for _, d in ipairs(char:GetDescendants()) do if d:IsA("BasePart") then n = n + 1 end end
            if n ~= ghostCount then buildGhost(char) else ghostBuilt = now end
        end
        for _, pr in ipairs(ghostPairs) do
            if pr[1].Parent then pr[2].CFrame = pr[1].CFrame end
        end
    end
    plr.connections["ghost_adornee"] = chamHL:GetPropertyChangedSignal("Adornee"):Connect(function()
        ghost.Parent = (chamHL.Adornee == ghost) and workspace.CurrentCamera or nil
    end)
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

        if TeamCheck.IsTeammate(plr_instance) then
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
        local placed = false
        if s.bounding_box == 'Accurate' then
            local okP, resP = pcall(esp.place_accurate, character, main_holder)
            placed = okP and resP == true
        end
        if not placed then
            local height = math.abs(headPos.Y - rootPos.Y) * 1.2
            local width  = height / 2
            main_holder.Position = UDim2.fromOffset(headPos.X - width/2 - gui_inset.X, headPos.Y - gui_inset.Y)
            main_holder.Size = UDim2.fromOffset(width, height)
        end

        local boxColor = s.team_colors and TeamCheck.RoleColor(plr_instance, s) or s.box_color[1]
        main_box.Enabled = s.box
        main_box.Color = boxColor

        box_fill.Visible = s.box_fill
        if s.box_fill then
            box_fill.BackgroundColor3 = s.team_colors and boxColor or s.box_fill_color
            box_fill.BackgroundTransparency = s.box_fill_transparency
        end

        outline_in.Enabled = s.box
        outline_out.Enabled = s.box

        local glowOn = s.box and s.box_glow
        local nowC = os.clock()
        local dtG = math.min(nowC - glowClock, 0.1)
        glowClock = nowC
        if glowOn then
            glowShown = true
            local w, h = main_holder.Size.X.Offset, main_holder.Size.Y.Offset
            local per = 2 * (w + h)
            local reach = 6 + s.box_glow_size * 5
            for i = 1, #glow_particles do
                local gp = glow_particles[i]
                gp.age = gp.age + dtG * gp.rate
                if gp.age >= 1 then
                    gp.age = 0
                    gp.u = math.random()
                    gp.rate = 0.35 + math.random() * 0.5
                    gp.sway = math.random() * 6.28
                end
                local d = gp.u * per
                local x, y, nx, ny
                if d < w then x, y, nx, ny = d, 0, 0, -1
                elseif d < w + h then x, y, nx, ny = w, d - w, 1, 0
                elseif d < 2 * w + h then x, y, nx, ny = w - (d - w - h), h, 0, 1
                else x, y, nx, ny = 0, h - (d - 2 * w - h), -1, 0 end
                local out = gp.age * reach
                local sway = math.sin(gp.sway + gp.age * 5) * 4 * gp.age
                local alpha = math.sin(gp.age * math.pi)
                local tr = 1 - alpha * 0.95
                gp.f.Position = UDim2.fromOffset(x + nx * out - ny * sway, y + ny * out + nx * sway)
                gp.f.BackgroundColor3 = boxColor
                gp.f.BackgroundTransparency = tr
                gp.s.Color = boxColor
                gp.s.Transparency = math.min(1, tr + 0.55)
                gp.f.Visible = true
            end
        elseif glowShown then
            glowShown = false
            for i = 1, #glow_particles do glow_particles[i].f.Visible = false end
        end

        main_name.Visible = s.name
        main_name.TextColor3 = s.team_colors and TeamCheck.RoleColor(plr_instance, s) or s.name_color[1]

        main_distance.Text = math.floor(dist) .. "m"
        main_distance.Visible = s.distance
        local y = 1
        local weaponName = s.weapon and GetWeapon(plr_instance) or nil
        local hasIcon = (s.weapon and WeaponIcon.Enabled and weaponName) and WeaponIconSet(main_weapon_icon, weaponName) or false
        if hasIcon then
            main_weapon_icon.Size = UDim2.fromOffset(WeaponIcon.Size * 2, WeaponIcon.Size)
            main_weapon_icon.Position = UDim2.new(0.5, 0, 1, y)
            y = y + WeaponIcon.Size + 1
        end
        main_weapon_icon.Visible = hasIcon

        main_weapon.Visible = s.weapon
        if s.weapon then
            main_weapon.Text = weaponName or "-"
            main_weapon.TextColor3 = s.weapon_color[1]
            main_weapon.Position = UDim2.new(0.5, 0, 1, y)
            y = y + 13
        end

        main_distance.Position = UDim2.new(0.5, 0, 1, y)

        health_bar_holder.Visible = s.health_bar
        if s.health_bar_color[1] ~= lastHealthTop or s.health_bar_color[2] ~= lastHealthBottom then
            lastHealthTop, lastHealthBottom = s.health_bar_color[1], s.health_bar_color[2]
            health_gradient.Color = ColorSequence.new(lastHealthTop, lastHealthBottom)
        end
        main_health_text.Visible = s.health_text
        if humanoid then
            main_health_text.Text = tostring(math.floor(humanoid.Health))
            main_health_bar.Size = UDim2.fromScale(1, 1 - (humanoid.Health / humanoid.MaxHealth))
        end

        if s.chams then
            if ChamSettings.NoHead then
                local okG = pcall(updateGhost, character)
                chamHL.Adornee = okG and ghost or character
            else
                chamHL.Adornee = character
            end
            chamHL.DepthMode = ChamSettings.Wall and Enum.HighlightDepthMode.AlwaysOnTop or Enum.HighlightDepthMode.Occluded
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

local EspGroup    = Tabs.Visuals:AddLeftGroupbox('Player ESP')
local BoxSettings = esp_table.settings.enemy

EspGroup:AddToggle('MasterEspToggle',  { Text = 'Enable Player ESP',  Default = false, Callback = function(v) BoxSettings.enabled = v end })
EspGroup:AddSlider('MaxDistanceEsp', { Text = 'Max Distance (Studs)', Default = 3000, Min = 100, Max = 3000, Rounding = 0, Callback = function(v) BoxSettings.main_settings.max_distance = v; BoxSettings.main_settings.dist_check = true end })
EspGroup:AddToggle('TeamCheckEnabled', { Text = 'Team Check', Default = false, Callback = function(v) TeamCheck.Enabled = v end })
EspGroup:AddToggle('BoxesToggle',      { Text = 'Show Boxes',         Default = false, Callback = function(v) BoxSettings.box = v end })
EspGroup:AddToggle('NamesToggle',      { Text = 'Show Names',         Default = false, Callback = function(v) BoxSettings.name = v end })
EspGroup:AddToggle('DistanceToggle',   { Text = 'Show Distance',      Default = false, Callback = function(v) BoxSettings.distance = v end })
EspGroup:AddToggle('HealthToggle',     { Text = 'Show Health',        Default = false, Callback = function(v) BoxSettings.health_bar = v; BoxSettings.health_text = v end })
EspGroup:AddToggle('WeaponToggle',     { Text = 'Show Weapon',        Default = false, Callback = function(v) BoxSettings.weapon = v end })

EspGroup:AddToggle('ChamsToggle', { Text = 'Show Chams', Default = false, Callback = function(v) BoxSettings.chams = v end })
EspGroup:AddDropdown('ChamsMode', { Values = {'Fill','Outline','Both'}, Default = 'Outline', Text = 'Chams Mode', Callback = function(v) ChamSettings.Mode = v end })
EspGroup:AddLabel('Chams Fill Color'):AddColorPicker('ChamsFillColor', { Default = Color3.fromRGB(0,255,140), Callback = function(v) ChamSettings.FillColor = v end })
EspGroup:AddSlider('ChamsFillTransparency', { Text = 'Chams Fill Transparency', Default = 0.6, Min = 0, Max = 1, Rounding = 2, Callback = function(v) ChamSettings.FillTransparency = v end })
EspGroup:AddLabel('Chams Outline Color'):AddColorPicker('ChamsOutlineColor', { Default = Color3.fromRGB(0,255,140), Callback = function(v) ChamSettings.OutlineColor = v end })
EspGroup:AddSlider('ChamsOutlineTransparency', { Text = 'Chams Outline Transparency', Default = 0, Min = 0, Max = 1, Rounding = 2, Callback = function(v) ChamSettings.OutlineTransparency = v end })
EspGroup:AddToggle('ChamsWall', { Text = 'Chams Through Walls', Default = true, Callback = function(v) ChamSettings.Wall = v end })
EspGroup:AddToggle('ChamsNoHead', { Text = 'Chams: head as circle', Default = false, Callback = function(v) ChamSettings.NoHead = v end })

EspGroup:AddToggle('WeaponIconToggle', { Text = 'Show Weapon Icon',   Default = false, Callback = function(v) WeaponIcon.Enabled = v end })

EspGroup:AddLabel('Box Color')      :AddColorPicker('BoxColor',         { Default = Color3.fromRGB(255,255,255), Callback = function(v) BoxSettings.box_color[1] = v; BoxSettings.box_color[2] = v end })
EspGroup:AddDropdown('BoundingBoxMode', { Values = {'Fast','Accurate'}, Default = 'Fast', Text = 'Bounding Box', Callback = function(v) BoxSettings.bounding_box = v end })
EspGroup:AddToggle('BoxFillToggle', { Text = 'Box Fill', Default = false, Callback = function(v) BoxSettings.box_fill = v end })
EspGroup:AddLabel('Box Fill Color'):AddColorPicker('BoxFillColor', { Default = Color3.fromRGB(255,255,255), Callback = function(v) BoxSettings.box_fill_color = v end })
EspGroup:AddSlider('BoxFillTransparency', { Text = 'Box Fill Transparency', Default = 75, Min = 0, Max = 100, Rounding = 0, Callback = function(v) BoxSettings.box_fill_transparency = v / 100 end })
EspGroup:AddToggle('BoxGlowToggle', { Text = 'Box Glow', Default = false, Callback = function(v) BoxSettings.box_glow = v end })
EspGroup:AddSlider('BoxGlowSize', { Text = 'Box Glow Size', Default = 2, Min = 1, Max = 8, Rounding = 0, Callback = function(v) BoxSettings.box_glow_size = v end })
EspGroup:AddLabel('Health Bar Top'):AddColorPicker('HealthTopColor', { Default = Color3.fromRGB(0,255,90), Callback = function(v) BoxSettings.health_bar_color[1] = v end })
EspGroup:AddLabel('Health Bar Bottom'):AddColorPicker('HealthBottomColor', { Default = Color3.fromRGB(255,40,40), Callback = function(v) BoxSettings.health_bar_color[2] = v end })


do
local holderParent
pcall(function() holderParent = Window.win.esp_section.holder end)
if holderParent then
    local s = BoxSettings
    local root = Instance.new("Frame")
    root.Name = "ChigurEspPreview"
    root.Size = UDim2.new(1, 0, 0, 255)
    root.BackgroundColor3 = Color3.fromRGB(12, 12, 16)
    root.BackgroundTransparency = 0.15
    root.BorderSizePixel = 0
    root.ClipsDescendants = true
    root.Parent = holderParent

    local vp = Instance.new("ViewportFrame")
    vp.Size = UDim2.fromScale(1, 1)
    vp.BackgroundTransparency = 1
    vp.Ambient = Color3.fromRGB(170, 170, 170)
    vp.LightColor = Color3.new(1, 1, 1)
    vp.Parent = root
    local cam = Instance.new("Camera")
    cam.FieldOfView = 35
    cam.Parent = vp
    vp.CurrentCamera = cam

    local clone, center, angle = nil, Vector3.zero, math.pi
    local function rebuild()
        if clone then clone:Destroy() clone = nil end
        local char = LocalPlayer.Character
        if not char then return end
        pcall(function() char.Archivable = true end)
        local ok, c = pcall(function() return char:Clone() end)
        if not ok or not c then return end
        for _, d in ipairs(c:GetDescendants()) do
            if d:IsA("BaseScript") then d:Destroy() end
        end
        c.Parent = vp
        clone = c
        local okB, cf, size = pcall(function() return c:GetBoundingBox() end)
        if okB then
            center = cf.Position
            cam.CFrame = CFrame.lookAt(center + Vector3.new(0, size.Y * 0.1, size.Y * 2.1), center)
        end
    end

    local box = Instance.new("Frame")
    box.BackgroundTransparency = 1
    box.BorderSizePixel = 0
    box.Parent = root
    local fill = Instance.new("Frame")
    fill.Size = UDim2.fromScale(1, 1)
    fill.BorderSizePixel = 0
    fill.BackgroundTransparency = 1
    fill.ZIndex = 1
    fill.Parent = box
    local innerHolder = Instance.new("Frame")
    innerHolder.Size = UDim2.new(1, -2, 1, -2)
    innerHolder.Position = UDim2.fromOffset(1, 1)
    innerHolder.BackgroundTransparency = 1
    innerHolder.BorderSizePixel = 0
    innerHolder.ZIndex = 2
    innerHolder.Parent = box
    local innerStroke = Instance.new("UIStroke")
    innerStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
    innerStroke.LineJoinMode = Enum.LineJoinMode.Miter
    innerStroke.Parent = innerHolder
    local outlineIn = Instance.new("Frame")
    outlineIn.Size = UDim2.new(1, -4, 1, -4)
    outlineIn.Position = UDim2.fromOffset(2, 2)
    outlineIn.BackgroundTransparency = 1
    outlineIn.BorderSizePixel = 0
    outlineIn.ZIndex = 2
    outlineIn.Parent = box
    local outlineInStroke = Instance.new("UIStroke")
    outlineInStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
    outlineInStroke.LineJoinMode = Enum.LineJoinMode.Miter
    outlineInStroke.Color = Color3.new(0, 0, 0)
    outlineInStroke.Transparency = 0.15
    outlineInStroke.Parent = outlineIn
    local outlineOutStroke = Instance.new("UIStroke")
    outlineOutStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
    outlineOutStroke.LineJoinMode = Enum.LineJoinMode.Miter
    outlineOutStroke.Color = Color3.new(0, 0, 0)
    outlineOutStroke.Transparency = 0.15
    outlineOutStroke.Parent = box

    local particles = {}
    for i = 1, 12 do
        local pf = Instance.new("Frame")
        pf.Size = UDim2.fromOffset(3, 3)
        pf.AnchorPoint = Vector2.new(0.5, 0.5)
        pf.BorderSizePixel = 0
        pf.BackgroundTransparency = 1
        pf.Visible = false
        pf.ZIndex = 0
        pf.Parent = box
        local pc = Instance.new("UICorner")
        pc.CornerRadius = UDim.new(1, 0)
        pc.Parent = pf
        local ps = Instance.new("UIStroke")
        ps.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
        ps.Thickness = 3
        ps.Transparency = 1
        ps.Parent = pf
        particles[i] = { f = pf, s = ps, u = math.random(), age = math.random(), rate = 0.35 + math.random() * 0.5, sway = math.random() * 6.28 }
    end

    local function makeText(size, xAlign)
        local t = Instance.new("TextLabel")
        t.BackgroundTransparency = 1
        t.BorderSizePixel = 0
        t.Font = Enum.Font.GothamBold
        t.TextSize = size
        t.TextStrokeTransparency = 0
        t.TextColor3 = Color3.new(1, 1, 1)
        t.TextXAlignment = xAlign or Enum.TextXAlignment.Center
        t.ZIndex = 3
        t.Text = ""
        t.Parent = box
        return t
    end
    local nameL = makeText(12)
    nameL.AnchorPoint = Vector2.new(0.5, 0)
    nameL.Size = UDim2.new(0, 200, 0, 13)
    nameL.Position = UDim2.new(0.5, 0, 0, -17)
    local distL = makeText(12)
    distL.AnchorPoint = Vector2.new(0.5, 0)
    distL.Size = UDim2.new(0, 200, 0, 13)
    local weapL = makeText(12)
    weapL.AnchorPoint = Vector2.new(0.5, 0)
    weapL.Size = UDim2.new(0, 200, 0, 13)

    local hpHolder = Instance.new("Frame")
    hpHolder.BackgroundColor3 = Color3.new(0, 0, 0)
    hpHolder.BorderSizePixel = 0
    hpHolder.Size = UDim2.new(0, 2, 1, 0)
    hpHolder.Position = UDim2.new(0, -6, 0, 0)
    hpHolder.ZIndex = 3
    hpHolder.Parent = box
    local hpStroke = Instance.new("UIStroke")
    hpStroke.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
    hpStroke.Color = Color3.new(0, 0, 0)
    hpStroke.Parent = hpHolder
    local hpFill = Instance.new("Frame")
    hpFill.BorderSizePixel = 0
    hpFill.BackgroundColor3 = Color3.new(1, 1, 1)
    hpFill.AnchorPoint = Vector2.new(0, 1)
    hpFill.Size = UDim2.fromScale(1, 1)
    hpFill.Position = UDim2.fromScale(0, 1)
    hpFill.ZIndex = 4
    hpFill.Parent = hpHolder
    local hpGradient = Instance.new("UIGradient")
    hpGradient.Rotation = 90
    hpGradient.Parent = hpFill
    local hpText = makeText(10, Enum.TextXAlignment.Right)
    hpText.AnchorPoint = Vector2.new(1, 0)
    hpText.Size = UDim2.fromOffset(40, 12)
    hpText.Position = UDim2.new(0, -10, 0, 0)

    local note = Instance.new("TextLabel")
    note.BackgroundTransparency = 1
    note.Size = UDim2.new(1, 0, 0, 16)
    note.Position = UDim2.new(0, 0, 1, -18)
    note.Font = Enum.Font.GothamMedium
    note.TextSize = 11
    note.TextColor3 = Color3.fromRGB(150, 150, 170)
    note.Text = "Your character"
    note.ZIndex = 5
    note.Parent = root

    rebuild()
    Give(LocalPlayer.CharacterAdded:Connect(function()
        task.wait(1.5)
        rebuild()
    end))

    local last = os.clock()
    local lastTop, lastBottom
    Give(RealRunService.RenderStepped:Connect(function()
        local now = os.clock()
        local dt = math.min(now - last, 0.1)
        last = now
        if not Library.Toggled then return end

        if clone then
            angle = angle + dt * 0.7
            pcall(function() clone:PivotTo(CFrame.new(center) * CFrame.Angles(0, angle, 0)) end)
        end

        local size = root.AbsoluteSize
        local bh = size.Y * 0.74
        local bw = bh * 0.5
        box.Size = UDim2.fromOffset(bw, bh)
        box.Position = UDim2.fromOffset((size.X - bw) / 2, (size.Y - bh) / 2 + 2)

        local col = s.box_color[1]
        if s.team_colors then
            local okC, rc = pcall(TeamCheck.RoleColor, LocalPlayer, s)
            if okC and typeof(rc) == "Color3" then col = rc end
        end

        innerStroke.Enabled = s.box
        innerStroke.Color = col
        outlineInStroke.Enabled = s.box
        outlineOutStroke.Enabled = s.box

        fill.Visible = s.box_fill
        if s.box_fill then
            fill.BackgroundColor3 = s.team_colors and col or s.box_fill_color
            fill.BackgroundTransparency = s.box_fill_transparency
        end

        local glowOn = s.box and s.box_glow
        local per = 2 * (bw + bh)
        local reach = 6 + s.box_glow_size * 5
        for i = 1, #particles do
            local gp = particles[i]
            gp.f.Visible = glowOn
            if glowOn then
                gp.age = gp.age + dt * gp.rate
                if gp.age >= 1 then
                    gp.age = 0
                    gp.u = math.random()
                    gp.rate = 0.35 + math.random() * 0.5
                    gp.sway = math.random() * 6.28
                end
                local d = gp.u * per
                local x, y, nx, ny
                if d < bw then x, y, nx, ny = d, 0, 0, -1
                elseif d < bw + bh then x, y, nx, ny = bw, d - bw, 1, 0
                elseif d < 2 * bw + bh then x, y, nx, ny = bw - (d - bw - bh), bh, 0, 1
                else x, y, nx, ny = 0, bh - (d - 2 * bw - bh), -1, 0 end
                local out = gp.age * reach
                local sway = math.sin(gp.sway + gp.age * 5) * 4 * gp.age
                local alpha = math.sin(gp.age * math.pi)
                local tr = 1 - alpha * 0.95
                gp.f.Position = UDim2.fromOffset(x + nx * out - ny * sway, y + ny * out + nx * sway)
                gp.f.BackgroundColor3 = col
                gp.f.BackgroundTransparency = tr
                gp.s.Color = col
                gp.s.Transparency = math.min(1, tr + 0.55)
            end
        end

        nameL.Visible = s.name
        nameL.Text = LocalPlayer.Name
        nameL.TextColor3 = s.team_colors and col or s.name_color[1]

        local y = 1
        distL.Visible = s.distance
        distL.Text = "12m"
        local wname = GetWeapon(LocalPlayer)
        weapL.Visible = s.weapon
        weapL.Text = wname or "Weapon"
        weapL.TextColor3 = s.weapon_color[1]
        if s.weapon then
            weapL.Position = UDim2.new(0.5, 0, 1, y)
            y = y + 13
        end
        distL.Position = UDim2.new(0.5, 0, 1, y)

        hpHolder.Visible = s.health_bar
        hpText.Visible = s.health_text
        local hum = LocalPlayer.Character and LocalPlayer.Character:FindFirstChildOfClass("Humanoid")
        local ratio = hum and math.clamp(hum.Health / math.max(hum.MaxHealth, 1), 0, 1) or 1
        hpFill.Size = UDim2.fromScale(1, ratio)
        hpText.Text = tostring(math.floor(hum and hum.Health or 100))
        hpText.Position = UDim2.new(0, -10, 1 - ratio, 0)
        local top, bottom = s.health_bar_color[1], s.health_bar_color[2]
        if top ~= lastTop or bottom ~= lastBottom then
            lastTop, lastBottom = top, bottom
            hpGradient.Color = ColorSequence.new(top, bottom)
        end
    end))

    pcall(function() Library:OnUnload(function() root:Destroy() end) end)
end
end

local ArrowSettings = { Enabled=false, Radius=220, Size=16, OnlyOffscreen=true, MaxDistance=1500, Color=Color3.fromRGB(255,60,60), TeamColors=true, Outline=true, ShowDistance=false, Transparency=1, IgnoreCriminals=false }
local ArrowsCleanup
do
local arrowPool = {}

local function GetArrow(plr)
    local a = arrowPool[plr]
    if a then return a end
    a = {}
    a.out = Drawing.new("Triangle"); a.out.Filled = false; a.out.Thickness = 3; a.out.Color = Color3.new(0,0,0); a.out.Visible = false
    a.tri = Drawing.new("Triangle"); a.tri.Filled = true; a.tri.Thickness = 1; a.tri.Visible = false
    a.txt = Drawing.new("Text"); a.txt.Size = 13; a.txt.Center = true; a.txt.Outline = true; a.txt.Color = Color3.new(1,1,1); a.txt.Visible = false
    arrowPool[plr] = a
    return a
end

local function HideArrow(a)
    a.tri.Visible = false; a.out.Visible = false; a.txt.Visible = false
end

local function RemoveArrow(plr)
    local a = arrowPool[plr]
    if not a then return end
    pcall(function() a.tri:Remove() end)
    pcall(function() a.out:Remove() end)
    pcall(function() a.txt:Remove() end)
    arrowPool[plr] = nil
end

ArrowsCleanup = function()
    for plr in pairs(arrowPool) do RemoveArrow(plr) end
end

local function UpdateArrows()
    local s = ArrowSettings
    if not s.Enabled then
        for _, a in pairs(arrowPool) do HideArrow(a) end
        return
    end
    local vp = Camera.ViewportSize
    local center = Vector2.new(vp.X / 2, vp.Y / 2)
    local camCF = Camera.CFrame

    for plr in pairs(arrowPool) do
        if plr.Parent ~= Players then RemoveArrow(plr) end
    end

    for _, plr in ipairs(Players:GetPlayers()) do
        if plr == LocalPlayer then continue end
        local a = GetArrow(plr)
        local char = plr.Character
        local root = char and char:FindFirstChild("HumanoidRootPart")
        if not root or not IsAlive(plr) then HideArrow(a); continue end
        if TeamCheck.IsTeammate(plr) then HideArrow(a); continue end
        if s.IgnoreCriminals and TeamCheck.IsCriminal(plr) then HideArrow(a); continue end

        local dist = (camCF.Position - root.Position).Magnitude
        if dist > s.MaxDistance then HideArrow(a); continue end

        local sp, onScreen = Camera:WorldToViewportPoint(root.Position)
        if s.OnlyOffscreen and onScreen then HideArrow(a); continue end

        local rel = camCF:PointToObjectSpace(root.Position)
        local dir = Vector2.new(rel.X, -rel.Y)
        if dir.Magnitude < 1e-3 then dir = Vector2.new(0, 1) end
        dir = dir.Unit
        local perp = Vector2.new(-dir.Y, dir.X)

        local base = center + dir * s.Radius
        local size = s.Size
        local tip = base + dir * size
        local left = base - dir * (size * 0.4) + perp * (size * 0.7)
        local right = base - dir * (size * 0.4) - perp * (size * 0.7)

        local col = s.Color
        if s.TeamColors then
            col = TeamCheck.RoleColor(plr, BoxSettings)
        end

        a.tri.PointA, a.tri.PointB, a.tri.PointC = tip, left, right
        a.tri.Color = col
        a.tri.Transparency = s.Transparency
        a.tri.Visible = true

        a.out.PointA, a.out.PointB, a.out.PointC = tip, left, right
        a.out.Transparency = s.Transparency
        a.out.Visible = s.Outline

        if s.ShowDistance then
            a.txt.Text = tostring(math.floor(dist)) .. "m"
            a.txt.Position = base - dir * (size * 1.2) - Vector2.new(0, 6)
            a.txt.Visible = true
        else
            a.txt.Visible = false
        end
    end
end
RunService.RenderStepped:Connect(UpdateArrows)

local ArrowGroup = Tabs.Visuals:AddLeftGroupbox('Off-screen Arrows')
ArrowGroup:AddToggle('ArrowEnabled', { Text = 'Enable Arrows', Default = false, Callback = function(v) ArrowSettings.Enabled = v end })
ArrowGroup:AddLabel('Arrow Color'):AddColorPicker('ArrowColor', { Default = Color3.fromRGB(255,60,60), Callback = function(v) ArrowSettings.Color = v end })
ArrowGroup:AddToggle('ArrowIgnoreCriminals', { Text = 'Ignore Criminals', Default = false, Callback = function(v) ArrowSettings.IgnoreCriminals = v end })
end

local VisualsMisc = Tabs.Visuals:AddLeftGroupbox('World ESP')
local WorldSettings = { Bags = false, Cars = false, Color = Color3.fromRGB(255, 165, 0), MaxDist = 3000, Interval = 0 }

VisualsMisc:AddToggle('BagsEsp', { Text = 'Bags ESP', Default = false, Callback = function(v) WorldSettings.Bags = v end })
VisualsMisc:AddToggle('CarsEsp', { Text = 'Cars ESP', Default = false, Callback = function(v) WorldSettings.Cars = v end })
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

do
    local lastWorld = 0
    RunService.RenderStepped:Connect(function()
        local iv = WorldSettings.Interval
        if iv and iv > 0 then
            local now = os.clock()
            if now - lastWorld < iv then return end
            lastWorld = now
        end
        UpdateWorldESP()
    end)
end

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

local LightStack = { layers = {}, base = {}, hooked = {} }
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

-- Some Lighting properties (ClockTime, FogEnd, Ambient...) are continuously
-- driven by the game's own day/night or weather scripts, which overwrite them
-- again right after our RenderStepped pass — that's why toggles touching those
-- keys (Lighting changer) can look like they "do nothing" while Atmosphere/Bloom
-- (instances the game never touches) work fine. Hook the property directly so
-- any outside write gets corrected within the same tick instead of waiting for
-- our next RenderStepped pass.
local function hookLightKey(k)
    if LightStack.hooked[k] then return end
    LightStack.hooked[k] = true
    pcall(function()
        Lighting:GetPropertyChangedSignal(k):Connect(function()
            LightStack:Apply()
        end)
    end)
end

local function NewLightOverride(weak)
    local o: any = { enabled = false, values = {} }
    function o:Set(state)
        state = not not state
        if state == self.enabled then return end
        self.enabled = state
        if state then
            for k in pairs(self.values) do
                if LightStack.base[k] == nil then LightStack.base[k] = Lighting[k] end
                hookLightKey(k)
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

local OptimizeGroup = Tabs.Misc:AddRightGroupbox('Optimization')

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

local CrossGroup = Tabs.Weapon:AddRightGroupbox('Custom Crosshair')
local CrossSettings = {
    Enabled = false,
    Color = Color3.fromRGB(0, 255, 140),
    Length = 8,
    Thickness = 2,
    Gap = 4,
    Dot = false,
    Outline = true,
    HideCursor = false,
    Style = 'Cross',
    Spin = false,
    SpinSpeed = 180,
    Rainbow = false,
    RainbowSpeed = 0.5,
    Angle = 0,
    Last = os.clock(),
    Angles = { Cross = { 0, 90, 180, 270 } }
}

CrossSettings.Segments = function(style, gap, len)
    local out = {}
    local angles = CrossSettings.Angles[style]
    if angles then
        local d = gap + len / 2
        for i, deg in ipairs(angles) do
            local a = math.rad(deg)
            out[i] = { math.sin(a) * d, -math.cos(a) * d, len, deg }
        end
    end
    return out
end

CrossSettings.ColorAt = function(now, i, n)
    if CrossSettings.Rainbow then
        return Color3.fromHSV((now * CrossSettings.RainbowSpeed + (i - 1) / n) % 1, 1, 1)
    end
    return CrossSettings.Color
end

local crossGui = Instance.new("ScreenGui")
crossGui.Name = "ChigurCrosshair"
crossGui.IgnoreGuiInset = true
crossGui.ResetOnSpawn = false
crossGui.Enabled = false
crossGui.DisplayOrder = 2147483647
crossGui.ZIndexBehavior = Enum.ZIndexBehavior.Sibling
do
    local okH, hui = pcall(function() return gethui and gethui() end)
    crossGui.Parent = (okH and hui) or game:GetService("CoreGui")
end

local crossRoot = Instance.new("Frame")
crossRoot.BackgroundTransparency = 1
crossRoot.BorderSizePixel = 0
crossRoot.AnchorPoint = Vector2.new(0.5, 0.5)
crossRoot.Size = UDim2.fromOffset(0, 0)
crossRoot.Parent = crossGui

local function MakeCrossPart()
    local f = Instance.new("Frame")
    f.BorderSizePixel = 0
    f.AnchorPoint = Vector2.new(0.5, 0.5)
    f.Visible = false
    f.Parent = crossRoot
    local s = Instance.new("UIStroke")
    s.Color = Color3.new(0, 0, 0)
    s.Thickness = 1
    s.Parent = f
    return { frame = f, stroke = s }
end

local function MakeRing(order)
    local f = Instance.new("Frame")
    f.BackgroundTransparency = 1
    f.BorderSizePixel = 0
    f.AnchorPoint = Vector2.new(0.5, 0.5)
    f.ZIndex = order
    f.Visible = false
    f.Parent = crossRoot
    local c = Instance.new("UICorner")
    c.CornerRadius = UDim.new(1, 0)
    c.Parent = f
    local s = Instance.new("UIStroke")
    s.Color = Color3.new(0, 0, 0)
    s.Thickness = 2
    s.Parent = f
    return { frame = f, stroke = s }
end

local crossParts = { arms = {}, dot = MakeCrossPart(), ringOut = MakeRing(1), ringIn = MakeRing(2) }
for i = 1, 8 do crossParts.arms[i] = MakeCrossPart() end
crossParts.dot.frame.ZIndex = 3
do
    local c = Instance.new("UICorner")
    c.CornerRadius = UDim.new(1, 0)
    c.Parent = crossParts.dot.frame
end

local function UpdateCrosshair()
    local c = CrossSettings
    crossGui.Enabled = c.Enabled
    if not c.Enabled then return end

    if c.HideCursor then UserInputService.MouseIconEnabled = false end

    local now = os.clock()
    local dt = math.min(now - c.Last, 0.1)
    c.Last = now
    if c.Spin then c.Angle = (c.Angle + c.SpinSpeed * dt) % 360 end

    local pos = GetAimScreenPos()
    crossRoot.Position = UDim2.fromOffset(math.floor(pos.X + 0.5), math.floor(pos.Y + 0.5))
    crossRoot.Rotation = c.Spin and c.Angle or 0

    local len, th, gap = c.Length, c.Thickness, c.Gap
    local segs = c.Segments(c.Style, gap, len)
    for i = 1, 8 do
        local part = crossParts.arms[i]
        local sg = segs[i]
        if sg then
            part.frame.Visible = true
            part.frame.Size = UDim2.fromOffset(th, sg[3])
            part.frame.Position = UDim2.fromOffset(sg[1], sg[2])
            part.frame.Rotation = sg[4]
            part.frame.BackgroundColor3 = c.ColorAt(now, i, #segs)
            part.stroke.Enabled = c.Outline
        else
            part.frame.Visible = false
        end
    end

    local ringOn = c.Style == 'Circle' or c.Style == 'Circle Dot'
    local r = (gap + len) * 2
    crossParts.ringIn.frame.Visible = ringOn
    crossParts.ringOut.frame.Visible = ringOn and c.Outline
    if ringOn then
        crossParts.ringIn.frame.Size = UDim2.fromOffset(r, r)
        crossParts.ringIn.stroke.Thickness = th
        crossParts.ringIn.stroke.Color = c.ColorAt(now, 1, 1)
        crossParts.ringOut.frame.Size = UDim2.fromOffset(r, r)
        crossParts.ringOut.stroke.Thickness = th + 2
    end

    local dotOn = c.Dot or c.Style == 'Dot' or c.Style == 'Circle Dot'
    local ds = (c.Style == 'Dot' or c.Style == 'Circle Dot') and math.max(th + 2, 4) or th
    crossParts.dot.frame.Visible = dotOn
    if dotOn then
        crossParts.dot.frame.Size = UDim2.fromOffset(ds, ds)
        crossParts.dot.frame.Position = UDim2.fromOffset(0, 0)
        crossParts.dot.frame.BackgroundColor3 = c.ColorAt(now, 1, 1)
        crossParts.dot.stroke.Enabled = c.Outline
    end
end

CrossGroup:AddToggle('CrosshairEnabled', { Text = 'Enable Crosshair', Default = false, Callback = function(v)
    CrossSettings.Enabled = v
    if not v then UserInputService.MouseIconEnabled = true end
    UpdateCrosshair()
end })
CrossGroup:AddDropdown('CrosshairStyle', { Values = {'Cross', 'Circle', 'Dot', 'Circle Dot'}, Default = 'Cross', Text = 'Style', Callback = function(v) CrossSettings.Style = v end })
CrossGroup:AddLabel('Crosshair Color'):AddColorPicker('CrosshairColor', { Default = CrossSettings.Color, Callback = function(v) CrossSettings.Color = v end })
CrossGroup:AddToggle('CrosshairRainbow', { Text = 'Rainbow', Default = false, Callback = function(v) CrossSettings.Rainbow = v end })
CrossGroup:AddSlider('CrosshairRainbowSpeed', { Text = 'Rainbow Speed', Default = 0.5, Min = 0.1, Max = 3, Rounding = 1, Callback = function(v) CrossSettings.RainbowSpeed = v end })
CrossGroup:AddToggle('CrosshairSpin', { Text = 'Spin', Default = false, Callback = function(v) CrossSettings.Spin = v end })
CrossGroup:AddSlider('CrosshairSpinSpeed', { Text = 'Spin Speed (deg/s)', Default = 180, Min = 30, Max = 720, Rounding = 0, Callback = function(v) CrossSettings.SpinSpeed = v end })
CrossGroup:AddSlider('CrosshairLength', { Text = 'Length', Default = 8, Min = 1, Max = 40, Rounding = 0, Callback = function(v) CrossSettings.Length = v end })
CrossGroup:AddSlider('CrosshairThickness', { Text = 'Thickness', Default = 2, Min = 1, Max = 10, Rounding = 0, Callback = function(v) CrossSettings.Thickness = v end })
CrossGroup:AddSlider('CrosshairGap', { Text = 'Gap', Default = 4, Min = 0, Max = 30, Rounding = 0, Callback = function(v) CrossSettings.Gap = v end })
CrossGroup:AddToggle('CrosshairDot', { Text = 'Center Dot', Default = false, Callback = function(v) CrossSettings.Dot = v end })
CrossGroup:AddToggle('CrosshairOutline', { Text = 'Outline', Default = true, Callback = function(v) CrossSettings.Outline = v end })
CrossGroup:AddToggle('CrosshairHideCursor', { Text = 'Hide Default Cursor', Default = false, Callback = function(v)
    CrossSettings.HideCursor = v
    if not v then UserInputService.MouseIconEnabled = true end
end })

local BacktrackGroup = Tabs.Aim:AddRightGroupbox('My Backtrack')
local BacktrackSettings = {
    Enabled = false,
    Style = 'Chams',
    AutoLatency = true,
    Latency = 100,
    Color = Color3.fromRGB(255, 170, 0)
}

BacktrackGroup:AddToggle('BacktrackEnabled', { Text = 'Show My Backtrack', Default = false, Callback = function(v) BacktrackSettings.Enabled = v end })
BacktrackGroup:AddDropdown('BacktrackStyle', { Values = {'Chams','Skeleton','Both'}, Default = 'Chams', Text = 'Style', Callback = function(v) BacktrackSettings.Style = v end })

do
    local MATERIALS = {
        'Plastic', 'SmoothPlastic', 'Neon', 'ForceField', 'Glass', 'Metal', 'DiamondPlate',
        'Foil', 'Ice', 'Marble', 'Granite', 'Pebble', 'Wood', 'Slate', 'Concrete', 'Brick',
    }
    local SC = {
        Weapon = false, WeaponColor = Color3.fromRGB(150, 60, 255), WeaponTrans = 0.4, WeaponMat = 'ForceField',
        Body = false, BodyColor = Color3.fromRGB(150, 60, 255), BodyTrans = 0.4, BodyMat = 'ForceField',
    }

    local saved = setmetatable({}, { __mode = 'k' })
    local hidden = setmetatable({}, { __mode = 'k' })

    local function restore(part)
        local o = saved[part]
        if not o then return end
        saved[part] = nil
        pcall(function()
            part.Color = o.Color
            part.Material = o.Material
            part.Transparency = o.Transparency
            if o.TextureID ~= nil then
                if part:IsA("MeshPart") then
                    part.TextureID = o.TextureID
                else
                    local sm = part:FindFirstChildOfClass("SpecialMesh")
                    if sm then sm.TextureId = o.TextureID end
                end
            end
        end)
    end

    local function paint(part, color, trans, mat)
        local isMesh = part:IsA("MeshPart")
        local special = (not isMesh) and part:FindFirstChildOfClass("SpecialMesh") or nil
        if not saved[part] then
            local o = { Color = part.Color, Material = part.Material, Transparency = part.Transparency }
            if isMesh then o.TextureID = part.TextureID elseif special then o.TextureID = special.TextureId end
            saved[part] = o
        end
        if part.Color ~= color then part.Color = color end
        if part.Material ~= mat then part.Material = mat end
        if part.Transparency ~= trans then part.Transparency = trans end
        if isMesh then
            if part.TextureID ~= "" then part.TextureID = "" end
        elseif special and special.TextureId ~= "" then
            special.TextureId = ""
        end
        for _, c in ipairs(part:GetChildren()) do
            if c:IsA("SurfaceAppearance") then
                hidden[c] = part
                c.Parent = nil
            end
        end
    end

    local function paintTree(root, color, trans, mat, skipRoot)
        for _, d in ipairs(root:GetDescendants()) do
            if d:IsA("BasePart") and d.Name ~= "HumanoidRootPart" then
                paint(d, color, trans, mat)
            end
        end
        if not skipRoot and root:IsA("BasePart") then paint(root, color, trans, mat) end
    end

    local function restoreTree(root)
        for _, d in ipairs(root:GetDescendants()) do
            if d:IsA("BasePart") then restore(d) end
        end
        if root:IsA("BasePart") then restore(root) end
    end

    local function restoreAppearances()
        for sa, part in pairs(hidden) do
            hidden[sa] = nil
            pcall(function() if part and part.Parent then sa.Parent = part end end)
        end
    end

    local function weaponRoots()
        local roots = {}
        local char = LocalPlayer.Character
        if char then
            for _, c in ipairs(char:GetChildren()) do
                if c:IsA("Tool") then roots[#roots + 1] = c end
            end
        end
        local cam = workspace.CurrentCamera
        if cam then
            for _, c in ipairs(cam:GetChildren()) do
                local n = c.Name:lower()
                if (c:IsA("Model") or c:IsA("Folder")) and (n:find("viewmodel") or n:find("arms") or n:find("weapon") or n:find("gun")) then
                    roots[#roots + 1] = c
                end
            end
        end
        return roots
    end

    local lastRoots = {}
    local function applyWeapon()
        local roots = weaponRoots()
        for _, r in ipairs(roots) do paintTree(r, SC.WeaponColor, SC.WeaponTrans, Enum.Material[SC.WeaponMat], false) end
        for _, r in ipairs(lastRoots) do
            local still = false
            for _, n in ipairs(roots) do if n == r then still = true break end end
            if not still and r.Parent then restoreTree(r) end
        end
        lastRoots = roots
    end

    local function applyBody()
        local char = LocalPlayer.Character
        if not char then return end
        for _, d in ipairs(char:GetDescendants()) do
            if d:IsA("BasePart") and d.Name ~= "HumanoidRootPart" and not d:FindFirstAncestorWhichIsA("Tool") then
                paint(d, SC.BodyColor, SC.BodyTrans, Enum.Material[SC.BodyMat])
            end
        end
    end

    local function restoreBody()
        local char = LocalPlayer.Character
        if not char then return end
        for _, d in ipairs(char:GetDescendants()) do
            if d:IsA("BasePart") and not d:FindFirstAncestorWhichIsA("Tool") then restore(d) end
        end
    end

    local function restoreWeapon()
        for _, r in ipairs(lastRoots) do if r.Parent then restoreTree(r) end end
        lastRoots = {}
    end

    local G = Tabs.Aim:AddRightGroupbox('Self Chams')
    G:AddToggle('SelfWeaponChams', { Text = 'Weapon Chams', Default = false, Callback = function(v)
        SC.Weapon = v
        if not v then restoreWeapon() end
        if not SC.Weapon and not SC.Body then restoreAppearances() end
    end })
    G:AddLabel('Weapon Color'):AddColorPicker('SelfWeaponColor', { Default = SC.WeaponColor, Callback = function(v) SC.WeaponColor = v end })
    G:AddSlider('SelfWeaponTrans', { Text = 'Weapon Transparency', Default = 0.4, Min = 0, Max = 0.95, Rounding = 2, Callback = function(v) SC.WeaponTrans = v end })
    G:AddDropdown('SelfWeaponMat', { Values = MATERIALS, Default = 'ForceField', Text = 'Weapon Material', Callback = function(v) SC.WeaponMat = v end })
    G:AddToggle('SelfBodyChams', { Text = 'Character Chams', Default = false, Callback = function(v)
        SC.Body = v
        if not v then restoreBody() end
        if not SC.Weapon and not SC.Body then restoreAppearances() end
    end })
    G:AddLabel('Character Color'):AddColorPicker('SelfBodyColor', { Default = SC.BodyColor, Callback = function(v) SC.BodyColor = v end })
    G:AddSlider('SelfBodyTrans', { Text = 'Character Transparency', Default = 0.4, Min = 0, Max = 0.95, Rounding = 2, Callback = function(v) SC.BodyTrans = v end })
    G:AddDropdown('SelfBodyMat', { Values = MATERIALS, Default = 'ForceField', Text = 'Character Material', Callback = function(v) SC.BodyMat = v end })

    local acc = 0
    Give(RealRunService.Heartbeat:Connect(function(dt)
        acc = acc + dt
        if acc < 0.1 then return end
        acc = 0
        if SC.Weapon then pcall(applyWeapon) end
        if SC.Body then pcall(applyBody) end
    end))
    pcall(function()
        Library:OnUnload(function()
            pcall(restoreWeapon); pcall(restoreBody); pcall(restoreAppearances)
        end)
    end)
end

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

local CombatGroup = Tabs.Aim:AddRightGroupbox('Anti-Aim')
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

local BulletLog = {}
local function DebugLog(...)
    local parts = table.pack(...)
    for i = 1, parts.n do parts[i] = tostring(parts[i]) end
    local line = table.concat(parts, " ", 1, parts.n)
    print(line)
    BulletLog[#BulletLog + 1] = string.format("%.2f %s", os.clock(), line)
    if #BulletLog > 400 then table.remove(BulletLog, 1) end
end
local function SaveBulletLog()
    if type(writefile) ~= "function" then Library:Notify("writefile is not available in this executor", 4) return end
    local ok, err = pcall(writefile, "bullet_log.txt", table.concat(BulletLog, "\n"))
    Library:Notify(ok and ("Saved bullet_log.txt (" .. #BulletLog .. " lines)") or ("Save failed: " .. tostring(err)), 4)
end

local PenetrateSettings = { Auto = true }
local SilentGroup    = Tabs.Aim:AddLeftGroupbox('Silent Aim')
local SilentSettings = { Enabled = false, FOV = 250, VisibleCheck = true, TargetPart = 'Head', ShowFOV = true, FOVColor = Color3.fromRGB(255,255,255), IgnoreCops = false, IgnoreCriminals = false, WallShot = false, Debug = false, Remote = true, Predict = false, PredictTime = 0.12, Manipulate = false, MaxDistance = 500 }

SilentGroup:AddToggle('SAEnabled',  { Text = 'Enable Silent Aim', Default = false, Callback = function(v) SilentSettings.Enabled = v end }):AddKeyPicker('SAKey', { Default = 'None', SyncToggleState = true, Mode = 'Toggle', Text = 'Silent Aim', NoUI = false })
SilentGroup:AddSlider('SAFOV',      { Text = 'FOV Radius', Default = 250, Min = 50, Max = 800, Rounding = 0, Callback = function(v) SilentSettings.FOV = v end })
SilentGroup:AddSlider('SAMaxDistance', { Text = 'Max Distance (meters)', Default = 500, Min = 50, Max = 2000, Rounding = 0, Callback = function(v) SilentSettings.MaxDistance = v end })
SilentGroup:AddDropdown('SATarget', { Values = {'Head','HumanoidRootPart','Hitbox_Chest','Hitbox_Legs','RRHitHead'}, Default = 'Head', Text = 'Target Hitbox', Callback = function(v) SilentSettings.TargetPart = v end })
SilentGroup:AddToggle('SAVisible',  { Text = 'Visible Check', Default = true, Callback = function(v) SilentSettings.VisibleCheck = v end })
SilentGroup:AddToggle('SAPenetrate', { Text = 'Auto Penetrate (glass / windows)', Default = true, Callback = function(v) PenetrateSettings.Auto = v end })
SilentGroup:AddToggle('SAPredict', { Text = 'Predict', Default = false, Callback = function(v) SilentSettings.Predict = v end })
SilentGroup:AddToggle('SARemote', { Text = 'Redirect Shot Remote', Default = true, Callback = function(v) SilentSettings.Remote = v end })
SilentGroup:AddToggle('SAManipulate', { Text = 'Manipulate', Default = false, Callback = function(v) SilentSettings.Manipulate = v end })
SilentGroup:AddToggle('SADebug', { Text = 'Debug Log (F9 console)', Default = false, Callback = function(v) SilentSettings.Debug = v end })
SilentGroup:AddButton('Save Debug Log', function() SaveBulletLog() end)
SilentGroup:AddToggle('SAFOVShow',  { Text = 'Show FOV Circle', Default = true, Callback = function(v) SilentSettings.ShowFOV = v end })

local fovGui = Instance.new("ScreenGui")
fovGui.Name = "ChigurFOV"; fovGui.IgnoreGuiInset = true; fovGui.ResetOnSpawn = false
fovGui.Parent = game:GetService("CoreGui")

local fovCircle = Instance.new("Frame")
fovCircle.AnchorPoint = Vector2.new(0.5,0.5); fovCircle.BackgroundTransparency = 1
fovCircle.Parent = fovGui
Instance.new("UICorner", fovCircle).CornerRadius = UDim.new(1,0)
local fovStroke = Instance.new("UIStroke")
fovStroke.Color = SilentSettings.FOVColor; fovStroke.Thickness = 1.5; fovStroke.Parent = fovCircle

function PenetrateSettings.IsPenetrable(inst)
    if not inst:IsA("BasePart") then return false end
    if inst.Transparency >= 0.25 then return true end
    if inst.Material == Enum.Material.Glass then return true end
    local n = inst.Name:lower()
    return (n:find("window") or n:find("glass") or n:find("windshield") or n:find("windscreen")) and true or false
end
function PenetrateSettings.CanSee(part, char)
    local origin = Camera.CFrame.Position
    local rp = RaycastParams.new()
    rp.FilterType = Enum.RaycastFilterType.Exclude
    local ignore = { Camera }
    if LocalPlayer.Character then table.insert(ignore, LocalPlayer.Character) end
    for _ = 1, 8 do
        rp.FilterDescendantsInstances = ignore
        local ray = workspace:Raycast(origin, part.Position - origin, rp)
        if not ray or ray.Instance:IsDescendantOf(char) then return true end
        if PenetrateSettings.Auto and PenetrateSettings.IsPenetrable(ray.Instance) then
            table.insert(ignore, ray.Instance)
        else
            return false
        end
    end
    return false
end

local closestTarget, closestChar = nil, nil
local function GetClosestPlayer()
    if not SilentSettings.Enabled then return nil, nil end
    local closestDist = math.huge
    local target, targetChar = nil, nil
    local crosshair = Vector2.new(Camera.ViewportSize.X/2, Camera.ViewportSize.Y/2)

    for _, plr in pairs(Players:GetPlayers()) do
        if plr ~= LocalPlayer and IsAlive(plr) then
            if SilentSettings.IgnoreCops and isCop(plr) then continue end
            if SilentSettings.IgnoreCriminals and TeamCheck.IsCriminal(plr) then continue end
            if TeamCheck.IsTeammate(plr) then continue end
            local part = plr.Character:FindFirstChild(SilentSettings.TargetPart)
            if part then
                local worldDist = (Camera.CFrame.Position - part.Position).Magnitude
                if worldDist > SilentSettings.MaxDistance then continue end
                local screenPos, onScreen = Camera:WorldToViewportPoint(part.Position)
                if onScreen then
                    local dist = (Vector2.new(screenPos.X, screenPos.Y) - crosshair).Magnitude
                    if dist <= SilentSettings.FOV and dist < closestDist then

                        if SilentSettings.VisibleCheck and not SilentSettings.WallShot then
                            if not PenetrateSettings.CanSee(part, plr.Character) then continue end
                        end
                        closestDist = dist; target = part; targetChar = plr.Character
                    end
                end
            end
        end
    end
    return target, targetChar
end

local AimbotGroup = Tabs.Aim:AddLeftGroupbox('Aimbot')
local AimbotSettings = { Enabled = false, FOV = 150, Smooth = 5, TargetPart = 'Head', VisibleCheck = true, ShowFOV = true, FOVColor = Color3.fromRGB(255, 80, 80), Filter = 'All', IgnoreCops = false }

AimbotGroup:AddToggle('AimbotEnabled', { Text = 'Enable Aimbot', Default = false, Callback = function(v) AimbotSettings.Enabled = v end }):AddKeyPicker('AimbotKey', { Default = 'MB2', Mode = 'Hold', Text = 'Aimbot key', NoUI = false })
AimbotGroup:AddSlider('AimbotFOV', { Text = 'FOV Radius', Default = 150, Min = 20, Max = 800, Rounding = 0, Callback = function(v) AimbotSettings.FOV = v end })
AimbotGroup:AddSlider('AimbotSmooth', { Text = 'Smoothness', Default = 5, Min = 1, Max = 20, Rounding = 0, Callback = function(v) AimbotSettings.Smooth = v end })
AimbotGroup:AddDropdown('AimbotTarget', { Values = {'Head','HumanoidRootPart','Hitbox_Chest','Hitbox_Legs','RRHitHead'}, Default = 'Head', Text = 'Target Hitbox', Callback = function(v) AimbotSettings.TargetPart = v end })
AimbotGroup:AddToggle('AimbotVisible', { Text = 'Visible Check', Default = true, Callback = function(v) AimbotSettings.VisibleCheck = v end })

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
            if TeamCheck.IsTeammate(plr) then continue end
            if c.Filter ~= 'All' then
                local cop = isCop(plr)
                allowed = (c.Filter == 'Cops' and cop) or (c.Filter == 'Non-Cops' and not cop) or (c.Filter == 'Criminals' and TeamCheck.IsCriminal(plr))
            end
            local part = allowed and plr.Character:FindFirstChild(c.TargetPart)
            if part then
                local sp, onScreen = Camera:WorldToViewportPoint(part.Position)
                if onScreen then
                    local d = (Vector2.new(sp.X, sp.Y) - center).Magnitude
                    if d <= c.FOV and d < bestDist then
                        local visible = true
                        if c.VisibleCheck then
                            visible = PenetrateSettings.CanSee(part, plr.Character)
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

local NRGroup     = Tabs.Weapon:AddLeftGroupbox('Accuracy')
local AccSettings = { NoSpread = false, NoRecoil = false, RecoilStrength = 100 }

local GunFeel, GunFeelEase, GunFeelRecoilStep
pcall(function()
    local weapons = ReplicatedStorage:FindFirstChild("RobRushWeapons")
    local mod = weapons and weapons:FindFirstChild("GunFeel")
    if mod then GunFeel = require(mod) end
end)

local RecoilWrap, ComputeShotWrap, PatchGunFeel

if GunFeel then
    GunFeelEase = GunFeel.SPREAD_EASE
    GunFeelRecoilStep = GunFeel.recoilStep
    AccSettings.OrigRecoil = GunFeelRecoilStep
    AccSettings.Patched = {}

    RecoilWrap = function(...)
        local r = table.pack(AccSettings.OrigRecoil(...))
        if AccSettings.NoRecoil then
            local k = 1 - AccSettings.RecoilStrength / 100
            local allScalable = r.n > 0
            for i = 1, r.n do
                local t = typeof(r[i])
                if t ~= "number" and t ~= "Vector2" and t ~= "Vector3" then allScalable = false end
            end
            if allScalable then
                for i = 1, r.n do r[i] = r[i] * k end
            end
        end
        return table.unpack(r, 1, r.n)
    end

    AccSettings.OrigShot = GunFeel.computeShot
    ComputeShotWrap = function(...)
        local r = AccSettings.OrigShot(...)
        if AccSettings.NoSpread then
            local args = table.pack(...)
            pcall(function()
                if type(r) ~= "table" or type(r.pellets) ~= "table" then return end
                local base = r.inputDir
                if typeof(base) ~= "Vector3" or base.Magnitude < 0.01 then
                    local cf = args[4]
                    base = typeof(cf) == "CFrame" and cf.LookVector or nil
                end
                if not base then return end
                base = base.Unit
                for i, v in ipairs(r.pellets) do
                    if typeof(v) == "Vector3" then r.pellets[i] = base end
                end
                if type(r.spreadX) == "number" then r.spreadX = 0 end
                if type(r.spreadY) == "number" then r.spreadY = 0 end
            end)
        end
        return r
    end

    -- Re-applies both patches: the direct module-field swap (for code that reads
    -- GunFeel.recoilStep / GunFeel.computeShot fresh each call) AND an upvalue
    -- rewrite scan (for closures created by the game that captured the ORIGINAL
    -- function as a local upvalue at require-time, e.g. right after a respawn
    -- or re-equip, which the one-shot patch at load can't reach).
    PatchGunFeel = function()
        if not GunFeel then return end
        GunFeel.recoilStep = RecoilWrap
        GunFeel.computeShot = ComputeShotWrap
        pcall(function()
            if not (getgc and debug and debug.getupvalues and debug.setupvalue) then return end
            local orig = AccSettings.OrigRecoil
            for _, f in ipairs(getgc()) do
                if type(f) == "function" and f ~= RecoilWrap and f ~= orig and not (iscclosure and iscclosure(f)) then
                    local okEnv, env = pcall(getfenv, f)
                    if okEnv and type(env) == "table" and typeof(rawget(env, "script")) == "Instance" then
                        local okUp, ups = pcall(debug.getupvalues, f)
                        if okUp and type(ups) == "table" then
                            for i, u in pairs(ups) do
                                if u == orig and pcall(debug.setupvalue, f, i, RecoilWrap) then
                                    AccSettings.Patched[#AccSettings.Patched + 1] = { f, i }
                                end
                            end
                        end
                    end
                end
            end
        end)
    end

    PatchGunFeel()

    -- The scan above only catches closures alive at the moment it runs. A respawn
    -- or re-equip can create a fresh closure holding the original function again,
    -- which is exactly why No Spread / No Recoil would silently stop working
    -- after working once. Re-scan periodically while either is on so new
    -- closures get caught too.
    task.spawn(function()
        while true do
            task.wait(2)
            if GunFeel and (AccSettings.NoRecoil or AccSettings.NoSpread) then
                PatchGunFeel()
            end
        end
    end)

    Give(LocalPlayer.CharacterAdded:Connect(function()
        if AccSettings.NoRecoil or AccSettings.NoSpread then
            task.delay(1, PatchGunFeel)
        end
    end))
end

local function RestoreGunFeel()
    if not GunFeel then return end
    if AccSettings.OrigShot then GunFeel.computeShot = AccSettings.OrigShot end
    local orig = AccSettings.OrigRecoil or GunFeelRecoilStep
    GunFeel.recoilStep = orig
    for _, p in ipairs(AccSettings.Patched or {}) do
        pcall(debug.setupvalue, p[1], p[2], orig)
    end
end

NRGroup:AddToggle('NoSpreadToggle', { Text = 'No Spread', Default = false, Callback = function(v)
    AccSettings.NoSpread = v
end }):AddKeyPicker('NoSpreadKey', { Default = 'None', SyncToggleState = true, Mode = 'Toggle', Text = 'No Spread', NoUI = false })
NRGroup:AddToggle('NoRecoilToggle', { Text = 'No Recoil', Default = false, Callback = function(v) AccSettings.NoRecoil = v end }):AddKeyPicker('NoRecoilKey', { Default = 'None', SyncToggleState = true, Mode = 'Toggle', Text = 'No Recoil', NoUI = false })

local cachedRootPos = nil

local function IsBulletRay(origin, direction)
    if typeof(origin) ~= "Vector3" or typeof(direction) ~= "Vector3" then return false end
    if (origin - Camera.CFrame.Position).Magnitude < 30 then return true end
    return cachedRootPos ~= nil and (origin - cachedRootPos).Magnitude < 30
end

function SilentSettings.AimPoint(part)
    local pos = part.Position
    if SilentSettings.Predict then
        local ok, v = pcall(function()
            local r = part.Parent.HumanoidRootPart
            return r.AssemblyLinearVelocity
        end)
        if ok and v then pos = pos + v * SilentSettings.PredictTime end
    end
    return pos
end

local function GetAimDirection(origin, length)
    if SilentSettings.Enabled and closestTarget then
        local d = SilentSettings.AimPoint(closestTarget) - origin
        if d.Magnitude > 0.1 then
            return d.Unit * math.max(length, d.Magnitude + 100)
        end
    end
    return nil
end

local function WallShotActive()
    return SilentSettings.Enabled and SilentSettings.WallShot
        and closestTarget ~= nil and closestChar ~= nil and closestChar.Parent ~= nil
end

local TargetLineSettings = {
    Enabled = false,
    Source = 'Silent Target',
    MinRayLength = 500,
    Lifetime = 1.0,
    Color = Color3.fromRGB(255, 0, 0),
    Thickness = 1.5,
    Dot = true,
    DotColor = Color3.fromRGB(255, 0, 0),
    DotRadius = 4
}
local BulletShots = {}

local TracerSettings: any = { Enabled = false, Color = Color3.fromRGB(255, 60, 60), Lifetime = 1.2, Thickness = 0.2, Speed = 900, Trail = 40, Impact = true }
do
local TracerGroup = Tabs.Weapon:AddRightGroupbox('Bullet Tracer')
TracerGroup:AddToggle('TracerEnabled', { Text = 'Show Bullet Tracer', Default = false, Callback = function(v) TracerSettings.Enabled = v end })
TracerGroup:AddLabel('Tracer Color'):AddColorPicker('TracerColor', { Default = TracerSettings.Color, Callback = function(v) TracerSettings.Color = v end })
TracerGroup:AddSlider('TracerThickness', { Text = 'Thickness', Default = 0.2, Min = 0.05, Max = 1, Rounding = 2, Callback = function(v) TracerSettings.Thickness = v end })
TracerGroup:AddSlider('TracerLifetime', { Text = 'Afterglow (s)', Default = 1.2, Min = 0.2, Max = 5, Rounding = 1, Callback = function(v) TracerSettings.Lifetime = v end })
TracerGroup:AddSlider('TracerTrail', { Text = 'Trail Length (studs)', Default = 40, Min = 10, Max = 150, Rounding = 0, Callback = function(v) TracerSettings.Trail = v end })
TracerGroup:AddSlider('TracerSpeed', { Text = 'Bullet Speed (studs/s)', Default = 900, Min = 300, Max = 3000, Rounding = 0, Callback = function(v) TracerSettings.Speed = v end })
TracerGroup:AddToggle('TracerImpact', { Text = 'Impact Glow', Default = true, Callback = function(v) TracerSettings.Impact = v end })
end

local tracerFolder = Instance.new("Folder")
tracerFolder.Name = "ChigurTracers"
tracerFolder.Parent = Camera
local tracerCount = 0

local function SpawnTracer(a, b)
    local c = TracerSettings
    if not c.Enabled then return end
    local len = (b - a).Magnitude
    if len ~= len or len < 3 or len > 5000 then return end
    if tracerCount >= 60 then return end
    tracerCount += 1

    local speed = math.max(c.Speed, 100)
    local travel = math.clamp(len / speed, 0.03, 0.6)
    local lag = math.max(c.Trail, 1) / speed
    local total = travel + lag + c.Lifetime + 0.3
    task.delay(total, function() tracerCount -= 1 end)

    local shot = Instance.new("Folder")
    shot.Name = "Shot"
    shot.Parent = tracerFolder
    Debris:AddItem(shot, total)

    local function anchorAt(pos)
        local p = Instance.new("Part")
        p.Anchored = true
        p.CanCollide = false
        p.CanQuery = false
        p.CanTouch = false
        p.CastShadow = false
        p.Transparency = 1
        p.Size = Vector3.one * 0.1
        p.Position = pos
        local att = Instance.new("Attachment")
        att.Parent = p
        p.Parent = shot
        return p, att
    end

    local function addBeam(att0, att1, w0, w1, colorSeq, transSeq)
        local bm = Instance.new("Beam")
        bm.Attachment0 = att0
        bm.Attachment1 = att1
        bm.FaceCamera = true
        bm.LightEmission = 1
        bm.LightInfluence = 0
        bm.Segments = 1
        bm.Width0 = w0
        bm.Width1 = w1
        bm.Color = colorSeq
        bm.Transparency = transSeq
        bm.Parent = shot
        return bm
    end

    local col = c.Color
    local th = c.Thickness
    local core = col:Lerp(Color3.new(1, 1, 1), 0.75)

    local head, headAtt = anchorAt(a)
    local tail, tailAtt = anchorAt(a)
    local _, startAtt = anchorAt(a)

    addBeam(tailAtt, headAtt, 0, th * 4, ColorSequence.new(col),
        NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 0.7) }))
    addBeam(tailAtt, headAtt, 0, th, ColorSequence.new({ ColorSequenceKeypoint.new(0, col), ColorSequenceKeypoint.new(1, core) }),
        NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.5, 0.35), NumberSequenceKeypoint.new(1, 0) }))

    local line = addBeam(startAtt, headAtt, th * 0.6, th * 0.6, ColorSequence.new(col), NumberSequence.new(0.55))
    TweenService:Create(line, TweenInfo.new(c.Lifetime, Enum.EasingStyle.Quad, Enum.EasingDirection.In), { Width0 = 0, Width1 = 0 }):Play()

    TweenService:Create(head, TweenInfo.new(travel, Enum.EasingStyle.Linear), { Position = b }):Play()
    TweenService:Create(tail, TweenInfo.new(travel, Enum.EasingStyle.Linear, Enum.EasingDirection.Out, 0, false, lag), { Position = b }):Play()

    if c.Impact then
        task.delay(travel, function()
            if not shot.Parent then return end
            local ball = Instance.new("Part")
            ball.Shape = Enum.PartType.Ball
            ball.Material = Enum.Material.Neon
            ball.Color = col
            ball.Anchored = true
            ball.CanCollide = false
            ball.CanQuery = false
            ball.CanTouch = false
            ball.CastShadow = false
            ball.Transparency = 0.2
            ball.Size = Vector3.one * th * 3
            ball.Position = b
            ball.Parent = shot
            TweenService:Create(ball, TweenInfo.new(0.25, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Size = Vector3.one * th * 14, Transparency = 1 }):Play()
        end)
    end
end

local function TracerFromRay(origin, dir, hitPos)
    if not TracerSettings.Enabled then return end
    local b = hitPos or (origin + dir.Unit * math.min(dir.Magnitude, 500))
    task.defer(SpawnTracer, origin, b)
end

do
    local Vfx
    pcall(function()
        local w = ReplicatedStorage:FindFirstChild("RobRushWeapons")
        local m = w and w:FindFirstChild("Vfx")
        if m then Vfx = require(m) end
    end)
    if type(Vfx) == "table" and type(Vfx.tracer) == "function" then
        local oldTracer
        local told = false
        local function seen(...)
            if not TracerSettings.Enabled then return false end
            local args = table.pack(...)
            if not told then
                told = true
                local kinds = {}
                for i = 1, args.n do kinds[#kinds + 1] = typeof(args[i]) end
                Library:Notify("Tracer hook args: " .. table.concat(kinds, ", "), 8)
            end
            local v = {}
            for i = 1, args.n do
                if typeof(args[i]) == "Vector3" then v[#v + 1] = args[i] end
            end
            if #v < 2 then return false end
            local ref = cachedRootPos or Camera.CFrame.Position
            local a, b = v[1], v[2]
            if (a - ref).Magnitude > 40 then
                if (b - ref).Magnitude > 40 then return false end
                a, b = b, a
            end
            TracerSettings.LastVfx = os.clock()
            TracerSettings.VfxSeen = true
            task.defer(SpawnTracer, a, b)
            return true
        end
        local okH = pcall(function()
            oldTracer = hookfunction(Vfx.tracer, function(...)
                local okS, handled = pcall(seen, ...)
                if okS and handled then return end
                return oldTracer(...)
            end)
        end)
        if not okH then
            local orig = Vfx.tracer
            Vfx.tracer = function(...)
                local okS, handled = pcall(seen, ...)
                if okS and handled then return end
                return orig(...)
            end
        end
        TracerSettings.VfxHooked = true
    end
end

local function OnShotEvent(...)
    local kind, shooter, weapon, a, b = ...
    if kind ~= "shot" or shooter ~= LocalPlayer then return end
    if typeof(a) ~= "Vector3" or typeof(b) ~= "Vector3" then return end
    local viaHook = os.clock() - (TracerSettings.LastHook or 0) < 0.3 or os.clock() - (TracerSettings.LastVfx or 0) < 0.3
    TracerSettings.LastEvent = os.clock()
    if SilentSettings.Debug then DebugLog("[Shot]", weapon, "from:", a, "to:", b) end
    local s = TargetLineSettings
    if s.Enabled and s.Source == 'My Bullets' then
        BulletShots[#BulletShots + 1] = { a = a, b = b, hit = true, t = os.clock() }
        if #BulletShots > 60 then table.remove(BulletShots, 1) end
    end
    if not viaHook and not TracerSettings.VfxSeen then TracerFromRay(a, b - a, b) end
end

task.spawn(function()
    local ok = pcall(function()
        local weapons = ReplicatedStorage:WaitForChild("RobRushWeapons", 10)
        local ev = weapons and weapons:WaitForChild("Combat", 10)
        if ev and ev:IsA("RemoteEvent") then
            Give(ev.OnClientEvent:Connect(OnShotEvent))
        else
            error("Combat remote not found")
        end
    end)
    if not ok then Library:Notify("Combat remote not found: shot tracers unavailable", 6) end
end)

do
    local last = {}
    for name, v in pairs(LocalPlayer:GetAttributes()) do
        if type(name) == "string" and name:sub(1, 6) == "RRMag_" then last[name] = v end
    end
    local function muzzle()
        local char = LocalPlayer.Character
        if not char then return nil end
        local tool = char:FindFirstChildOfClass("Tool")
        local part = tool and (tool:FindFirstChild("Muzzle", true) or tool:FindFirstChild("Handle") or tool:FindFirstChildWhichIsA("BasePart"))
        if part and part:IsA("Attachment") then return part.WorldPosition end
        if part and part:IsA("BasePart") then return part.Position end
        local head = char:FindFirstChild("Head")
        return head and head.Position or nil
    end
    local function endPoint()
        if SilentSettings.Enabled and closestTarget and closestChar and closestChar.Parent then
            local part = closestChar:FindFirstChild(SilentSettings.TargetPart) or closestChar:FindFirstChild("HumanoidRootPart")
            if part then return part.Position end
        end
        local cam = workspace.CurrentCamera
        local params = RaycastParams.new()
        params.FilterType = Enum.RaycastFilterType.Exclude
        params.FilterDescendantsInstances = { LocalPlayer.Character, tracerFolder }
        local res = workspace:Raycast(cam.CFrame.Position, cam.CFrame.LookVector * 600, params)
        if res then return res.Position end
        return cam.CFrame.Position + cam.CFrame.LookVector * 300
    end
    Give(LocalPlayer.AttributeChanged:Connect(function(name)
        if type(name) ~= "string" or name:sub(1, 6) ~= "RRMag_" then return end
        local now = LocalPlayer:GetAttribute(name)
        local before = last[name]
        last[name] = now
        if not TracerSettings.Enabled or TracerSettings.VfxHooked then return end
        if type(now) ~= "number" or type(before) ~= "number" or now >= before then return end
        task.delay(0.12, function()
            if os.clock() - (TracerSettings.LastEvent or 0) < 0.3 or os.clock() - (TracerSettings.LastVfx or 0) < 0.3 then return end
            local a = muzzle()
            if not a then return end
            local okE, b = pcall(endPoint)
            if okE and b then task.defer(SpawnTracer, a, b) end
        end)
    end))
end

local function PathOf(inst)
    local names, cur, n = {}, inst, 0
    while typeof(cur) == "Instance" and n < 12 do
        table.insert(names, 1, cur.Name)
        cur = cur.Parent
        n = n + 1
    end
    return table.concat(names, ".")
end

local function Describe(v, depth)
    local t = typeof(v)
    if t == "Instance" then
        return "Instance<" .. v.ClassName .. ">" .. PathOf(v)
    end
    if t == "table" then
        if depth >= 2 then return "{...}" end
        local out, n = {}, 0
        for k, x in pairs(v) do
            n = n + 1
            if n > 8 then
                out[#out + 1] = "..."
                break
            end
            out[#out + 1] = tostring(k) .. "=" .. Describe(x, depth + 1)
        end
        return "{" .. table.concat(out, ", ") .. "}"
    end
    return t .. ":" .. tostring(v)
end

local lastBulletTick = 0
local castLogged = {}

local oldNamecall
pcall(function()
    oldNamecall = hookmetamethod(game, "__namecall", newcclosure(function(...)
        if checkcaller() then return oldNamecall(...) end
        local method = getnamecallmethod()
        local self = ...

        if SilentSettings.Debug and (method == "FireServer" or method == "InvokeServer")
            and typeof(self) == "Instance" and os.clock() - lastBulletTick < 0.6 then
            local packed = table.pack(...)
            pcall(function()
                local desc = {}
                for i = 2, packed.n do desc[#desc + 1] = Describe(packed[i], 0) end
                DebugLog("[Remote]", method, PathOf(self), table.concat(desc, " | "))
            end)
        end

        if method == "FireServer" and SilentSettings.Remote and SilentSettings.Enabled and closestTarget
            and typeof(self) == "Instance" and self.Name == "Combat" then
            local args = table.pack(...)
            local info = args[7]
            if args[2] == "shoot" and typeof(args[3]) == "Vector3" and type(info) == "table" then
                local d = SilentSettings.AimPoint(closestTarget) - args[3]
                if d.Magnitude > 0.1 then
                    local copy = table.clone(info)
                    local old = info.direction
                    copy.direction = d.Unit * (typeof(old) == "Vector3" and old.Magnitude > 0 and old.Magnitude or 1)
                    args[7] = copy
                    if SilentSettings.Debug then
                        pcall(DebugLog, "[Remote shoot] origin:", args[3], "old dir:", old, "new dir:", copy.direction)
                    end
                    setnamecallmethod("FireServer")

                    if SilentSettings.Manipulate then
                        local oldCF = Camera.CFrame
                        local aimPos = SilentSettings.AimPoint(closestTarget)
                        local okCam = pcall(function() Camera.CFrame = CFrame.new(oldCF.Position, aimPos) end)
                        if SilentSettings.Debug then
                            pcall(DebugLog, "[Manipulate] cam:", oldCF.Position, "-> aim:", aimPos)
                        end
                        local res = table.pack(oldNamecall(table.unpack(args, 1, args.n)))
                        if okCam then pcall(function() Camera.CFrame = oldCF end) end
                        return table.unpack(res, 1, res.n)
                    end

                    return oldNamecall(table.unpack(args, 1, args.n))
                end
            end
        end

        if self ~= workspace then return oldNamecall(...) end

        if method == "Raycast" then
            local args = { ... }
            local count = select('#', ...)
            local origin, direction = args[2], args[3]
            if IsBulletRay(origin, direction) then
                lastBulletTick = os.clock()
                local usedDir = direction
                local sendN = count
                local wall = false
                local newDir = GetAimDirection(origin, direction.Magnitude)
                if newDir then
                    args[3] = newDir
                    usedDir = newDir
                    if WallShotActive() then
                        local rp = RaycastParams.new()
                        local old = args[4]
                        if typeof(old) == "RaycastParams" then
                            rp.CollisionGroup = old.CollisionGroup
                            rp.RespectCanCollide = old.RespectCanCollide
                            rp.IgnoreWater = old.IgnoreWater
                        end
                        rp.FilterType = Enum.RaycastFilterType.Include
                        rp.FilterDescendantsInstances = { closestChar }
                        args[4] = rp
                        sendN = math.max(count, 4)
                        wall = true
                    end
                end
                setnamecallmethod(method)
                local res = table.pack(oldNamecall(table.unpack(args, 1, sendN)))
                pcall(function()
                    local hit = res[1]
                    local hitPos = nil
                    if typeof(hit) == "RaycastResult" then hitPos = hit.Position end
                    if TracerSettings.Enabled and not TracerSettings.VfxHooked and usedDir.Magnitude >= 200 then
                        TracerSettings.LastHook = os.clock()
                        TracerSettings.LastEvent = TracerSettings.LastHook
                        TracerFromRay(origin, usedDir, hitPos)
                    end
                    if SilentSettings.Debug and direction.Magnitude >= TargetLineSettings.MinRayLength then
                        DebugLog("[Bullet] Raycast origin:", origin, "dir:", direction,
                            "redirected:", newDir ~= nil, "wallshot:", wall,
                            "hit:", hitPos and PathOf(hit.Instance) or "nil", hitPos or "")
                    end
                end)
                return table.unpack(res, 1, res.n)
            end
        elseif method == "FindPartOnRay" or method == "FindPartOnRayWithIgnoreList" or method == "FindPartOnRayWithWhitelist" then
            local args = { ... }
            local count = select('#', ...)
            local ray = args[2]
            if typeof(ray) == "Ray" and IsBulletRay(ray.Origin, ray.Direction) then
                lastBulletTick = os.clock()
                local usedDir = ray.Direction
                local wall = false
                local res
                local newDir = GetAimDirection(ray.Origin, ray.Direction.Magnitude)
                if newDir then
                    usedDir = newDir
                    if WallShotActive() then
                        wall = true
                        setnamecallmethod("FindPartOnRayWithWhitelist")
                        res = table.pack(oldNamecall(self, Ray.new(ray.Origin, newDir), { closestChar }))
                    else
                        args[2] = Ray.new(ray.Origin, newDir)
                        setnamecallmethod(method)
                        res = table.pack(oldNamecall(table.unpack(args, 1, count)))
                    end
                else
                    res = table.pack(oldNamecall(...))
                end
                pcall(function()
                    local hitPart, hitPos = res[1], res[2]
                    if typeof(hitPos) ~= "Vector3" then hitPos = nil end
                    if TracerSettings.Enabled and not TracerSettings.VfxHooked and usedDir.Magnitude >= 200 then
                        TracerSettings.LastHook = os.clock()
                        TracerSettings.LastEvent = TracerSettings.LastHook
                        TracerFromRay(ray.Origin, usedDir, hitPos)
                    end
                    if SilentSettings.Debug and ray.Direction.Magnitude >= TargetLineSettings.MinRayLength then
                        DebugLog("[Bullet] " .. method .. " origin:", ray.Origin, "dir:", ray.Direction,
                            "redirected:", newDir ~= nil, "wallshot:", wall,
                            "hit:", typeof(hitPart) == "Instance" and PathOf(hitPart) or "nil", hitPos or "")
                    end
                end)
                return table.unpack(res, 1, res.n)
            end
        elseif SilentSettings.Debug and type(method) == "string" and string.find(string.lower(method), "cast", 1, true) then

            local now = os.clock()
            if not castLogged[method] or now - castLogged[method] > 2 then
                castLogged[method] = now
                local a2, a3 = select(2, ...), select(3, ...)
                pcall(function() DebugLog("[Cast]", method, Describe(a2, 0), Describe(a3, 0)) end)
            end
        end
        return oldNamecall(...)
    end))
end)

do
local TLGroup = Tabs.Aim:AddLeftGroupbox('Target Line')
TLGroup:AddToggle('TLEnabled', { Text = 'Show Target Line', Default = false, Callback = function(v) TargetLineSettings.Enabled = v end })
end

local tlLines, tlDots = {}, {}

local function GetTlLine(i)
    local l = tlLines[i]
    if l == nil then
        local ok, obj = pcall(function()
            local d = Drawing.new("Line")
            d.Visible = false
            d.Transparency = 1
            return d
        end)
        l = ok and obj or false
        tlLines[i] = l
    end
    return l or nil
end

local function GetTlDot(i)
    local c = tlDots[i]
    if c == nil then
        local ok, obj = pcall(function()
            local d = Drawing.new("Circle")
            d.Visible = false
            d.NumSides = 30
            d.Filled = true
            d.Thickness = 1.5
            d.Transparency = 1
            return d
        end)
        c = ok and obj or false
        tlDots[i] = c
    end
    return c or nil
end

local function ClipSegmentToNear(a, b)
    local cf = Camera.CFrame
    local la, lb = cf:PointToObjectSpace(a), cf:PointToObjectSpace(b)
    local near = -0.1
    if la.Z > near and lb.Z > near then return nil end
    if la.Z > near then
        local t = (near - la.Z) / (lb.Z - la.Z)
        a = cf:PointToWorldSpace(la:Lerp(lb, t))
    elseif lb.Z > near then
        local t = (near - lb.Z) / (la.Z - lb.Z)
        b = cf:PointToWorldSpace(lb:Lerp(la, t))
    end
    return a, b
end

local function ProjectSegment(a, b)
    local ca, cb = ClipSegmentToNear(a, b)
    if not ca then return nil end
    local pa = Camera:WorldToViewportPoint(ca)
    local pb = Camera:WorldToViewportPoint(cb)
    return Vector2.new(pa.X, pa.Y), Vector2.new(pb.X, pb.Y)
end

local function UpdateTargetLine(crosshair)
    local s = TargetLineSettings
    local now = os.clock()
    for i = #BulletShots, 1, -1 do
        if now - BulletShots[i].t > s.Lifetime then table.remove(BulletShots, i) end
    end

    local used = 0
    local function DrawSeg(p1, p2, dotPos, alpha)
        used += 1
        local line, dot = GetTlLine(used), GetTlDot(used)
        if line then
            line.From = p1
            line.To = p2
            line.Color = s.Color
            line.Thickness = s.Thickness
            line.Transparency = alpha
            line.Visible = true
        end
        if dot then
            if dotPos and s.Dot then
                dot.Position = dotPos
                dot.Radius = s.DotRadius
                dot.Color = s.DotColor
                dot.Transparency = alpha
                dot.Visible = true
            else
                dot.Visible = false
            end
        end
    end

    if s.Enabled then
        if s.Source == 'My Bullets' then
            for _, shot in ipairs(BulletShots) do
                if used >= 40 then break end
                local p1, p2 = ProjectSegment(shot.a, shot.b)
                if p1 then
                    local alpha = math.clamp(1 - (now - shot.t) / s.Lifetime, 0.05, 1)
                    local endView = Camera:WorldToViewportPoint(shot.b)
                    DrawSeg(p1, p2, (shot.hit and endView.Z > 0) and p2 or nil, alpha)
                end
            end
        elseif closestTarget then
            local sp, onScreen = Camera:WorldToViewportPoint(closestTarget.Position)
            if onScreen then
                local target = Vector2.new(sp.X, sp.Y)
                DrawSeg(crosshair, target, target, 1)
            end
        end
    end

    for j = used + 1, #tlLines do
        local l = tlLines[j]
        if l then l.Visible = false end
    end
    for j = used + 1, #tlDots do
        local c = tlDots[j]
        if c then c.Visible = false end
    end
end

local ZoomGroup = Tabs.Misc:AddRightGroupbox('Camera')
local NoZoomSettings: any = { Enabled = false, Base = Camera.FieldOfView }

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

pcall(function() RunService:UnbindFromRenderStep("ChigurNoZoomDist") end)
RunService:BindToRenderStep("ChigurNoZoomDist", Enum.RenderPriority.Camera.Value - 1, function()
    if not NoZoomSettings.Enabled then NoZoomSettings.Min = nil return end
    local char = LocalPlayer.Character
    local aiming = (char and char:GetAttribute("RRAiming")) or UserInputService:IsMouseButtonPressed(Enum.UserInputType.MouseButton2)
    if aiming and NoZoomSettings.Min then
        LocalPlayer.CameraMinZoomDistance = NoZoomSettings.Min
        LocalPlayer.CameraMaxZoomDistance = NoZoomSettings.Max
    elseif not aiming then
        NoZoomSettings.Min = LocalPlayer.CameraMinZoomDistance
        NoZoomSettings.Max = LocalPlayer.CameraMaxZoomDistance
    end
end)

local MovementGroup = Tabs.Movement:AddLeftGroupbox('Movement')
local ClimbSettings = { Enabled = false, Speed = 50 }

MovementGroup:AddToggle('ClimbToggle', { Text = 'Wall Climb', Default = false, Callback = function(v) ClimbSettings.Enabled = v end }):AddKeyPicker('ClimbKey', { Default = 'None', SyncToggleState = true, Mode = 'Toggle', Text = 'Wall Climb', NoUI = false })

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

local SlowFallSettings = { Enabled = false, Speed = 10 }

MovementGroup:AddToggle('SlowFallToggle', { Text = 'Slow Fall', Default = false, Callback = function(v) SlowFallSettings.Enabled = v end }):AddKeyPicker('SlowFallKey', { Default = 'None', SyncToggleState = true, Mode = 'Toggle', Text = 'SlowFall', NoUI = false })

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

local FlySettings = { Fly = false, Noclip = false, Speed = 60 }
local noclipChanged = setmetatable({}, { __mode = "k" })

local function RestoreNoclip()
    for part in pairs(noclipChanged) do
        if part.Parent then part.CanCollide = true end
    end
    table.clear(noclipChanged)
end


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

local DJSettings = { Enabled = false, Count = 1, Power = 50 }
local djUsed, djLast = 0, 0

MovementGroup:AddToggle('DJToggle', { Text = 'Double Jump', Default = false, Callback = function(v) DJSettings.Enabled = v; djUsed = 0 end }):AddKeyPicker('DJKey', { Default = 'None', SyncToggleState = true, Mode = 'Toggle', Text = 'Double Jump', NoUI = false })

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

    if SilentSettings.Enabled then
        closestTarget, closestChar = GetClosestPlayer()
    else
        closestTarget, closestChar = nil, nil
    end

    UpdateTargetLine(crosshair)

    local char = LocalPlayer.Character
    local root = char and char:FindFirstChild("HumanoidRootPart")
    cachedRootPos = root and root.Position or nil

    UpdateCrosshair()
    UpdateBacktrack()
end)

local Ext = {}


do
local PH = { On = false, Max = 15, Trigger = 2, Last = 0, Refresh = 0, Count = 0 }
local PHGroup = Tabs.Movement:AddRightGroupbox('Phase Noclip')

local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Exclude
rayParams.IgnoreWater = true
local overlap = OverlapParams.new()
overlap.FilterType = Enum.RaycastFilterType.Exclude

local function refreshFilter(char)
    local list = { char }
    for _, plr in ipairs(Players:GetPlayers()) do
        if plr ~= LocalPlayer and plr.Character then list[#list + 1] = plr.Character end
    end
    rayParams.FilterDescendantsInstances = list
    overlap.FilterDescendantsInstances = list
end

local function isClear(pos)
    local ok, parts = pcall(function()
        return workspace:GetPartBoundsInBox(CFrame.new(pos), Vector3.new(2.2, 4.4, 2.2), overlap)
    end)
    if not ok then return false end
    for _, part in ipairs(parts) do
        if part.CanCollide then return false end
    end
    return true
end

local function hasFloor(pos)
    return workspace:Raycast(pos, Vector3.new(0, -8, 0), rayParams) ~= nil
end

local function findExit(hit, dir, y)
    local d = 0.6
    while d <= PH.Max do
        local pos = Vector3.new(hit.Position.X + dir.X * d, y, hit.Position.Z + dir.Z * d)
        if isClear(pos) and hasFloor(pos) then return pos end
        d = d + 0.5
    end
    return nil
end

PHGroup:AddToggle('PhaseToggle', { Text = 'Phase Noclip', Default = false, Callback = function(v) PH.On = v end }):AddKeyPicker('PhaseKey', { Default = 'None', SyncToggleState = true, Mode = 'Toggle', Text = 'Phase Noclip', NoUI = false })
PHGroup:AddSlider('PhaseMaxThickness', { Text = 'Max Wall Thickness', Default = 15, Min = 2, Max = 40, Rounding = 0, Callback = function(v) PH.Max = v end })
PHGroup:AddSlider('PhaseTrigger', { Text = 'Trigger Distance', Default = 2, Min = 1, Max = 6, Rounding = 1, Callback = function(v) PH.Trigger = v end })
local PHStatus = PHGroup:AddLabel('Status: off', true)
local statusText = ''
local function setStatus(t)
    if t ~= statusText then
        statusText = t
        PHStatus:SetText('Status: ' .. t)
    end
end

Give(RealRunService.Heartbeat:Connect(function()
    if not PH.On then setStatus('off') return end
    local char = LocalPlayer.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    local root = char and char:FindFirstChild("HumanoidRootPart")
    if not hum or not root then setStatus('no character') return end
    if hum.Health <= 0 then setStatus('dead') return end
    if hum.SeatPart then setStatus('seated') return end
    local now = os.clock()
    if now - PH.Last < 0.15 then return end
    local md = hum.MoveDirection
    local flat = Vector3.new(md.X, 0, md.Z)
    if flat.Magnitude < 0.1 then setStatus('waiting for movement keys') return end
    local dir = flat.Unit
    if now - PH.Refresh > 1 then
        PH.Refresh = now
        refreshFilter(char)
    end
    local origin = root.Position
    local hit
    for _, dy in ipairs({ 0, -2 }) do
        local h = workspace:Raycast(origin + Vector3.new(0, dy, 0), dir * PH.Trigger, rayParams)
        if h and h.Instance.CanCollide and math.abs(h.Normal.Y) < 0.6 then hit = h break end
    end
    if not hit then setStatus('no wall ahead, teleports: ' .. PH.Count) return end
    local target = findExit(hit, dir, origin.Y)
    PH.Last = now
    if not target then
        setStatus('no free space behind ' .. hit.Instance.Name .. ' within ' .. PH.Max .. ' studs')
        return
    end
    local rot = root.CFrame - root.CFrame.Position
    local vel = root.AssemblyLinearVelocity
    root.CFrame = CFrame.new(target) * rot
    root.AssemblyLinearVelocity = vel
    PH.Count = PH.Count + 1
    setStatus('went through ' .. hit.Instance.Name .. ', teleports: ' .. PH.Count)
end))
end

do
local JS = { On = false, Range = 4, Side = 1, Applied = nil }
local JSGroup = Tabs.Movement:AddLeftGroupbox('Jitter Strafe')

JSGroup:AddToggle('JitterToggle', { Text = 'Jitter Strafe', Default = false, Callback = function(v) JS.On = v end }):AddKeyPicker('JitterKey', { Default = 'None', SyncToggleState = true, Mode = 'Toggle', Text = 'Jitter Strafe', NoUI = false })
JSGroup:AddSlider('JitterRange', { Text = 'Distance (studs)', Default = 4, Min = 1, Max = 10, Rounding = 1, Callback = function(v) JS.Range = v end })

local function getRoot()
    local char = LocalPlayer.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    local root = char and char:FindFirstChild("HumanoidRootPart")
    if not hum or not root or hum.Health <= 0 or hum.SeatPart then return nil end
    return root
end

local function undo()
    local off = JS.Applied
    if not off then return end
    JS.Applied = nil
    local root = getRoot()
    if root then root.CFrame = root.CFrame - off end
end

pcall(function() RunService:UnbindFromRenderStep("ChigurJitterUndo") end)
RunService:BindToRenderStep("ChigurJitterUndo", Enum.RenderPriority.First.Value, undo)

Give(RealRunService.Heartbeat:Connect(function()
    if not JS.On then undo() return end
    local root = getRoot()
    if not root then JS.Applied = nil return end
    if JS.Applied then return end
    local right = Camera.CFrame.RightVector
    right = Vector3.new(right.X, 0, right.Z)
    if right.Magnitude < 0.01 then return end
    local off = right.Unit * JS.Range * JS.Side
    JS.Side = -JS.Side
    JS.Applied = off
    root.CFrame = root.CFrame + off
end))

Ext[#Ext + 1] = function()
    JS.On = false
    pcall(function() RunService:UnbindFromRenderStep("ChigurJitterUndo") end)
    undo()
end
end

local InvInfo = {}
do
    local cfg
    pcall(function()
        local w = ReplicatedStorage:FindFirstChild("RobRushWeapons")
        local c = w and w:FindFirstChild("Config")
        if c then cfg = require(c) end
    end)
    function InvInfo.pretty(id)
        local s = tostring(id):gsub("_%d+$", ""):gsub("_", " ")
        return (s:gsub("(%a)([%w]*)", function(a, b) return a:upper() .. b end))
    end
    function InvInfo.weapon(id)
        if type(id) ~= "string" or id == "" then return nil end
        local e = type(cfg) == "table" and cfg[id]
        if type(e) == "table" and type(e.name) == "string" then return e.name end
        return InvInfo.pretty(id)
    end
    function InvInfo.loadout(plr)
        local out = {}
        for i = 0, 1 do
            local w = InvInfo.weapon(plr:GetAttribute("RREq_weapon_" .. i))
            if w then out[#out + 1] = w end
        end
        return out
    end
    function InvInfo.items(plr)
        local out = {}
        local inv = plr:GetAttribute("RRInv")
        if type(inv) ~= "string" then return out end
        for entry in string.gmatch(inv, "[^,]+") do
            local id, count = entry:match("^(.-)%*(%d+)$")
            if id then
                out[#out + 1] = { name = InvInfo.pretty(id), count = tonumber(count) or 0 }
            end
        end
        return out
    end
    function InvInfo.host(gui)
        pcall(function() gui.Parent = game:GetService("CoreGui") end)
        if not gui.Parent then
            pcall(function() gui.Parent = (gethui and gethui()) or LocalPlayer:WaitForChild("PlayerGui") end)
        end
        pcall(function() Library:OnUnload(function() pcall(function() gui:Destroy() end) end) end)
    end
end

do
local SoundService = game:GetService("SoundService")
local HF = { Marker = false, Sound = false, Size = 12, Color = Color3.fromRGB(255, 255, 255), HeadColor = Color3.fromRGB(255, 70, 70), Damage = true, Volume = 1, Pitch = 1, File = 'None', Id = '', Warned = false }
local group = Tabs.Weapon:AddRightGroupbox('Hit Feedback')

local files = { 'None' }
pcall(function()
    if type(listfiles) ~= "function" then return end
    if type(isfolder) == "function" and not isfolder("Chigur/sounds") then makefolder("Chigur/sounds") end
    for _, p in ipairs(listfiles("Chigur/sounds")) do
        local n = p:match("([^/\\]+)$")
        local l = n and n:lower()
        if l and (l:sub(-4) == ".mp3" or l:sub(-4) == ".ogg" or l:sub(-4) == ".wav") then files[#files + 1] = n end
    end
end)

HF.Preset = 'None'
local presets = {
    ['Neverlose'] = '139452805868562',
    ['CS:GO Assembly'] = '80803263857916',
    ['Primordial'] = '97511223764004',
    ['osu!'] = '123941247147792',
    ['GameSense'] = '4817809188',
    ['Bubble Pop'] = '119697580657161'
}

local cache = {}
local function soundId()
    if presets[HF.Preset] then return "rbxassetid://" .. presets[HF.Preset] end
    if HF.File ~= 'None' and type(getcustomasset) == "function" then
        if cache[HF.File] then return cache[HF.File] end
        local ok, id = pcall(getcustomasset, "Chigur/sounds/" .. HF.File)
        if ok and id then cache[HF.File] = id return id end
    end
    local raw = HF.Id:gsub("%s", "")
    if raw:match("^%d+$") then return "rbxassetid://" .. raw end
    if raw ~= "" then return raw end
    return nil
end

local function playSound()
    local id = soundId()
    if not id then
        if not HF.Warned then
            HF.Warned = true
            Library:Notify("Hit Sound: pick a preset, a file from workspace/Chigur/sounds or enter a sound ID", 7)
        end
        return
    end
    local s = Instance.new("Sound")
    s.SoundId = id
    s.Volume = HF.Volume
    s.PlaybackSpeed = HF.Pitch
    s.Parent = SoundService
    s:Play()
    task.delay(6, function() pcall(function() s:Destroy() end) end)
end

local gui = Instance.new("ScreenGui")
gui.Name = "ChigurHit"
gui.IgnoreGuiInset = true
gui.ResetOnSpawn = false
gui.DisplayOrder = 9000
InvInfo.host(gui)

local DIAG = { { -1, -1, 45 }, { 1, -1, -45 }, { -1, 1, -45 }, { 1, 1, 45 } }
local function marker(head, dmg)
    local col = head and HF.HeadColor or HF.Color
    local size = HF.Size
    local holder = Instance.new("Frame")
    holder.BackgroundTransparency = 1
    holder.AnchorPoint = Vector2.new(0.5, 0.5)
    holder.Position = UDim2.new(0.5, 0, 0.5, 0)
    holder.Size = UDim2.fromOffset(size * 5, size * 5)
    holder.Parent = gui
    local info = TweenInfo.new(0.4, Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
    for _, d in ipairs(DIAG) do
        local b = Instance.new("Frame")
        b.AnchorPoint = Vector2.new(0.5, 0.5)
        b.BackgroundColor3 = col
        b.BorderSizePixel = 0
        b.Size = UDim2.fromOffset(size * 0.6, 2)
        b.Rotation = d[3]
        b.Position = UDim2.new(0.5, d[1] * size * 0.45, 0.5, d[2] * size * 0.45)
        b.Parent = holder
        TweenService:Create(b, info, { BackgroundTransparency = 1, Position = UDim2.new(0.5, d[1] * size * 0.9, 0.5, d[2] * size * 0.9) }):Play()
    end
    if HF.Damage and type(dmg) == "number" then
        local t = Instance.new("TextLabel")
        t.AnchorPoint = Vector2.new(0.5, 0.5)
        t.BackgroundTransparency = 1
        t.Position = UDim2.new(0.5, 0, 0.5, size * 1.8)
        t.Size = UDim2.fromOffset(80, 20)
        t.Font = Enum.Font.GothamBold
        t.TextSize = 16
        t.TextColor3 = col
        t.TextStrokeTransparency = 0.5
        t.Text = "-" .. math.floor(dmg + 0.5)
        t.Parent = holder
        TweenService:Create(t, TweenInfo.new(0.7, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), { Position = UDim2.new(0.5, 0, 0.5, size * 1.8 + 22), TextTransparency = 1, TextStrokeTransparency = 1 }):Play()
    end
    task.delay(0.8, function() pcall(function() holder:Destroy() end) end)
end

task.spawn(function()
    pcall(function()
        local weapons = ReplicatedStorage:WaitForChild("RobRushWeapons", 10)
        local ev = weapons and weapons:WaitForChild("Combat", 10)
        if not (ev and ev:IsA("RemoteEvent")) then return end
        Give(ev.OnClientEvent:Connect(function(kind, _, dmg, _, part, shooter)
            if kind ~= "hit" or shooter ~= LocalPlayer then return end
            if HF.Marker then marker(part == "head", dmg) end
            if HF.Sound then playSound() end
        end))
    end)
end)

group:AddToggle('HitMarkerToggle', { Text = 'Hit Marker', Default = false, Callback = function(v) HF.Marker = v end })
group:AddLabel('Hit Color'):AddColorPicker('HitColor', { Default = HF.Color, Callback = function(v) HF.Color = v end })
group:AddLabel('Headshot Color'):AddColorPicker('HitHeadColor', { Default = HF.HeadColor, Callback = function(v) HF.HeadColor = v end })
group:AddSlider('HitSize', { Text = 'Marker Size', Default = 12, Min = 6, Max = 30, Rounding = 0, Callback = function(v) HF.Size = v end })
group:AddToggle('HitDamage', { Text = 'Show Damage', Default = true, Callback = function(v) HF.Damage = v end })
group:AddToggle('HitSoundToggle', { Text = 'Hit Sound', Default = false, Callback = function(v) HF.Sound = v end })
group:AddDropdown('HitSoundPreset', { Values = {'None', 'Neverlose', 'CS:GO Assembly', 'Primordial', 'osu!', 'GameSense', 'Bubble Pop'}, Default = 'None', Text = 'Sound Preset', Callback = function(v) HF.Preset = v; HF.Warned = false end })
group:AddDropdown('HitSoundFile', { Values = files, Default = 'None', Text = 'Sound File', Callback = function(v) HF.File = v; HF.Warned = false end })
group:AddInput('HitSoundId', { Default = '', Text = 'Sound ID', Placeholder = 'asset ID (optional)', Callback = function(v) HF.Id = v; HF.Warned = false end })
group:AddSlider('HitSoundVolume', { Text = 'Volume', Default = 1, Min = 0.1, Max = 5, Rounding = 1, Callback = function(v) HF.Volume = v end })
group:AddSlider('HitSoundPitch', { Text = 'Pitch', Default = 1, Min = 0.5, Max = 2, Rounding = 2, Callback = function(v) HF.Pitch = v end })
group:AddButton('Test Hit', function()
    marker(false, 27)
    playSound()
end)
end

do
local IE = { On = false, Dist = 300, Held = true, Loadout = true, Items = 3, Size = 12, Pos = 'Below', LowHighlight = true, LowThreshold = 2 }
local group = Tabs.Visuals:AddLeftGroupbox('Inventory ESP')

local host = Instance.new("Folder")
host.Name = "ChigurInventoryEsp"
InvInfo.host(host)

local cards = {}
local function destroyCard(plr)
    local c = cards[plr]
    if c then
        cards[plr] = nil
        pcall(function() c.gui:Destroy() end)
    end
end

local function newCard()
    local g = Instance.new("BillboardGui")
    g.AlwaysOnTop = true
    g.LightInfluence = 0
    g.ResetOnSpawn = false
    g.Size = UDim2.fromOffset(120, 40)
    local f = Instance.new("Frame")
    f.Size = UDim2.new(1, 0, 1, 0)
    f.BackgroundColor3 = Color3.fromRGB(16, 14, 24)
    f.BackgroundTransparency = 0.25
    f.BorderSizePixel = 0
    f.Parent = g
    local corner = Instance.new("UICorner")
    corner.CornerRadius = UDim.new(0, 6)
    corner.Parent = f
    local stroke = Instance.new("UIStroke")
    stroke.Thickness = 1
    stroke.Color = Library.AccentColor or Color3.fromRGB(184, 64, 47)
    stroke.Transparency = 0.2
    stroke.Parent = f
    local pad = Instance.new("UIPadding")
    pad.PaddingTop = UDim.new(0, 4)
    pad.PaddingBottom = UDim.new(0, 4)
    pad.PaddingLeft = UDim.new(0, 7)
    pad.PaddingRight = UDim.new(0, 7)
    pad.Parent = f
    local list = Instance.new("UIListLayout")
    list.SortOrder = Enum.SortOrder.LayoutOrder
    list.Padding = UDim.new(0, 1)
    list.Parent = f
    g.Parent = host
    return { gui = g, frame = f, stroke = stroke, key = "" }
end

local function render(card, lines)
    for _, ch in ipairs(card.frame:GetChildren()) do
        if ch:IsA("TextLabel") then ch:Destroy() end
    end
    local maxLen = 0
    for i, ln in ipairs(lines) do
        local t = Instance.new("TextLabel")
        t.LayoutOrder = i
        t.BackgroundTransparency = 1
        t.Size = UDim2.new(1, 0, 0, IE.Size + 2)
        t.Font = ln.bold and Enum.Font.GothamBold or Enum.Font.GothamMedium
        t.TextSize = IE.Size
        t.TextColor3 = ln.color
        t.TextXAlignment = Enum.TextXAlignment.Left
        t.Text = ln.text
        t.Parent = card.frame
        if #ln.text > maxLen then maxLen = #ln.text end
    end
    card.gui.Size = UDim2.fromOffset(math.max(96, maxLen * IE.Size * 0.6 + 18), #lines * (IE.Size + 3) + 10)
end

local function lines(plr, char)
    local out = {}
    local acc = Library.AccentColor or Color3.fromRGB(184, 64, 47)
    if IE.Held then
        local held = char:GetAttribute("Weapon")
        local nm = InvInfo.weapon(held)
        if nm and held ~= "Fists" then
            out[#out + 1] = { text = nm, color = acc, bold = true }
        end
    end
    if IE.Loadout then
        local lo = InvInfo.loadout(plr)
        if #lo > 0 then out[#out + 1] = { text = table.concat(lo, " / "), color = Color3.fromRGB(185, 182, 205) } end
    end
    if IE.Items > 0 then
        local items = InvInfo.items(plr)
        table.sort(items, function(a, b)
            local aLow, bLow = a.count <= IE.LowThreshold, b.count <= IE.LowThreshold
            if aLow ~= bLow then return aLow end
            if a.count ~= b.count then return a.count < b.count end
            return a.name < b.name
        end)
        for i = 1, math.min(IE.Items, #items) do
            local it = items[i]
            local low = IE.LowHighlight and it.count <= IE.LowThreshold
            out[#out + 1] = {
                text = it.name .. " x" .. it.count,
                color = low and Color3.fromRGB(255, 90, 90) or Color3.fromRGB(235, 233, 245),
                bold = low,
            }
        end
    end
    return out
end

local acc = 0
Give(RealRunService.Heartbeat:Connect(function(dt)
    acc = acc + dt
    if acc < 0.25 then return end
    acc = 0
    local camPos = Camera.CFrame.Position
    for _, plr in ipairs(Players:GetPlayers()) do
        if plr == LocalPlayer then continue end
        local char = plr.Character
        local root = char and char:FindFirstChild("HumanoidRootPart")
        local ok = IE.On and root and IsAlive(plr) and (root.Position - camPos).Magnitude <= IE.Dist and not TeamCheck.IsTeammate(plr)
        local ls = ok and lines(plr, char) or nil
        if not ls or #ls == 0 then
            destroyCard(plr)
        else
            local card = cards[plr]
            if not card then
                card = newCard()
                cards[plr] = card
            end
            local texts = {}
            for _, l in ipairs(ls) do texts[#texts + 1] = l.text end
            local key = table.concat(texts, "|") .. IE.Size
            if card.key ~= key then
                card.key = key
                render(card, ls)
            end
            card.gui.Adornee = root
            card.gui.MaxDistance = IE.Dist + 25
            card.stroke.Color = Library.AccentColor or card.stroke.Color
            if IE.Pos == 'Above' then
                card.gui.StudsOffset = Vector3.new(0, 3.4, 0)
                card.gui.SizeOffset = Vector2.new(0, 0.5)
            else
                card.gui.StudsOffset = Vector3.new(0, -3.4, 0)
                card.gui.SizeOffset = Vector2.new(0, -0.5)
            end
        end
    end
end))

Give(Players.PlayerRemoving:Connect(destroyCard))

group:AddToggle('InvEspToggle', { Text = 'Inventory ESP', Default = false, Callback = function(v)
    IE.On = v
    if not v then
        for plr in pairs(cards) do destroyCard(plr) end
    end
end }):AddKeyPicker('InvEspKey', { Default = 'None', SyncToggleState = true, Mode = 'Toggle', Text = 'Inventory ESP', NoUI = false })
group:AddToggle('InvEspHeld', { Text = 'Weapon In Hand', Default = true, Callback = function(v) IE.Held = v end })
group:AddToggle('InvEspLoadout', { Text = 'Equipped Weapons', Default = true, Callback = function(v) IE.Loadout = v end })
group:AddSlider('InvEspItems', { Text = 'Items Shown', Default = 3, Min = 0, Max = 8, Rounding = 0, Callback = function(v) IE.Items = math.floor(v) end })
group:AddToggle('InvEspLowHighlight', { Text = 'Highlight Low Items', Default = true, Callback = function(v) IE.LowHighlight = v end })
group:AddSlider('InvEspLowThreshold', { Text = 'Low Count Threshold', Default = 2, Min = 1, Max = 20, Rounding = 0, Callback = function(v) IE.LowThreshold = math.floor(v) end })
group:AddSlider('InvEspDist', { Text = 'Max Distance', Default = 300, Min = 50, Max = 1500, Rounding = 0, Callback = function(v) IE.Dist = v end })
group:AddSlider('InvEspSize', { Text = 'Text Size', Default = 12, Min = 9, Max = 20, Rounding = 0, Callback = function(v) IE.Size = math.floor(v) end })
group:AddDropdown('InvEspPos', { Values = {'Below', 'Above'}, Default = 'Below', Text = 'Position', Callback = function(v) IE.Pos = v end })

Ext[#Ext + 1] = function()
    IE.On = false
    for plr in pairs(cards) do destroyCard(plr) end
end
end

do
local TH = { On = false, Health = true, Weapon = true, Loadout = true, Distance = true, Source = 'Auto', Radius = 90 }
local group = Tabs.Visuals:AddRightGroupbox('Target HUD')

local gui = Instance.new("ScreenGui")
gui.Name = "ChigurTargetHud"
gui.IgnoreGuiInset = true
gui.ResetOnSpawn = false
gui.DisplayOrder = 9500
InvInfo.host(gui)

local MUTED = Color3.fromRGB(150, 147, 175)
local panel = Instance.new("Frame")
panel.Active = false
panel.AutomaticSize = Enum.AutomaticSize.Y
panel.Size = UDim2.fromOffset(250, 10)
panel.Position = UDim2.new(1, -270, 0, 140)
panel.BackgroundColor3 = Color3.fromRGB(20, 18, 30)
panel.BackgroundTransparency = 0.04
panel.BorderSizePixel = 0
panel.Visible = false
panel.Parent = gui
do
    local c = Instance.new("UICorner")
    c.CornerRadius = UDim.new(0, 12)
    c.Parent = panel
    local pad = Instance.new("UIPadding")
    pad.PaddingTop = UDim.new(0, 10)
    pad.PaddingBottom = UDim.new(0, 12)
    pad.PaddingLeft = UDim.new(0, 12)
    pad.PaddingRight = UDim.new(0, 12)
    pad.Parent = panel
    local l = Instance.new("UIListLayout")
    l.SortOrder = Enum.SortOrder.LayoutOrder
    l.Padding = UDim.new(0, 6)
    l.Parent = panel
    local g = Instance.new("UIGradient")
    g.Color = ColorSequence.new(Color3.fromRGB(34, 30, 50), Color3.fromRGB(12, 11, 18))
    g.Rotation = 90
    g.Parent = panel
end
local stroke = Instance.new("UIStroke")
stroke.Thickness = 1.4
stroke.Transparency = 0.25
stroke.Color = Library.AccentColor or Color3.fromRGB(184, 64, 47)
stroke.Parent = panel
local scale = Instance.new("UIScale")
scale.Parent = panel

local accentBar = Instance.new("Frame")
accentBar.LayoutOrder = 0
accentBar.Size = UDim2.new(1, 0, 0, 2)
accentBar.BackgroundColor3 = Library.AccentColor or Color3.fromRGB(184, 64, 47)
accentBar.BorderSizePixel = 0
accentBar.Parent = panel
do
    local c = Instance.new("UICorner")
    c.CornerRadius = UDim.new(1, 0)
    c.Parent = accentBar
    local g = Instance.new("UIGradient")
    g.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(0.25, 0), NumberSequenceKeypoint.new(0.75, 0), NumberSequenceKeypoint.new(1, 1) })
    g.Parent = accentBar
end

local function textLabel(parent, size, font, color, align)
    local t = Instance.new("TextLabel")
    t.BackgroundTransparency = 1
    t.Font = font
    t.TextSize = size
    t.TextColor3 = color
    t.TextXAlignment = align or Enum.TextXAlignment.Left
    t.TextTruncate = Enum.TextTruncate.AtEnd
    t.Text = ""
    t.Parent = parent
    return t
end

local header = Instance.new("Frame")
header.LayoutOrder = 1
header.Size = UDim2.new(1, 0, 0, 42)
header.BackgroundTransparency = 1
header.Parent = panel

local avatar = Instance.new("ImageLabel")
avatar.Size = UDim2.fromOffset(40, 40)
avatar.Position = UDim2.fromOffset(0, 1)
avatar.BackgroundColor3 = Color3.fromRGB(38, 35, 54)
avatar.BorderSizePixel = 0
avatar.Image = ""
avatar.Parent = header
do
    local c = Instance.new("UICorner")
    c.CornerRadius = UDim.new(1, 0)
    c.Parent = avatar
    local st = Instance.new("UIStroke")
    st.Thickness = 1.5
    st.Transparency = 0.3
    st.Color = Library.AccentColor or Color3.fromRGB(184, 64, 47)
    st.Parent = avatar
end

local nameL = textLabel(header, 16, Enum.Font.GothamBold, Color3.fromRGB(240, 238, 250))
nameL.Position = UDim2.fromOffset(50, 3)
nameL.Size = UDim2.new(1, -50, 0, 19)
local subL = textLabel(header, 11, Enum.Font.GothamMedium, MUTED)
subL.Position = UDim2.fromOffset(50, 23)
subL.Size = UDim2.new(1, -50, 0, 14)

local hpBox = Instance.new("Frame")
hpBox.LayoutOrder = 2
hpBox.Size = UDim2.new(1, 0, 0, 28)
hpBox.BackgroundTransparency = 1
hpBox.Parent = panel
local hpKey = textLabel(hpBox, 11, Enum.Font.GothamMedium, MUTED)
hpKey.Size = UDim2.new(0.5, 0, 0, 14)
hpKey.Text = "Health"
local hpVal = textLabel(hpBox, 12, Enum.Font.GothamBold, Color3.fromRGB(240, 238, 250), Enum.TextXAlignment.Right)
hpVal.Position = UDim2.fromScale(0.5, 0)
hpVal.Size = UDim2.new(0.5, 0, 0, 14)

local barBack = Instance.new("Frame")
barBack.Position = UDim2.fromOffset(0, 18)
barBack.Size = UDim2.new(1, 0, 0, 9)
barBack.BackgroundColor3 = Color3.fromRGB(40, 37, 58)
barBack.BorderSizePixel = 0
barBack.Parent = hpBox
local trail = Instance.new("Frame")
trail.Size = UDim2.new(1, 0, 1, 0)
trail.BackgroundColor3 = Color3.fromRGB(255, 255, 255)
trail.BackgroundTransparency = 0.6
trail.BorderSizePixel = 0
trail.Parent = barBack
local barFill = Instance.new("Frame")
barFill.Size = UDim2.new(1, 0, 1, 0)
barFill.BackgroundColor3 = Color3.fromRGB(80, 220, 120)
barFill.BorderSizePixel = 0
barFill.Parent = barBack
do
    for _, f in ipairs({ barBack, trail, barFill }) do
        local c = Instance.new("UICorner")
        c.CornerRadius = UDim.new(1, 0)
        c.Parent = f
    end
    local g = Instance.new("UIGradient")
    g.Rotation = 90
    g.Transparency = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0), NumberSequenceKeypoint.new(1, 0.3) })
    g.Parent = barFill
end

local function makeRow(order, key)
    local f = Instance.new("Frame")
    f.LayoutOrder = order
    f.Size = UDim2.new(1, 0, 0, 16)
    f.BackgroundTransparency = 1
    f.Parent = panel
    local k = textLabel(f, 12, Enum.Font.GothamMedium, MUTED)
    k.Size = UDim2.new(0.3, 0, 1, 0)
    k.Text = key
    local v = textLabel(f, 12, Enum.Font.GothamBold, Color3.fromRGB(240, 238, 250), Enum.TextXAlignment.Right)
    v.Position = UDim2.fromScale(0.3, 0)
    v.Size = UDim2.new(0.7, 0, 1, 0)
    return f, v
end
local distF, distV = makeRow(3, "Distance")
local roleF, roleV = makeRow(4, "Role")
local weapF, weapV = makeRow(5, "Weapon")
local loadF, loadV = makeRow(6, "Loadout")

local thumbs, curPlr, lastR = {}, nil, 1
local function setAvatar(plr)
    local id = plr.UserId
    if thumbs[id] then
        avatar.Image = thumbs[id]
        return
    end
    avatar.Image = ""
    task.spawn(function()
        local ok, img = pcall(function()
            return Players:GetUserThumbnailAsync(id, Enum.ThumbnailType.HeadShot, Enum.ThumbnailSize.Size100x100)
        end)
        if ok and img then
            thumbs[id] = img
            if curPlr == plr then avatar.Image = img end
        end
    end)
end

local function setHealth(r, instant)
    local goal = UDim2.new(r, 0, 1, 0)
    if instant then
        barFill.Size = goal
        trail.Size = goal
    else
        if r ~= lastR then
            TweenService:Create(barFill, TweenInfo.new(0.15, Enum.EasingStyle.Quad), { Size = goal }):Play()
            if r > lastR then
                trail.Size = goal
            else
                TweenService:Create(trail, TweenInfo.new(0.5, Enum.EasingStyle.Quad, Enum.EasingDirection.Out, 0, false, 0.3), { Size = goal }):Play()
            end
        end
    end
    lastR = r
end

local active, startPos, startMouse = false, nil, nil
Give(panel.InputBegan:Connect(function(i)
    if i.UserInputType ~= Enum.UserInputType.MouseButton1 or not Library.Toggled then return end
    active, startPos, startMouse = true, panel.Position, i.Position
end))
Give(UserInputService.InputChanged:Connect(function(i)
    if not active or i.UserInputType ~= Enum.UserInputType.MouseMovement then return end
    local d = i.Position - startMouse
    panel.Position = UDim2.new(startPos.X.Scale, startPos.X.Offset + d.X, startPos.Y.Scale, startPos.Y.Offset + d.Y)
end))
Give(UserInputService.InputEnded:Connect(function(i)
    if i.UserInputType == Enum.UserInputType.MouseButton1 then active = false end
end))

local function pick()
    if TH.Source == 'Auto' and SilentSettings.Enabled and closestChar and closestChar.Parent then
        local p = Players:GetPlayerFromCharacter(closestChar)
        if p then return p end
    end
    local center = Vector2.new(Camera.ViewportSize.X / 2, Camera.ViewportSize.Y / 2)
    local best, bestD = nil, TH.Radius
    for _, plr in ipairs(Players:GetPlayers()) do
        if plr ~= LocalPlayer and IsAlive(plr) and not TeamCheck.IsTeammate(plr) then
            local part = plr.Character:FindFirstChild("HumanoidRootPart")
            if part then
                local sp, on = Camera:WorldToViewportPoint(part.Position)
                if on then
                    local d = (Vector2.new(sp.X, sp.Y) - center).Magnitude
                    if d < bestD and PenetrateSettings.CanSee(part, plr.Character) then best, bestD = plr, d end
                end
            end
        end
    end
    return best
end

local acc = 0
Give(RealRunService.Heartbeat:Connect(function(dt)
    acc = acc + dt
    if acc < 0.1 then return end
    acc = 0
    if not TH.On then panel.Visible = false return end
    local accent = Library.AccentColor or stroke.Color
    stroke.Color = accent
    accentBar.BackgroundColor3 = accent
    local plr = pick()
    if not plr then
        curPlr = nil
        panel.Visible = Library.Toggled == true
        avatar.Image = ""
        nameL.Text = "No target"
        subL.Text = "Drag me while the menu is open"
        hpBox.Visible = false
        distF.Visible = false
        roleF.Visible = false
        weapF.Visible = false
        loadF.Visible = false
        return
    end
    panel.Visible = true
    local changed = curPlr ~= plr
    if changed then
        curPlr = plr
        setAvatar(plr)
    end
    local char = plr.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    local root = char and char:FindFirstChild("HumanoidRootPart")
    nameL.Text = plr.DisplayName ~= plr.Name and plr.DisplayName or plr.Name
    subL.Text = "@" .. plr.Name
    hpBox.Visible = TH.Health and hum ~= nil
    if hpBox.Visible then
        local r = math.clamp(hum.Health / math.max(hum.MaxHealth, 1), 0, 1)
        hpVal.Text = math.floor(hum.Health) .. " / " .. math.floor(hum.MaxHealth)
        local col
        if r < 0.5 then
            col = Color3.fromRGB(235, 70, 70):Lerp(Color3.fromRGB(245, 205, 70), r * 2)
        else
            col = Color3.fromRGB(245, 205, 70):Lerp(Color3.fromRGB(80, 220, 120), (r - 0.5) * 2)
        end
        barFill.BackgroundColor3 = col
        setHealth(r, changed)
    end
    distF.Visible = TH.Distance and root ~= nil
    if distF.Visible then
        distV.Text = math.floor((root.Position - Camera.CFrame.Position).Magnitude) .. " studs"
    end
    local role = plr:GetAttribute("RRRole")
    roleF.Visible = type(role) == "string" and role ~= ""
    if roleF.Visible then
        roleV.Text = role
        local okC, rc = pcall(TeamCheck.RoleColor, plr, BoxSettings)
        roleV.TextColor3 = okC and typeof(rc) == "Color3" and rc or Color3.fromRGB(240, 238, 250)
    end
    local held = InvInfo.weapon(char and char:GetAttribute("Weapon"))
    weapF.Visible = TH.Weapon and held ~= nil
    if weapF.Visible then weapV.Text = held end
    local lo = InvInfo.loadout(plr)
    loadF.Visible = TH.Loadout and #lo > 0
    if loadF.Visible then loadV.Text = table.concat(lo, " / ") end
end))

group:AddToggle('TargetHudToggle', { Text = 'Target HUD', Default = false, Callback = function(v) TH.On = v end }):AddKeyPicker('TargetHudKey', { Default = 'None', SyncToggleState = true, Mode = 'Toggle', Text = 'Target HUD', NoUI = false })
group:AddDropdown('TargetHudSource', { Values = {'Auto', 'Crosshair'}, Default = 'Auto', Text = 'Target Source', Callback = function(v) TH.Source = v end })
group:AddSlider('TargetHudRadius', { Text = 'Crosshair Radius', Default = 90, Min = 20, Max = 300, Rounding = 0, Callback = function(v) TH.Radius = v end })
group:AddToggle('TargetHudHealth', { Text = 'Show Health', Default = true, Callback = function(v) TH.Health = v end })
group:AddToggle('TargetHudWeapon', { Text = 'Show Weapon', Default = true, Callback = function(v) TH.Weapon = v end })
group:AddToggle('TargetHudLoadout', { Text = 'Show Loadout', Default = true, Callback = function(v) TH.Loadout = v end })
group:AddToggle('TargetHudDistance', { Text = 'Show Distance', Default = true, Callback = function(v) TH.Distance = v end })
group:AddSlider('TargetHudScale', { Text = 'Scale', Default = 1, Min = 0.6, Max = 1.6, Rounding = 2, Callback = function(v) scale.Scale = v end })
group:AddLabel('Drag the panel while the menu is open', true)

Ext[#Ext + 1] = function()
    TH.On = false
    panel.Visible = false
end
end

do
local BH = { On = false }
local group = Tabs.Movement:AddLeftGroupbox('Bunny Hop')
group:AddToggle('BhopToggle', { Text = 'Bunny Hop', Default = false, Callback = function(v) BH.On = v end }):AddKeyPicker('BhopKey', { Default = 'None', SyncToggleState = true, Mode = 'Toggle', Text = 'Bunny Hop', NoUI = false })
group:AddLabel('Hold Space to keep jumping', true)

Give(RealRunService.Heartbeat:Connect(function()
    if not BH.On or Library.Toggled then return end
    if not UserInputService:IsKeyDown(Enum.KeyCode.Space) or UserInputService:GetFocusedTextBox() then return end
    local char = LocalPlayer.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    if not hum or hum.Health <= 0 or hum.SeatPart then return end
    if hum.FloorMaterial ~= Enum.Material.Air then
        hum:ChangeState(Enum.HumanoidStateType.Jumping)
    end
end))

Ext[#Ext + 1] = function() BH.On = false end
end

do
local AA = { On = false }
local group = Tabs.Misc:AddLeftGroupbox('Anti-AFK')
group:AddToggle('AntiAfkToggle', { Text = 'Anti-AFK', Default = false, Callback = function(v) AA.On = v end })

local VirtualUser = game:GetService("VirtualUser")
Give(LocalPlayer.Idled:Connect(function()
    if not AA.On then return end
    pcall(function()
        VirtualUser:CaptureController()
        VirtualUser:ClickButton2(Vector2.new())
    end)
end))

Ext[#Ext + 1] = function() AA.On = false end
end

do
local NF = { Enabled = false, MaxFall = 40, SoftLand = 12, GroundCheck = 10, CapExit = true, ExitCap = 30, ExitWindow = 1.5, Log = false, CarExit = true }
local NFGroup = Tabs.Movement:AddRightGroupbox('No Fall Damage')

NFGroup:AddToggle('NFCarExit', { Text = 'Safe Car Exit', Default = true, Callback = function(v) NF.CarExit = v end })
NFGroup:AddToggle('NFToggle', { Text = 'Enable No Fall Damage', Default = false, Callback = function(v) NF.Enabled = v end }):AddKeyPicker('NFKey', { Default = 'None', SyncToggleState = true, Mode = 'Toggle', Text = 'No Fall Damage', NoUI = false })

local lastSeat, exitAt, lastHealth = nil, -math.huge, nil
local rp = RaycastParams.new()
rp.FilterType = Enum.RaycastFilterType.Exclude
local rpChar = nil

Give(RunService.Heartbeat:Connect(function(dt)
    local char = LocalPlayer.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    local root = char and char:FindFirstChild("HumanoidRootPart")
    if not hum or not root or hum.Health <= 0 then
        lastSeat, lastHealth = nil, nil
        return
    end

    local seat = hum.SeatPart
    if lastSeat and not seat then exitAt = os.clock() end
    lastSeat = seat

    if NF.Log and lastHealth and hum.Health < lastHealth - 0.01 then
        DebugLog("[FallProbe] health", lastHealth, "->", hum.Health, "state:", hum:GetState().Name,
            "vel:", root.AssemblyLinearVelocity, "sinceCarExit:", os.clock() - exitAt)
    end
    lastHealth = hum.Health

    if not NF.Enabled or seat then return end

    local vel = root.AssemblyLinearVelocity
    local new = vel

    if NF.CapExit and os.clock() - exitAt < NF.ExitWindow then
        local h = Vector3.new(vel.X, 0, vel.Z)
        if h.Magnitude > NF.ExitCap then
            h = h.Unit * NF.ExitCap
            new = Vector3.new(h.X, new.Y, h.Z)
        end
    end

    if hum.FloorMaterial == Enum.Material.Air then
        if new.Y < -NF.MaxFall then new = Vector3.new(new.X, -NF.MaxFall, new.Z) end
        if new.Y < -NF.SoftLand then
            if rpChar ~= char then
                rp.FilterDescendantsInstances = { char }
                rpChar = char
            end
            local reach = NF.GroundCheck + (-new.Y) * dt * 2
            if workspace:Raycast(root.Position, Vector3.new(0, -reach, 0), rp) then
                new = Vector3.new(new.X, -NF.SoftLand, new.Z)
            end
        end
    end

    if new ~= vel then root.AssemblyLinearVelocity = new end
end))

local fallEvent, fallFolder
pcall(function()
    fallFolder = ReplicatedStorage:FindFirstChild("RobRushCharacter")
    fallEvent = fallFolder and fallFolder:FindFirstChild("FallEvent")
end)
if fallEvent and hookmetamethod and getnamecallmethod then

    NF.SafeDrop = 22
    local function refreshDrop()
        NF.SafeDrop = fallFolder:GetAttribute("FallSafeDrop") or 22
    end
    pcall(refreshDrop)
    Give(fallFolder:GetAttributeChangedSignal("FallSafeDrop"):Connect(function() pcall(refreshDrop) end))
    local carsFolder = ReplicatedStorage:FindFirstChild("RobRushCars")
    local carAction = carsFolder and carsFolder:FindFirstChild("CarAction")
    local refire = false
    local oldNF: any
    local wrapNF: any = newcclosure or function(f) return f end
    oldNF = hookmetamethod(game, "__namecall", wrapNF(function(self, ...)
        if NF.Enabled and NF.CarExit and carAction and self == carAction and not refire and getnamecallmethod() == "FireServer" then
            local kind, car, flag = ...
            if kind == "exit" and flag == true then
                task.delay(0.8, function()
                    local char = LocalPlayer.Character
                    local hum = char and char:FindFirstChildOfClass("Humanoid")
                    if hum and hum.SeatPart then
                        refire = true
                        pcall(function() carAction:FireServer(kind, car, flag) end)
                        refire = false
                    end
                end)
                return oldNF(self, kind, car, false)
            end
        end
        if NF.Enabled and self == fallEvent and getnamecallmethod() == "FireServer" then
            local speed = ...
            if type(speed) == "number" then
                local safe = math.sqrt(2 * workspace.Gravity * NF.SafeDrop)
                if speed > safe * 0.95 then
                    return oldNF(self, safe * 0.95, select(2, ...))
                end
            end
        end
        return oldNF(self, ...)
    end))
end

Ext[#Ext + 1] = function()
    NF.Enabled, NF.Log = false, false
end
end

local MoveSettings  = { Speed = false, SpeedValue = 50, Burst = true, BurstOn = 1, BurstOff = 1 }
local speedPhaseStart = tick()

MovementGroup:AddToggle('SpeedToggle', { Text = 'Speedhack', Default = false, Callback = function(v)
    MoveSettings.Speed = v
    speedPhaseStart = tick()
end }):AddKeyPicker('SpeedKey', { Default = 'None', SyncToggleState = true, Mode = 'Toggle', Text = 'Speedhack', NoUI = false })
MovementGroup:AddSlider('SpeedValueSlider', { Text = 'Speed Value', Default = 50, Min = 16, Max = 300, Rounding = 0, Callback = function(v) MoveSettings.SpeedValue = v end })
MovementGroup:AddToggle('SpeedBurstToggle', { Text = 'Burst Mode (pulse)', Default = true, Callback = function(v)
    MoveSettings.Burst = v
    speedPhaseStart = tick()
end })

RunService.Heartbeat:Connect(function()
    if not MoveSettings.Speed then return end
    local char = LocalPlayer.Character
    local hum = char and char:FindFirstChildOfClass("Humanoid")
    local root = char and char:FindFirstChild("HumanoidRootPart")
    if not hum or not root or hum.Health <= 0 or hum.SeatPart then return end

    local dir = hum.MoveDirection
    if dir.Magnitude < 0.1 then
        speedPhaseStart = tick()
        return
    end
    if MoveSettings.Burst then
        local cycle = MoveSettings.BurstOn + MoveSettings.BurstOff
        local t = (tick() - speedPhaseStart) % cycle
        if t < MoveSettings.BurstOff then return end
    end
    local vel = root.AssemblyLinearVelocity
    root.AssemblyLinearVelocity = Vector3.new(dir.X * MoveSettings.SpeedValue, vel.Y, dir.Z * MoveSettings.SpeedValue)
end)

do
local O = { terrainSaved = false :: any, On = {}, anyOn = 0, saved = setmetatable({}, { __mode = "k" }), gcOn = false, gcEvery = 60, gcLast = os.clock() }

function O.inChar(inst)
    local p, depth = inst.Parent, 0
    while p and p ~= workspace and depth < 8 do
        if p:FindFirstChildOfClass("Humanoid") then return true end
        p = p.Parent
        depth += 1
    end
    return false
end

O.rules = {
    Trails = function(i)
        if i:IsA("Trail") or i:IsA("Beam") then return "Enabled", false end
    end,
    PostFx = function(i)
        if i:IsA("PostEffect") or i:IsA("Clouds") then return "Enabled", false end
        if i:IsA("Atmosphere") then return "Density", 0 end
    end,
    Decals = function(i)
        if (i:IsA("Decal") or i:IsA("Texture")) and not O.inChar(i) then return "Transparency", 1 end
    end,
    PartShadows = function(i)
        if i:IsA("BasePart") and i.CastShadow then return "CastShadow", false end
    end,
    Plastic = function(i)
        if i:IsA("BasePart") and not i:IsA("Terrain") and i.Material ~= Enum.Material.Plastic and not O.inChar(i) then
            return "Material", Enum.Material.Plastic
        end
    end,
}

function O.apply(name, inst)
    if name ~= "PostFx" then
        local cam = workspace.CurrentCamera
        if cam and inst:IsDescendantOf(cam) then return end
    end
    local prop, value = O.rules[name](inst)
    if not prop then return end
    local t = O.saved[inst]
    if not t then
        t = {}
        O.saved[inst] = t
    end
    if not t[name] then t[name] = { prop, inst[prop] } end
    inst[prop] = value
end

function O.scan(name)
    task.spawn(function()
        local roots = (name == "PostFx") and { Lighting, workspace } or { workspace }
        for _, root in ipairs(roots) do
            local list = root:GetDescendants()
            for idx, inst in ipairs(list) do
                if not O.On[name] then return end
                pcall(O.apply, name, inst)
                if idx % 1500 == 0 then task.wait() end
            end
        end
    end)
end

function O.revert(name)
    for inst, t in pairs(O.saved) do
        local e = t[name]
        if e then
            t[name] = nil
            pcall(function() inst[e[1]] = e[2] end)
        end
    end
end

function O.set(name, v)
    if (O.On[name] or false) == v then return end
    O.On[name] = v
    O.anyOn += v and 1 or -1
    if v then O.scan(name) else O.revert(name) end
end

function O.added(inst)
    if O.anyOn <= 0 then return end
    for name, on in pairs(O.On) do
        if on then pcall(O.apply, name, inst) end
    end
end
Give(workspace.DescendantAdded:Connect(O.added))
Give(Lighting.DescendantAdded:Connect(O.added))

function O.terrain(v)
    local T = workspace:FindFirstChildOfClass("Terrain")
    if not T then return end
    if v then
        if not O.terrainSaved then
            local s = {}
            for _, p in ipairs({ "WaterWaveSize", "WaterWaveSpeed", "WaterReflectance", "Decoration" }) do
                local ok, val = pcall(function() return T[p] end)
                if ok then s[p] = val end
            end
            O.terrainSaved = s
        end
        for _, p in ipairs({ "WaterWaveSize", "WaterWaveSpeed", "WaterReflectance" }) do pcall(function() T[p] = 0 end) end
        if not pcall(function() T.Decoration = false end) and sethiddenproperty then pcall(sethiddenproperty, T, "Decoration", false) end
    elseif O.terrainSaved then
        for p, val in pairs(O.terrainSaved) do
            if not pcall(function() T[p] = val end) and sethiddenproperty then pcall(sethiddenproperty, T, p, val) end
        end
        O.terrainSaved = nil
    end
end

function O.clean()
    local ok, err = pcall(function()
        local cg: any = rawget(getfenv(), "collectgarbage") or collectgarbage
        local before = cg("count")
        cg("collect")
        local after = cg("count")
        Library:Notify(string.format("Memory: %.0f MB -> %.0f MB", before / 1024, after / 1024), 3)
    end)
    if not ok then Library:Notify("Clean Memory is not supported here: " .. tostring(err), 5) end
end

OptimizeGroup:AddToggle('OptPostFx', { Text = 'Disable Post Effects / Sky', Default = false, Callback = function(v) O.set("PostFx", v) end })
OptimizeGroup:AddToggle('OptTrails', { Text = 'Remove Trails & Beams', Default = false, Callback = function(v) O.set("Trails", v) end })
OptimizeGroup:AddToggle('OptDecals', { Text = 'Hide Textures & Decals', Default = false, Callback = function(v) O.set("Decals", v) end })
OptimizeGroup:AddToggle('OptShadows', { Text = 'Disable Part Shadows', Default = false, Callback = function(v) O.set("PartShadows", v) end })
OptimizeGroup:AddToggle('OptTerrain', { Text = 'Simple Terrain & Water', Default = false, Callback = function(v) O.terrain(v) end })
OptimizeGroup:AddToggle('OptRender3D', { Text = 'Disable 3D Rendering (AFK)', Default = false, Callback = function(v)
    pcall(function() RealRunService:Set3dRenderingEnabled(not v) end)
end })
OptimizeGroup:AddSlider('OptWorldEspHz', { Text = 'World ESP Update Rate (Hz)', Default = 60, Min = 5, Max = 60, Rounding = 0, Callback = function(v)
    WorldSettings.Interval = (v >= 60) and 0 or (1 / v)
end })
OptimizeGroup:AddToggle('OptAutoGC', { Text = 'Auto Clean Memory', Default = false, Callback = function(v)
    O.gcOn = v
    O.gcLast = os.clock()
end })
OptimizeGroup:AddButton('Clean Memory Now', function() O.clean() end)

Give(RunService.Heartbeat:Connect(function()
    if not O.gcOn then return end
    local now = os.clock()
    if now - O.gcLast >= O.gcEvery then
        O.gcLast = now
        pcall(O.clean)
    end
end))

Ext[#Ext + 1] = function()
    O.gcOn = false
    for name in pairs(O.rules) do
        O.On[name] = false
        O.revert(name)
    end
    O.anyOn = 0
    pcall(O.terrain, false)
    pcall(function() RealRunService:Set3dRenderingEnabled(true) end)
end
end

do
local CM = { Enabled = false, Id = "138151705692565", Scale = 1, HideOriginal = true }
local current, template, templateId = nil, nil, nil
local hidden = {}
local busy, pending, token = false, false, 0

local function normalizeId(text)
    local digits = tostring(text or ""):match("%d+")
    return digits and ("rbxassetid://" .. digits) or nil
end

local function Remove()
    if current then pcall(function() current:Destroy() end) end
    current = nil
    for inst, t in pairs(hidden) do
        pcall(function() inst.Transparency = t end)
    end
    table.clear(hidden)
end

local function hideOriginal(char)
    for _, p in ipairs(char:GetDescendants()) do
        if (p:IsA("BasePart") or p:IsA("Decal") or p:IsA("Texture"))
            and p.Name ~= "HumanoidRootPart" and not (current and p:IsDescendantOf(current)) then
            if hidden[p] == nil then hidden[p] = p.Transparency end
            p.Transparency = 1
        end
    end
end

local function doApply()
    Remove()
    if not CM.Enabled then return end
    local char = LocalPlayer.Character
    local hrp = char and char:FindFirstChild("HumanoidRootPart")
    if not hrp then return end
    local id = normalizeId(CM.Id)
    if not id then Library:Notify("Custom Model: type an asset id first", 4) return end

    if not template or templateId ~= id then
        local ok, objs = pcall(function() return game:GetObjects(id) end)
        if not ok or type(objs) ~= "table" or not objs[1] then
            Library:Notify("Custom Model: could not load " .. id .. (ok and "" or (" (" .. tostring(objs) .. ")")), 6)
            return
        end
        template, templateId = objs[1], id
    end

    local model = template:Clone()
    if not model:IsA("Model") then
        local wrap = Instance.new("Model")
        model.Parent = wrap
        if model:IsA("BasePart") then wrap.PrimaryPart = model end
        model = wrap
    end
    for _, d in ipairs(model:GetDescendants()) do
        if d:IsA("LuaSourceContainer") then d:Destroy() end
    end
    if not model.PrimaryPart then
        for _, v in ipairs(model:GetDescendants()) do
            if v:IsA("BasePart") then model.PrimaryPart = v break end
        end
    end
    if not model.PrimaryPart then
        model:Destroy()
        Library:Notify("Custom Model: the asset has no parts", 5)
        return
    end

    for _, part in ipairs(model:GetDescendants()) do
        if part:IsA("BasePart") then

            part.Anchored = true
            part.CanCollide = false
            part.CanQuery = false
            part.CanTouch = false
            part.Massless = true
        end
    end
    model.Name = "ChigurCustomModel"
    model.Parent = char
    pcall(function() model:ScaleTo(CM.Scale) end)
    model:PivotTo(hrp.CFrame)
    for _, part in ipairs(model:GetDescendants()) do
        if part:IsA("BasePart") then
            part.Anchored = false
            part.CanCollide = false
            part.CanQuery = false
            part.CanTouch = false
            part.Massless = true
            local weld = Instance.new("WeldConstraint")
            weld.Part0 = hrp
            weld.Part1 = part
            weld.Parent = part
        end
    end
    current = model
    if CM.HideOriginal then hideOriginal(char) end
end

local function Apply()
    if busy then pending = true return end
    busy = true
    task.spawn(function()
        repeat
            pending = false
            local ok, err = pcall(doApply)
            if not ok then Library:Notify("Custom Model: " .. tostring(err), 6) end
        until not pending
        busy = false
    end)
end

local function Schedule()
    if not CM.Enabled then return end
    token += 1
    local mine = token
    task.delay(0.6, function()
        if mine == token then Apply() end
    end)
end

local CMGroup = Tabs.Visuals:AddRightGroupbox('Custom Model')
CMGroup:AddToggle('CMEnabled', { Text = 'Enable Custom Model', Default = false, Callback = function(v)
    CM.Enabled = v
    token += 1
    if v then Apply() else Remove() end
end })
CMGroup:AddInput('CMAssetId', { Default = '138151705692565', Text = 'Asset ID', Placeholder = 'number or rbxassetid://...', Callback = function(v)
    CM.Id = v
    Schedule()
end })
CMGroup:AddSlider('CMScale', { Text = 'Scale', Default = 1, Min = 0.1, Max = 10, Rounding = 2, Callback = function(v)
    CM.Scale = v
    Schedule()
end })
CMGroup:AddToggle('CMHideOriginal', { Text = 'Hide Original Character', Default = true, Callback = function(v)
    CM.HideOriginal = v
    Schedule()
end })

Give(LocalPlayer.CharacterAdded:Connect(function()
    if CM.Enabled then
        task.wait(1)
        Apply()
    end
end))

local lastHide, lastNC = 0, 0
Give(RunService.Heartbeat:Connect(function()
    if not (CM.Enabled and current) then return end
    local now = os.clock()

    if now - lastNC >= 0.25 then
        lastNC = now
        for _, p in ipairs(current:GetDescendants()) do
            if p:IsA("BasePart") and (p.CanCollide or p.CanQuery or p.CanTouch) then
                p.CanCollide, p.CanQuery, p.CanTouch = false, false, false
            end
        end
    end
    if not CM.HideOriginal then return end
    if now - lastHide < 1 then return end
    lastHide = now
    local char = LocalPlayer.Character
    if char and current.Parent == char then hideOriginal(char) end
end))

Ext[#Ext + 1] = function()
    CM.Enabled = false
    token += 1
    Remove()
end
end

local WorldTab = Tabs.World:AddLeftGroupbox('Lighting Settings')

local LightingO = NewLightOverride(false)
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
LightingO.t0 = os.clock()
LightingO.touch = function()
    if os.clock() - (LightingO.t0 or 0) < 4 then return end
    local t = Library.Toggles and Library.Toggles['LightingChangerToggle']
    if t and not t.Value then t:SetValue(true) end
end

WorldTab:AddToggle('LightingChangerToggle', { Text = 'Lighting changer', Default = false, Callback = function(v) LightingO:Set(v) end })
WorldTab:AddLabel('Ambient'):AddColorPicker('LightingAmbient', { Default = LV.Ambient, Callback = function(v) LV.Ambient = v; LightingO.touch() end })
WorldTab:AddLabel('Outdoor Ambient'):AddColorPicker('LightingOutdoor', { Default = LV.OutdoorAmbient, Callback = function(v) LV.OutdoorAmbient = v; LightingO.touch() end })
WorldTab:AddSlider('LightingBrightness', { Text = 'Brightness', Default = math.clamp(LV.Brightness, -5, 15), Min = -5, Max = 15, Rounding = 2, Callback = function(v) LV.Brightness = v; LightingO.touch() end })
WorldTab:AddLabel('ColorShift Bottom'):AddColorPicker('LightingCSB', { Default = LV.ColorShift_Bottom, Callback = function(v) LV.ColorShift_Bottom = v; LightingO.touch() end })
WorldTab:AddLabel('ColorShift Top'):AddColorPicker('LightingCST', { Default = LV.ColorShift_Top, Callback = function(v) LV.ColorShift_Top = v; LightingO.touch() end })
WorldTab:AddToggle('LightingShadows', { Text = 'Global Shadows', Default = LV.GlobalShadows, Callback = function(v) LV.GlobalShadows = v; LightingO.touch() end })
WorldTab:AddLabel('Fog Color'):AddColorPicker('LightingFogColor', { Default = LV.FogColor, Callback = function(v) LV.FogColor = v; LightingO.touch() end })
WorldTab:AddSlider('LightingFogEnd', { Text = 'Fog End', Default = math.clamp(LV.FogEnd, 0, 100000), Min = 0, Max = 100000, Rounding = 0, Callback = function(v) LV.FogEnd = v; LightingO.touch() end })
WorldTab:AddSlider('LightingFogStart', { Text = 'Fog Start', Default = math.clamp(LV.FogStart, 0, 100000), Min = 0, Max = 100000, Rounding = 0, Callback = function(v) LV.FogStart = v; LightingO.touch() end })
WorldTab:AddSlider('LightingClockTime', { Text = 'Clock Time', Default = math.clamp(LV.ClockTime, 0, 24), Min = 0, Max = 24, Rounding = 1, Callback = function(v) LV.ClockTime = v; LightingO.touch() end })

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
AtmoO.t0 = os.clock()
AtmoO.touch = function()
    if os.clock() - AtmoO.t0 < 4 then return end
    local t = Library.Toggles and Library.Toggles['AtmosphereChangerToggle']
    if t and not t.Value then t:SetValue(true) end
end

WorldTab2:AddToggle('AtmosphereChangerToggle', { Text = 'Atmosphere changer', Default = false, Callback = function(v) AtmoO:Set(v) end })
WorldTab2:AddSlider('AtmosphereDensity', { Text = 'Density', Default = 0.28, Min = 0, Max = 1, Rounding = 2, Callback = function(v) AV.Density = v; AtmoO.touch() end })
WorldTab2:AddSlider('AtmosphereOffset', { Text = 'Offset', Default = AV.Offset, Min = 0, Max = 1, Rounding = 2, Callback = function(v) AV.Offset = v; AtmoO.touch() end })
WorldTab2:AddLabel('Atmosphere Color'):AddColorPicker('AtmosphereColor', { Default = AV.Color, Callback = function(v) AV.Color = v; AtmoO.touch() end })
WorldTab2:AddLabel('Atmosphere Decay'):AddColorPicker('AtmosphereDecay', { Default = AV.Decay, Callback = function(v) AV.Decay = v; AtmoO.touch() end })
WorldTab2:AddSlider('AtmosphereGlare', { Text = 'Glare', Default = AV.Glare, Min = 0, Max = 1, Rounding = 2, Callback = function(v) AV.Glare = v; AtmoO.touch() end })
WorldTab2:AddSlider('AtmosphereHaze', { Text = 'Haze', Default = AV.Haze, Min = 0, Max = 10, Rounding = 2, Callback = function(v) AV.Haze = v; AtmoO.touch() end })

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
BloomO.t0 = os.clock()
BloomO.touch = function()
    if os.clock() - BloomO.t0 < 4 then return end
    local t = Library.Toggles and Library.Toggles['BloomChangerToggle']
    if t and not t.Value then t:SetValue(true) end
end

WorldTab2:AddToggle('BloomChangerToggle', { Text = 'Bloom changer', Default = false, Callback = function(v) BloomO:Set(v) end })
WorldTab2:AddToggle('BloomEnabled', { Text = 'Bloom Enabled', Default = true, Callback = function(v) BV.Enabled = v; BloomO.touch() end })
WorldTab2:AddSlider('BloomIntensity', { Text = 'Intensity', Default = 1, Min = 0, Max = 5, Rounding = 2, Callback = function(v) BV.Intensity = v; BloomO.touch() end })
WorldTab2:AddSlider('BloomSize', { Text = 'Size', Default = BV.Size, Min = 0, Max = 256, Rounding = 0, Callback = function(v) BV.Size = v; BloomO.touch() end })
WorldTab2:AddSlider('BloomThreshold', { Text = 'Threshold', Default = BV.Threshold, Min = 0, Max = 5, Rounding = 2, Callback = function(v) BV.Threshold = v; BloomO.touch() end })

do
local MenuGroup = Tabs['UI Settings']:AddLeftGroupbox('Menu')
MenuGroup:AddButton('Unload', function()

    BoxSettings.enabled = false
    WorldSettings.Bags, WorldSettings.Cars = false, false
    SilentSettings.Enabled = false
    SilentSettings.WallShot = false
    SilentSettings.Debug = false
    TracerSettings.Enabled = false
    ArrowSettings.Enabled = false
    pcall(ArrowsCleanup)
    closestTarget, closestChar = nil, nil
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

    pcall(function() for _, l in pairs(tlLines) do if l then l:Remove() end end end)
    pcall(function() for _, c in pairs(tlDots) do if c then c:Remove() end end end)
    pcall(function() table.clear(BulletShots) end)
    TargetLineSettings.Enabled = false
    pcall(function() for _, o in ipairs(Overrides) do o:Set(false) end end)
    pcall(function() RunService:UnbindFromRenderStep("ChigurAntiAim") end)
    pcall(function() RunService:UnbindFromRenderStep("ChigurNoZoom") end)
    pcall(function() RunService:UnbindFromRenderStep("ChigurNoZoomDist") end)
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
    pcall(function() tracerFolder:Destroy() end)
    pcall(function() container:Destroy() end)
    pcall(function() for p in pairs(loaded_plrs) do destroy_esp(p) end end)
    pcall(function() for _, f in ipairs(Ext) do pcall(f) end end)
    Library:Unload()
end)
MenuGroup:AddLabel('Menu bind'):AddKeyPicker('MenuKeybind', { Default = 'RightShift', NoUI = true, Text = 'Menu keybind' })
end
Library.ToggleKeybind = Options.MenuKeybind

local function cfgNotify(msg) pcall(function() Library:Notify(msg, 8) end) end

local CFG_ROOT   = 'ChigurHook'
local CFG_FOLDER = 'ChigurHook/AspectRatio'

local fsOk = type(writefile) == "function" and type(readfile) == "function"
    and type(isfile) == "function" and type(isfolder) == "function"
    and type(makefolder) == "function" and type(listfiles) == "function"

local function try(label, fn)
    local ok, err = pcall(fn)
    if not ok then cfgNotify(label .. ": " .. tostring(err)) end
    return ok
end

MovementGroup:AddToggle('NoclipToggle', { Text = 'Noclip', Default = false, Callback = function(v)
    FlySettings.Noclip = v
    if not v then RestoreNoclip() end
end }):AddKeyPicker('NoclipKey', { Default = 'None', SyncToggleState = true, Mode = 'Toggle', Text = 'Noclip', NoUI = false })
MovementGroup:AddToggle('FlyToggle', { Text = 'Fly', Default = false, Callback = function(v) FlySettings.Fly = v end }):AddKeyPicker('FlyKey', { Default = 'None', SyncToggleState = true, Mode = 'Toggle', Text = 'Fly', NoUI = false })
MovementGroup:AddSlider('FlySpeed', { Text = 'Fly Speed', Default = 60, Min = 10, Max = 300, Rounding = 0, Callback = function(v) FlySettings.Speed = v end })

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

do
    local STGroup = Tabs['UI Settings']:AddLeftGroupbox('Diagnostics')
    STGroup:AddButton('Run Self-Test', function()
        task.spawn(function()
            local lines = {}
            local function add(t) lines[#lines + 1] = t end

            local frames, t0 = 0, os.clock()
            local fc = RealRunService.RenderStepped:Connect(function() frames = frames + 1 end)

            local okL, errL = pcall(function()
                local b = Lighting.Brightness
                local probe = b + 0.37
                Lighting.Brightness = probe
                task.wait(0.3)
                local seen = Lighting.Brightness
                Lighting.Brightness = b
                if math.abs(seen - probe) < 0.001 then add("Lighting: writable, game does not revert") else add("Lighting: game reverts Brightness (" .. tostring(seen) .. ")") end
            end)
            if not okL then add("Lighting: write error " .. tostring(errL)) end

            local lt = Library.Toggles and Library.Toggles['LightingChangerToggle']
            add("Lighting changer toggle: " .. tostring(lt and lt.Value) .. ", override enabled: " .. tostring(LightingO.enabled))
            add("Silent Aim: enabled=" .. tostring(SilentSettings.Enabled) .. ", hook=" .. tostring(oldNamecall ~= nil) .. ", target=" .. tostring(closestChar and closestChar.Name or "none"))
            add("GunFeel module: " .. tostring(GunFeel ~= nil) .. ", computeShot wrapped: " .. tostring(GunFeel ~= nil and AccSettings.OrigShot ~= nil and GunFeel.computeShot ~= AccSettings.OrigShot))
            local weapons = ReplicatedStorage:FindFirstChild("RobRushWeapons")
            add("Combat remote: " .. tostring(weapons ~= nil and weapons:FindFirstChild("Combat") ~= nil))
            add("ESP enabled=" .. tostring(BoxSettings.enabled) .. ", chams=" .. tostring(BoxSettings.chams) .. ", players tracked=" .. tostring((function() local n = 0 for _ in pairs(loaded_plrs) do n = n + 1 end return n end)()))

            task.wait(1)
            fc:Disconnect()
            add(string.format("FPS (RenderStepped): %.1f", frames / math.max(os.clock() - t0, 0.1)))

            for _, l in ipairs(lines) do
                print("[Self-Test] " .. l)
                pcall(function() Library:Notify(l, 14) end)
            end
            if type(writefile) == "function" then pcall(writefile, "chigur_selftest.txt", table.concat(lines, "\n")) end
        end)
    end)
end


Library.Finish(Window)
Library:Notify("Chigur.Hook loaded!", 5)
