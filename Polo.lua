--==============================================================
--  猫猫客户端助手  |  ESP · Hitbox · Item Watch · Aim Lock · Crosshair
--  面板开关： Delete 键（RightShift 留给游戏切镜头）
--==============================================================

local Players             = game:GetService("Players")
local RunService          = game:GetService("RunService")
local UserInputService    = game:GetService("UserInputService")
local TweenService        = game:GetService("TweenService")
local Workspace           = game:GetService("Workspace")
local VirtualInputManager = game:GetService("VirtualInputManager")

local LP = Players.LocalPlayer
local PG = LP:WaitForChild("PlayerGui")

local function cam() return Workspace.CurrentCamera end

--===================== GUI 容器 =====================
local function guiParent()
	local ok, hid = pcall(function()
		if typeof(gethui) == "function" then return gethui() end
		return nil
	end)
	if ok and hid then return hid end
	return PG
end

local GuiParent = guiParent()

pcall(function()
	local g = PG:FindFirstChild("MeowGui")
	if g then g:Destroy() end
end)
pcall(function()
	local g = GuiParent:FindFirstChild("MeowGui")
	if g then g:Destroy() end
end)

local Screen = Instance.new("ScreenGui")
Screen.Name = "MeowGui"
Screen.ResetOnSpawn = false
Screen.IgnoreGuiInset = true
Screen.DisplayOrder = 999
Screen.ZIndexBehavior = Enum.ZIndexBehavior.Sibling

if not pcall(function() Screen.Parent = GuiParent end) then
	Screen.Parent = PG
end
if not Screen.Parent then
	Screen.Parent = PG
end

--===================== 配色 =====================
local C = {
	bg     = Color3.fromRGB(28, 28, 30),
	side   = Color3.fromRGB(35, 35, 38),
	card   = Color3.fromRGB(44, 44, 46),
	deep   = Color3.fromRGB(58, 58, 60),
	line   = Color3.fromRGB(60, 60, 64),
	text   = Color3.fromRGB(242, 242, 247),
	sub    = Color3.fromRGB(142, 142, 147),
	accent = Color3.fromRGB(10, 132, 255),
	green  = Color3.fromRGB(48, 209, 88),
	red    = Color3.fromRGB(255, 69, 58),
	yellow = Color3.fromRGB(255, 214, 10),
}

--===================== 配置 =====================
local Config = {
	ESP = true,
	ESPAlly = true,
	Hitbox = false,
	DamageBox = false,
	Predict = false,
	PredictAlly = false,
	PredictTime = 0.30,
	Optimize = true,
	MaxDist = 280,
	FOVEnable = true,
	FOVValue = 85,
	LockOn = true,
	AutoF = true,
	SavedIds = {},

	CustomAllyCheck = nil,       -- function(plr) return true/false end
	CustomShiftLockCheck = nil,  -- function() return true/false end

	Cross = {
		Enabled   = true,
		AutoFire  = true,
		FireDelay = 0.08,
		Size      = 24,
		Alpha     = 0.15,
		Base      = Color3.fromRGB(255, 255, 255),
		Enemy     = Color3.fromRGB(255, 69, 58),
		Ally      = Color3.fromRGB(48, 209, 88),
	},
}

local ATTR_NAMES = {
	"ItemId", "ItemID", "ID", "Id",
	"WeaponId", "WeaponID", "ToolId", "ToolID",
	"ItemType", "Type", "EquippedTool", "CurrentItem", "CurrentTool",
}

--===================== 存档 =====================
local SAVE_FILE = "meow_client_ids.txt"

local function saveIds()
	pcall(function()
		if typeof(writefile) ~= "function" then return end
		local list = {}
		for id in pairs(Config.SavedIds) do
			table.insert(list, id)
		end
		writefile(SAVE_FILE, table.concat(list, "\n"))
	end)
end

local function loadIds()
	pcall(function()
		if typeof(readfile) ~= "function" or typeof(isfile) ~= "function" then return end
		if not isfile(SAVE_FILE) then return end
		for line in string.gmatch(readfile(SAVE_FILE) or "", "[^\r\n]+") do
			if line ~= "" then
				Config.SavedIds[line] = true
			end
		end
	end)
end
loadIds()

--===================== 小工具 =====================
local function newInst(class, props, parent)
	local inst = Instance.new(class)
	for k, v in pairs(props or {}) do
		inst[k] = v
	end
	if parent then inst.Parent = parent end
	return inst
end

local function corner(inst, r)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, r or 12)
	c.Parent = inst
	return c
end

local function circle(inst)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(1, 0)
	c.Parent = inst
	return c
end

local function stroke(inst, color, thick, trans)
	local s = Instance.new("UIStroke")
	s.Color = color or C.line
	s.Thickness = thick or 1
	s.Transparency = trans or 0
	s.ApplyStrokeMode = Enum.ApplyStrokeMode.Border
	s.Parent = inst
	return s
end

local function pad(inst, all, tb)
	local p = Instance.new("UIPadding")
	p.PaddingLeft   = UDim.new(0, all)
	p.PaddingRight  = UDim.new(0, all)
	p.PaddingTop    = UDim.new(0, tb or all)
	p.PaddingBottom = UDim.new(0, tb or all)
	p.Parent = inst
	return p
end

local function newRaycastParams()
	local p = RaycastParams.new()
	local ok = pcall(function()
		p.FilterType = Enum.RaycastFilterType.Exclude
	end)
	if not ok then
		pcall(function()
			p.FilterType = Enum.RaycastFilterType.Blacklist
		end)
	end
	p.IgnoreWater = true
	return p
end

--===================== 前置变量 =====================
local itemLabel = nil
local heldKeys, heldPrimary = nil, nil
local heldTimer = 0

local locked    = false
local lockPos   = nil
local lockReady = false

--===================== 判定函数 =====================
local function isAlly(plr)
	if plr == LP then return true end
	if type(Config.CustomAllyCheck) == "function" then
		local ok, res = pcall(Config.CustomAllyCheck, plr)
		if ok and res ~= nil then
			return res and true or false
		end
	end
	if LP.Team ~= nil and plr.Team ~= nil then
		return LP.Team == plr.Team
	end
	return false
end

-- 是否处于 Shift 镜头锁定状态
local function isShiftLocked()
	if type(Config.CustomShiftLockCheck) == "function" then
		local ok, res = pcall(Config.CustomShiftLockCheck)
		if ok and res ~= nil then
			return res and true or false
		end
	end
	return UserInputService.MouseBehavior == Enum.MouseBehavior.LockCenter
end

local function ownerPlayer(inst)
	local m = inst
	while m and m ~= Workspace do
		local plr = Players:GetPlayerFromCharacter(m)
		if plr then return plr end
		m = m.Parent
	end
	return nil
end

--===================== 遮挡检测 =====================
local function isVisible(targetChar, part)
	local c = cam()
	if not c or not part then return false end
	local origin = c.CFrame.Position
	local params = newRaycastParams()
	local filter = { targetChar }
	if LP.Character then
		table.insert(filter, LP.Character)
	end
	params.FilterDescendantsInstances = filter
	local hit = Workspace:Raycast(origin, part.Position - origin, params)
	return hit == nil
end

--===================== 手持物品候选 =====================
local function getHeldKeys()
	local keys = {}
	local char = LP.Character
	if not char then return keys, nil end

	local function add(v)
		if v ~= nil and tostring(v) ~= "" then
			keys[tostring(v)] = true
		end
	end

	local tool = char:FindFirstChildOfClass("Tool")
	if tool then
		add(tool.Name)
		for _, a in ipairs(ATTR_NAMES) do
			local ok, v = pcall(function() return tool:GetAttribute(a) end)
			if ok then add(v) end
		end
		local n = 0
		for _, d in ipairs(tool:GetDescendants()) do
			if d:IsA("ValueBase") then
				n = n + 1
				if n <= 40 then add(d.Value) end
			end
		end
	end

	for _, holder in ipairs({ char, LP, char:FindFirstChildOfClass("Humanoid") }) do
		if holder then
			for _, a in ipairs(ATTR_NAMES) do
				local ok, v = pcall(function() return holder:GetAttribute(a) end)
				if ok then add(v) end
			end
		end
	end

	for _, d in ipairs(char:GetChildren()) do
		if d:IsA("Model") and d:FindFirstChild("Handle") then
			add(d.Name)
		end
	end

	return keys, tool and tool.Name or nil
end

local function heldMatched()
	if not heldKeys then return false end
	for k in pairs(heldKeys) do
		if Config.SavedIds[k] == true then
			return true
		end
	end
	return false
end

--===================== 全量扫描 =====================
local function scanItems()
	local out, seen = {}, {}

	local function push(label, id, group)
		if id == nil then return end
		local s = tostring(id)
		if s == "" or seen[s] then return end
		seen[s] = true
		table.insert(out, { label = label, id = s, group = group })
	end

	local char = LP.Character
	if not char then return out end

	local tool = char:FindFirstChildOfClass("Tool")
	if tool then
		push("手持名称 · " .. tool.Name, tool.Name, "手持")
		push("手持类名 · " .. tool.ClassName, tool.ClassName, "手持")
		for _, a in ipairs(ATTR_NAMES) do
			local ok, v = pcall(function() return tool:GetAttribute(a) end)
			if ok and v ~= nil then
				push("Tool 属性 · " .. a, v, "属性")
			end
		end
		local n = 0
		for _, d in ipairs(tool:GetDescendants()) do
			if d:IsA("ValueBase") then
				n = n + 1
				if n <= 40 then
					push(d.Name .. " · " .. d.ClassName, d.Value, "子项")
				end
			end
		end
	end

	for _, holder in ipairs({ char, LP, char:FindFirstChildOfClass("Humanoid") }) do
		if holder then
			for _, a in ipairs(ATTR_NAMES) do
				local ok, v = pcall(function() return holder:GetAttribute(a) end)
				if ok and v ~= nil then
					push(holder.Name .. " 属性 · " .. a, v, "属性")
				end
			end
		end
	end

	for _, d in ipairs(char:GetChildren()) do
		if d:IsA("Model") and d:FindFirstChild("Handle") then
			push("手持模型 · " .. d.Name, d.Name, "模型")
		end
	end

	local bp = LP:FindFirstChildOfClass("Backpack")
	if bp then
		for _, d in ipairs(bp:GetChildren()) do
			if d:IsA("Tool") then
				push("背包 · " .. d.Name, d.Name, "背包")
			end
		end
	end

	table.sort(out, function(a, b) return a.label < b.label end)
	return out
end

--===================== 玩家追踪 =====================
local Track = {}
local AdornHolder = newInst("Folder", { Name = "MeowAdorn" }, PG)

local function getTrack(plr)
	local t = Track[plr]
	if not t then
		t = { boxes = {} }
		Track[plr] = t
	end
	return t
end

local function clearBoxes(t)
	for _, b in ipairs(t.boxes) do
		b:Destroy()
	end
	t.boxes = {}
	t.hitbox = nil
	t.dmgbox = nil
end

local function clearPlayer(plr)
	local t = Track[plr]
	if not t then return end
	if t.highlight then t.highlight:Destroy() end
	clearBoxes(t)
	if t.dot then t.dot:Destroy() end
	if t.dotText then t.dotText:Destroy() end
	Track[plr] = nil
end

local function onCharacter(plr, char)
	local t = getTrack(plr)
	if t.highlight then
		t.highlight:Destroy()
		t.highlight = nil
	end
	clearBoxes(t)
	t.char = char
	t.vis = nil
	t.visAt = nil

	if plr == LP then return end

	local hl = Instance.new("Highlight")
	hl.Name = "MeowESP"
	hl.FillTransparency = 0.5
	hl.OutlineTransparency = 0
	hl.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	hl.Adornee = char
	hl.Parent = char
	t.highlight = hl

	local hrp = char:FindFirstChild("HumanoidRootPart")
	if hrp then
		local b = Instance.new("BoxHandleAdornment")
		b.Name = "HitBox"
		b.Adornee = hrp
		b.Size = hrp.Size
		b.AlwaysOnTop = true
		b.Color3 = Color3.fromRGB(255, 160, 40)
		b.Transparency = 0.65
		b.ZIndex = 6
		b.Parent = AdornHolder
		table.insert(t.boxes, b)
		t.hitbox = b
	end

	for _, name in ipairs({ "Head", "UpperTorso", "LowerTorso", "Torso" }) do
		local part = char:FindFirstChild(name)
		if part and part:IsA("BasePart") then
			local b = Instance.new("BoxHandleAdornment")
			b.Name = "Dmg_" .. name
			b.Adornee = part
			b.Size = part.Size
			b.AlwaysOnTop = true
			b.Color3 = Color3.fromRGB(255, 60, 60)
			b.Transparency = 0.7
			b.ZIndex = 5
			b.Parent = AdornHolder
			table.insert(t.boxes, b)
			if not t.dmgbox then t.dmgbox = b end
		end
	end
end

local function hookPlayer(plr)
	if plr == LP then return end
	getTrack(plr)
	if plr.Character then
		onCharacter(plr, plr.Character)
	end
	plr.CharacterAdded:Connect(function(c)
		onCharacter(plr, c)
	end)
	plr.CharacterRemoving:Connect(function()
		local t = Track[plr]
		if t then
			t.char = nil
			if t.highlight then
				t.highlight:Destroy()
				t.highlight = nil
			end
		end
	end)
end

for _, plr in ipairs(Players:GetPlayers()) do
	hookPlayer(plr)
end
Players.PlayerAdded:Connect(hookPlayer)
Players.PlayerRemoving:Connect(clearPlayer)

--===================== 窗口尺寸 =====================
local vp = (cam() and cam().ViewportSize) or Vector2.new(1280, 720)
local WIN_W = math.clamp(math.floor(vp.X - 80), 360, 540)
local WIN_H = math.clamp(math.floor(vp.Y - 120), 280, 380)

--===================== 预判覆盖层 =====================
local Overlay = newInst("Frame", {
	Name = "MeowOverlay",
	Size = UDim2.fromScale(1, 1),
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	ZIndex = 5,
}, Screen)

--===================== 准星 =====================
local CrossRoot = newInst("Frame", {
	Name = "MeowCrosshair",
	Size = UDim2.fromOffset(24, 24),
	Position = UDim2.new(0.5, -12, 0.5, -12),
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	Visible = false,
	ZIndex = 9,
}, Screen)

local crossRing = newInst("Frame", {
	Size = UDim2.fromScale(1, 1),
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	ZIndex = 9,
}, CrossRoot)
circle(crossRing)
local crossStroke = stroke(crossRing, Color3.fromRGB(255, 255, 255), 2, 0.15)

local crossDot = newInst("Frame", {
	Size = UDim2.fromOffset(4, 4),
	Position = UDim2.new(0.5, -2, 0.5, -2),
	BackgroundColor3 = Color3.fromRGB(255, 255, 255),
	BorderSizePixel = 0,
	ZIndex = 10,
}, CrossRoot)
circle(crossDot)

local function applyCrossStyle()
	local s = Config.Cross.Size
	CrossRoot.Size = UDim2.fromOffset(s, s)
	CrossRoot.Position = UDim2.new(0.5, -s / 2, 0.5, -s / 2)
	crossStroke.Thickness = math.max(1, math.floor(s / 12) + 1)
	crossStroke.Transparency = Config.Cross.Alpha

	local d = math.max(3, math.floor(s / 6) + 1)
	crossDot.Size = UDim2.fromOffset(d, d)
	crossDot.Position = UDim2.new(0.5, -d / 2, 0.5, -d / 2)
	crossDot.BackgroundTransparency = Config.Cross.Alpha
end

local function setCrossColor(color)
	crossStroke.Color = color
	crossDot.BackgroundColor3 = color
end

applyCrossStyle()

--===================== 主窗口 =====================
local Main = newInst("Frame", {
	Name = "MeowMain",
	Size = UDim2.fromOffset(WIN_W, WIN_H),
	Position = UDim2.new(0.5, -math.floor(WIN_W / 2), 0.5, -math.floor(WIN_H / 2)),
	BackgroundColor3 = C.bg,
	BorderSizePixel = 0,
	ClipsDescendants = true,
	ZIndex = 10,
}, Screen)
corner(Main, 14)
stroke(Main, C.line, 1, 0.2)

--===================== 标题栏 =====================
local TitleBar = newInst("Frame", {
	Name = "TitleBar",
	Size = UDim2.new(1, 0, 0, 44),
	BackgroundColor3 = C.side,
	BorderSizePixel = 0,
	ZIndex = 11,
}, Main)

local function dotBtn(x, color)
	local b = newInst("Frame", {
		Size = UDim2.fromOffset(12, 12),
		Position = UDim2.fromOffset(x, 16),
		BackgroundColor3 = color,
		BorderSizePixel = 0,
		ZIndex = 12,
	}, TitleBar)
	circle(b)
	return newInst("TextButton", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Text = "",
		ZIndex = 13,
	}, b)
end

local closeBtn    = dotBtn(16, C.red)
local collapseBtn = dotBtn(34, C.yellow)
local powerBtn    = dotBtn(52, C.green)

newInst("TextLabel", {
	Size = UDim2.new(1, -90, 1, 0),
	Position = UDim2.fromOffset(78, 0),
	BackgroundTransparency = 1,
	Font = Enum.Font.GothamBold,
	TextSize = 14,
	TextColor3 = C.text,
	TextXAlignment = Enum.TextXAlignment.Left,
	Text = "猫猫助手  ·  Delete 展开",
	ZIndex = 12,
}, TitleBar)

--===================== 主体 =====================
local Body = newInst("Frame", {
	Name = "Body",
	Size = UDim2.new(1, 0, 1, -44),
	Position = UDim2.fromOffset(0, 44),
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	ZIndex = 11,
}, Main)

local Sidebar = newInst("Frame", {
	Name = "Sidebar",
	Size = UDim2.new(0, 132, 1, -26),
	BackgroundColor3 = C.side,
	BorderSizePixel = 0,
	ZIndex = 11,
}, Body)
newInst("UIListLayout", {
	Padding = UDim.new(0, 4),
	SortOrder = Enum.SortOrder.LayoutOrder,
}, Sidebar)
pad(Sidebar, 6, 8)

local Content = newInst("Frame", {
	Name = "Content",
	Size = UDim2.new(1, -132, 1, -26),
	Position = UDim2.fromOffset(132, 0),
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	ClipsDescendants = true,
	ZIndex = 11,
}, Body)

local StatusBar = newInst("Frame", {
	Name = "StatusBar",
	Size = UDim2.new(1, 0, 0, 26),
	Position = UDim2.new(0, 0, 1, -26),
	BackgroundColor3 = C.side,
	BorderSizePixel = 0,
	ZIndex = 11,
}, Body)

local statusLabel = newInst("TextLabel", {
	Size = UDim2.new(1, -24, 1, 0),
	Position = UDim2.fromOffset(12, 0),
	BackgroundTransparency = 1,
	Font = Enum.Font.Gotham,
	TextSize = 11,
	TextColor3 = C.sub,
	TextXAlignment = Enum.TextXAlignment.Left,
	Text = "状态：就绪",
	ZIndex = 12,
}, StatusBar)

local function setStatus(txt)
	if statusLabel then
		statusLabel.Text = "状态：" .. txt
	end
end

--===================== 组件 =====================
local function makeToggle(parent, text, get, set, order)
	local row = newInst("Frame", {
		Size = UDim2.new(1, 0, 0, 38),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		LayoutOrder = order or 1,
		ZIndex = 12,
	}, parent)
	corner(row, 10)

	newInst("TextLabel", {
		Size = UDim2.new(1, -70, 1, 0),
		Position = UDim2.fromOffset(12, 0),
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamMedium,
		TextSize = 13,
		TextColor3 = C.text,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = text,
		ZIndex = 13,
	}, row)

	local track = newInst("Frame", {
		Size = UDim2.fromOffset(44, 26),
		Position = UDim2.new(1, -56, 0.5, -13),
		BackgroundColor3 = C.deep,
		BorderSizePixel = 0,
		ZIndex = 13,
	}, row)
	corner(track, 13)

	local knob = newInst("Frame", {
		Size = UDim2.fromOffset(22, 22),
		Position = UDim2.fromOffset(2, 2),
		BackgroundColor3 = Color3.fromRGB(255, 255, 255),
		BorderSizePixel = 0,
		ZIndex = 14,
	}, track)
	circle(knob)

	local btn = newInst("TextButton", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Text = "",
		ZIndex = 15,
	}, row)

	local state = get()

	local function render(anim)
		local col = state and C.accent or C.deep
		local pos = state and UDim2.fromOffset(20, 2) or UDim2.fromOffset(2, 2)
		if anim then
			TweenService:Create(track, TweenInfo.new(0.16), { BackgroundColor3 = col }):Play()
			TweenService:Create(knob, TweenInfo.new(0.16, Enum.EasingStyle.Quad), { Position = pos }):Play()
		else
			track.BackgroundColor3 = col
			knob.Position = pos
		end
	end

	render(false)

	btn.MouseButton1Click:Connect(function()
		state = not state
		set(state)
		render(true)
	end)

	return row
end

local function makePage()
	local p = newInst("Frame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		Visible = false,
		ZIndex = 11,
	}, Content)
	newInst("UIListLayout", {
		Padding = UDim.new(0, 6),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, p)
	pad(p, 14, 10)
	return p
end

local function makeScrollPage()
	local p = newInst("ScrollingFrame", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		ScrollBarThickness = 3,
		ScrollBarImageColor3 = C.deep,
		CanvasSize = UDim2.fromOffset(0, 0),
		AutomaticCanvasSize = Enum.AutomaticSize.Y,
		Visible = false,
		ZIndex = 11,
	}, Content)
	newInst("UIListLayout", {
		Padding = UDim.new(0, 6),
		SortOrder = Enum.SortOrder.LayoutOrder,
	}, p)
	pad(p, 14, 10)
	return p
end

local function pageTitle(parent, text, order)
	return newInst("TextLabel", {
		Size = UDim2.new(1, 0, 0, 20),
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamBold,
		TextSize = 12,
		TextColor3 = C.sub,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = text,
		LayoutOrder = order or 0,
		ZIndex = 12,
	}, parent)
end

local function hint(parent, text, height, order)
	return newInst("TextLabel", {
		Size = UDim2.new(1, 0, 0, height or 40),
		BackgroundTransparency = 1,
		Font = Enum.Font.Gotham,
		TextSize = 11,
		TextColor3 = C.sub,
		TextXAlignment = Enum.TextXAlignment.Left,
		TextWrapped = true,
		Text = text,
		LayoutOrder = order or 9,
		ZIndex = 12,
	}, parent)
end

local function makeAdjustRow(parent, text, order, onMinus, onPlus)
	local row = newInst("Frame", {
		Size = UDim2.new(1, 0, 0, 38),
		BackgroundColor3 = C.card,
		BorderSizePixel = 0,
		LayoutOrder = order,
		ZIndex = 12,
	}, parent)
	corner(row, 10)

	local lbl = newInst("TextLabel", {
		Size = UDim2.new(1, -110, 1, 0),
		Position = UDim2.fromOffset(12, 0),
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamMedium,
		TextSize = 13,
		TextColor3 = C.text,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = text,
		ZIndex = 13,
	}, row)

	local function mk(t, x, fn)
		local b = newInst("TextButton", {
			Size = UDim2.fromOffset(34, 26),
			Position = UDim2.new(1, x, 0.5, -13),
			BackgroundColor3 = C.deep,
			BorderSizePixel = 0,
			Font = Enum.Font.GothamBold,
			TextSize = 15,
			TextColor3 = C.text,
			Text = t,
			ZIndex = 13,
		}, row)
		corner(b, 8)
		b.MouseButton1Click:Connect(fn)
	end

	mk("-", -88, onMinus)
	mk("+", -48, onPlus)

	return row, lbl
end

local PRESETS = {
	{ n = "白", c = Color3.fromRGB(255, 255, 255) },
	{ n = "红", c = Color3.fromRGB(255, 69, 58) },
	{ n = "绿", c = Color3.fromRGB(48, 209, 88) },
	{ n = "蓝", c = Color3.fromRGB(10, 132, 255) },
	{ n = "黄", c = Color3.fromRGB(255, 214, 10) },
	{ n = "青", c = Color3.fromRGB(0, 255, 200) },
	{ n = "紫", c = Color3.fromRGB(175, 82, 222) },
	{ n = "橙", c = Color3.fromRGB(255, 159, 10) },
}

local function makeColorRow(parent, text, get, set, order)
	local box = newInst("Frame", {
		Size = UDim2.new(1, 0, 0, 52),
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		LayoutOrder = order,
		ZIndex = 12,
	}, parent)

	newInst("TextLabel", {
		Size = UDim2.new(1, 0, 0, 18),
		Position = UDim2.fromOffset(4, 0),
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamMedium,
		TextSize = 12,
		TextColor3 = C.text,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = text,
		ZIndex = 13,
	}, box)

	local rings = {}
	for i, p in ipairs(PRESETS) do
		local sw = newInst("Frame", {
			Size = UDim2.fromOffset(24, 24),
			Position = UDim2.fromOffset(4 + (i - 1) * 30, 24),
			BackgroundColor3 = p.c,
			BorderSizePixel = 0,
			ZIndex = 13,
		}, box)
		corner(sw, 7)
		rings[i] = stroke(sw, Color3.fromRGB(255, 255, 255), 2, 1)

		local btn = newInst("TextButton", {
			Size = UDim2.fromScale(1, 1),
			BackgroundTransparency = 1,
			Text = "",
			ZIndex = 14,
		}, sw)
		btn.MouseButton1Click:Connect(function()
			set(p.c)
			for j, r in ipairs(rings) do
				r.Transparency = (j == i) and 0 or 1
			end
		end)
	end

	local cur = get()
	for i, p in ipairs(PRESETS) do
		if p.c == cur then rings[i].Transparency = 0 end
	end

	return box
end

--===================== 页面 1 描边 =====================
local pageESP = makePage()
pageTitle(pageESP, "描边透视", 0)
makeToggle(pageESP, "启用描边透视", function() return Config.ESP end, function(v) Config.ESP = v end, 1)
makeToggle(pageESP, "同时描边队友", function() return Config.ESPAlly end, function(v) Config.ESPAlly = v end, 2)
hint(pageESP, "敌人 · 墙后绿色 / 出墙红色\n队友 · 墙后灰色 / 出墙白色", 46, 3)

--===================== 页面 2 碰撞箱 =====================
local pageBox = makePage()
pageTitle(pageBox, "碰撞箱", 0)
makeToggle(pageBox, "受击碰撞箱显示", function() return Config.Hitbox end, function(v) Config.Hitbox = v end, 1)
makeToggle(pageBox, "伤害箱显示", function() return Config.DamageBox end, function(v) Config.DamageBox = v end, 2)
hint(pageBox, "橙色 = 受击判定主体\n红色 = 伤害部位（头 / 躯干）", 40, 3)

--===================== 页面 3 物品 =====================
local pageItem = makePage()
pageTitle(pageItem, "物品识别", 0)

local curCard = newInst("Frame", {
	Size = UDim2.new(1, 0, 0, 44),
	BackgroundColor3 = C.card,
	BorderSizePixel = 0,
	LayoutOrder = 1,
	ZIndex = 12,
}, pageItem)
corner(curCard, 10)

itemLabel = newInst("TextLabel", {
	Size = UDim2.new(1, -100, 1, 0),
	Position = UDim2.fromOffset(12, 0),
	BackgroundTransparency = 1,
	Font = Enum.Font.GothamMedium,
	TextSize = 12,
	TextColor3 = C.sub,
	TextXAlignment = Enum.TextXAlignment.Left,
	TextTruncate = Enum.TextTruncate.AtEnd,
	Text = "当前手持：无",
	ZIndex = 13,
}, curCard)

local recordBtn = newInst("TextButton", {
	Size = UDim2.fromOffset(76, 28),
	Position = UDim2.new(1, -88, 0.5, -14),
	BackgroundColor3 = C.accent,
	BorderSizePixel = 0,
	Font = Enum.Font.GothamBold,
	TextSize = 12,
	TextColor3 = Color3.fromRGB(255, 255, 255),
	Text = "记录",
	ZIndex = 13,
}, curCard)
corner(recordBtn, 8)

local addRow = newInst("Frame", {
	Size = UDim2.new(1, 0, 0, 34),
	BackgroundTransparency = 1,
	LayoutOrder = 2,
	ZIndex = 12,
}, pageItem)

local idInput = newInst("TextBox", {
	Size = UDim2.new(1, -80, 1, 0),
	BackgroundColor3 = C.card,
	BorderSizePixel = 0,
	Font = Enum.Font.Gotham,
	TextSize = 12,
	TextColor3 = C.text,
	PlaceholderText = "手动输入名称 / ID",
	PlaceholderColor3 = C.sub,
	TextXAlignment = Enum.TextXAlignment.Left,
	Text = "",
	ClearTextOnFocus = false,
	ZIndex = 12,
}, addRow)
corner(idInput, 8)
pad(idInput, 10, 0)

local addBtn = newInst("TextButton", {
	Size = UDim2.fromOffset(70, 34),
	Position = UDim2.new(1, -70, 0, 0),
	BackgroundColor3 = C.deep,
	BorderSizePixel = 0,
	Font = Enum.Font.GothamBold,
	TextSize = 12,
	TextColor3 = C.text,
	Text = "添加",
	ZIndex = 12,
}, addRow)
corner(addBtn, 8)

local searchBtn = newInst("TextButton", {
	Size = UDim2.new(1, 0, 0, 34),
	BackgroundColor3 = C.deep,
	BorderSizePixel = 0,
	Font = Enum.Font.GothamBold,
	TextSize = 12,
	TextColor3 = C.text,
	Text = "🔍  搜索物品（扫描当前手持候选）",
	LayoutOrder = 3,
	ZIndex = 12,
}, pageItem)
corner(searchBtn, 8)

local idList = newInst("ScrollingFrame", {
	Size = UDim2.new(1, 0, 1, -186),
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	ScrollBarThickness = 3,
	ScrollBarImageColor3 = C.deep,
	CanvasSize = UDim2.fromOffset(0, 0),
	LayoutOrder = 4,
	ZIndex = 12,
}, pageItem)
newInst("UIListLayout", {
	Padding = UDim.new(0, 4),
	SortOrder = Enum.SortOrder.LayoutOrder,
}, idList)

function refreshIdList()
	for _, obj in ipairs(idList:GetChildren()) do
		if obj:IsA("Frame") then
			obj:Destroy()
		end
	end

	local i = 0
	for id in pairs(Config.SavedIds) do
		i = i + 1
		local row = newInst("Frame", {
			Size = UDim2.new(1, -6, 0, 32),
			BackgroundColor3 = C.card,
			BorderSizePixel = 0,
			LayoutOrder = i,
			ZIndex = 13,
		}, idList)
		corner(row, 8)

		newInst("TextLabel", {
			Size = UDim2.new(1, -44, 1, 0),
			Position = UDim2.fromOffset(10, 0),
			BackgroundTransparency = 1,
			Font = Enum.Font.Gotham,
			TextSize = 12,
			TextColor3 = C.text,
			TextXAlignment = Enum.TextXAlignment.Left,
			TextTruncate = Enum.TextTruncate.AtEnd,
			Text = tostring(id),
			ZIndex = 14,
		}, row)

		local del = newInst("TextButton", {
			Size = UDim2.fromOffset(26, 26),
			Position = UDim2.new(1, -32, 0.5, -13),
			BackgroundColor3 = Color3.fromRGB(70, 32, 32),
			BorderSizePixel = 0,
			Font = Enum.Font.GothamBold,
			TextSize = 14,
			TextColor3 = C.red,
			Text = "✕",
			ZIndex = 15,
		}, row)
		corner(del, 8)

		del.MouseButton1Click:Connect(function()
			Config.SavedIds[id] = nil
			saveIds()
			refreshIdList()
			setStatus("已删除 " .. tostring(id))
		end)
	end

	idList.CanvasSize = UDim2.fromOffset(0, math.max(i * 36, 1))
end

recordBtn.MouseButton1Click:Connect(function()
	if not heldKeys or next(heldKeys) == nil then
		setStatus("未检测到手持物品，用搜索物品")
		return
	end
	local n = 0
	for k in pairs(heldKeys) do
		if not Config.SavedIds[k] then
			Config.SavedIds[k] = true
			n = n + 1
		end
	end
	saveIds()
	refreshIdList()
	setStatus(n > 0 and ("已记录 " .. n .. " 个键") or "已全部记录过")
end)

addBtn.MouseButton1Click:Connect(function()
	local txt = idInput.Text
	if txt and txt ~= "" then
		Config.SavedIds[txt] = true
		idInput.Text = ""
		saveIds()
		refreshIdList()
		setStatus("已记录 " .. txt)
	end
end)

refreshIdList()

--===================== 搜索面板 =====================
local SearchPanel = newInst("Frame", {
	Name = "SearchPanel",
	Size = UDim2.fromScale(1, 1),
	BackgroundColor3 = C.bg,
	BackgroundTransparency = 0.02,
	BorderSizePixel = 0,
	Visible = false,
	ZIndex = 30,
}, Content)

local spHeader = newInst("Frame", {
	Size = UDim2.new(1, 0, 0, 40),
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	ZIndex = 31,
}, SearchPanel)

newInst("TextLabel", {
	Size = UDim2.new(1, -50, 1, 0),
	Position = UDim2.fromOffset(14, 0),
	BackgroundTransparency = 1,
	Font = Enum.Font.GothamBold,
	TextSize = 13,
	TextColor3 = C.text,
	TextXAlignment = Enum.TextXAlignment.Left,
	Text = "搜索结果 · 点击添加",
	ZIndex = 32,
}, spHeader)

local closeSearch = newInst("TextButton", {
	Size = UDim2.fromOffset(30, 30),
	Position = UDim2.new(1, -40, 0.5, -15),
	BackgroundColor3 = C.deep,
	BorderSizePixel = 0,
	Font = Enum.Font.GothamBold,
	TextSize = 14,
	TextColor3 = C.text,
	Text = "✕",
	ZIndex = 32,
}, spHeader)
corner(closeSearch, 8)

local filterBox = newInst("TextBox", {
	Size = UDim2.new(1, -28, 0, 32),
	Position = UDim2.fromOffset(14, 46),
	BackgroundColor3 = C.card,
	BorderSizePixel = 0,
	Font = Enum.Font.Gotham,
	TextSize = 12,
	TextColor3 = C.text,
	PlaceholderText = "过滤关键字",
	PlaceholderColor3 = C.sub,
	TextXAlignment = Enum.TextXAlignment.Left,
	Text = "",
	ClearTextOnFocus = false,
	ZIndex = 32,
}, SearchPanel)
corner(filterBox, 8)
pad(filterBox, 10, 0)

local searchList = newInst("ScrollingFrame", {
	Size = UDim2.new(1, -28, 1, -92),
	Position = UDim2.fromOffset(14, 84),
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	ScrollBarThickness = 3,
	ScrollBarImageColor3 = C.deep,
	CanvasSize = UDim2.fromOffset(0, 0),
	ZIndex = 31,
}, SearchPanel)
newInst("UIListLayout", {
	Padding = UDim.new(0, 4),
	SortOrder = Enum.SortOrder.LayoutOrder,
}, searchList)

local scanCache = {}

local function refreshSearch()
	for _, obj in ipairs(searchList:GetChildren()) do
		if obj:IsA("Frame") or obj:IsA("TextButton") or obj:IsA("TextLabel") then
			if obj.Parent == searchList then
				obj:Destroy()
			end
		end
	end

	local ft = string.lower(filterBox.Text or "")
	local n = 0

	for _, item in ipairs(scanCache) do
		local hay = string.lower(item.label .. " " .. item.id)
		if ft == "" or string.find(hay, ft, 1, true) then
			n = n + 1
			local row = newInst("TextButton", {
				Size = UDim2.new(1, -6, 0, 38),
				BackgroundColor3 = C.card,
				BorderSizePixel = 0,
				AutoButtonColor = true,
				Font = Enum.Font.Gotham,
				TextSize = 11,
				TextColor3 = C.text,
				TextXAlignment = Enum.TextXAlignment.Left,
				TextTruncate = Enum.TextTruncate.AtEnd,
				Text = "  [" .. item.group .. "]  " .. item.label .. "   →   " .. item.id,
				LayoutOrder = n,
				ZIndex = 32,
			}, searchList)
			corner(row, 8)

			if Config.SavedIds[item.id] == true then
				row.BackgroundColor3 = Color3.fromRGB(30, 60, 40)
			end

			row.MouseButton1Click:Connect(function()
				Config.SavedIds[item.id] = true
				saveIds()
				refreshIdList()
				row.BackgroundColor3 = Color3.fromRGB(30, 60, 40)
				setStatus("已记录 " .. item.id)
			end)
		end
	end

	if n == 0 then
		newInst("TextLabel", {
			Size = UDim2.new(1, -6, 0, 40),
			BackgroundTransparency = 1,
			Font = Enum.Font.Gotham,
			TextSize = 12,
			TextColor3 = C.sub,
			TextXAlignment = Enum.TextXAlignment.Left,
			Text = "  没有匹配项，手持物品后重新扫描",
			LayoutOrder = 1,
			ZIndex = 32,
		}, searchList)
		n = 1
	end

	searchList.CanvasSize = UDim2.fromOffset(0, math.max(n * 42, 1))
end

searchBtn.MouseButton1Click:Connect(function()
	scanCache = scanItems()
	filterBox.Text = ""
	refreshSearch()
	SearchPanel.Visible = true
	setStatus("扫描到 " .. #scanCache .. " 个候选")
end)

closeSearch.MouseButton1Click:Connect(function()
	SearchPanel.Visible = false
end)

filterBox:GetPropertyChangedSignal("Text"):Connect(refreshSearch)

--===================== 页面 4 预判 =====================
local pagePred = makePage()
pageTitle(pagePred, "移动预判", 0)
makeToggle(pagePred, "启用移动预判", function() return Config.Predict end, function(v) Config.Predict = v end, 1)
makeToggle(pagePred, "预判时包含队友", function() return Config.PredictAlly end, function(v) Config.PredictAlly = v end, 2)

local _, timeLabel = makeAdjustRow(pagePred, string.format("预测时间 %.2fs", Config.PredictTime), 3,
	function()
		Config.PredictTime = math.clamp(Config.PredictTime - 0.05, 0.05, 1.5)
		timeLabel.Text = string.format("预测时间 %.2fs", Config.PredictTime)
	end,
	function()
		Config.PredictTime = math.clamp(Config.PredictTime + 0.05, 0.05, 1.5)
		timeLabel.Text = string.format("预测时间 %.2fs", Config.PredictTime)
	end
)

hint(pagePred, "橙色圆点 = 敌人下一步位置（旁附速度 m/s）\n青绿圆点 = 队友下一步位置", 40, 4)

--===================== 页面 5 准星 =====================
local pageCross = makeScrollPage()
pageTitle(pageCross, "准星与自动开火", 0)

makeToggle(pageCross, "Shift 镜头锁定时显示准星", function() return Config.Cross.Enabled end, function(v) Config.Cross.Enabled = v end, 1)
makeToggle(pageCross, "自动开火（准星变红时左键）", function() return Config.Cross.AutoFire end, function(v) Config.Cross.AutoFire = v end, 2)

local _, sizeLabel = makeAdjustRow(pageCross, "准星大小 " .. Config.Cross.Size, 3,
	function()
		Config.Cross.Size = math.clamp(Config.Cross.Size - 2, 6, 120)
		sizeLabel.Text = "准星大小 " .. Config.Cross.Size
		applyCrossStyle()
	end,
	function()
		Config.Cross.Size = math.clamp(Config.Cross.Size + 2, 6, 120)
		sizeLabel.Text = "准星大小 " .. Config.Cross.Size
		applyCrossStyle()
	end
)

local function alphaText()
	return string.format("半透明度 %.2f", Config.Cross.Alpha)
end

local _, alphaLabel = makeAdjustRow(pageCross, alphaText(), 4,
	function()
		Config.Cross.Alpha = math.clamp(Config.Cross.Alpha - 0.05, 0, 1)
		alphaLabel.Text = alphaText()
		applyCrossStyle()
	end,
	function()
		Config.Cross.Alpha = math.clamp(Config.Cross.Alpha + 0.05, 0, 1)
		alphaLabel.Text = alphaText()
		applyCrossStyle()
	end
)

makeColorRow(pageCross, "基础颜色（无目标）", function() return Config.Cross.Base end, function(c)
	Config.Cross.Base = c
	setCrossColor(c)
end, 5)

makeColorRow(pageCross, "敌人颜色", function() return Config.Cross.Enemy end, function(c)
	Config.Cross.Enemy = c
end, 6)

makeColorRow(pageCross, "队友颜色", function() return Config.Cross.Ally end, function(c)
	Config.Cross.Ally = c
end, 7)

hint(pageCross, "手持已记录物品并处于 Shift 镜头锁定时显示准星；\n准星压到敌人变红、队友变绿；\n变红时按设定间隔自动左键。", 54, 8)

--===================== 页面 6 设置 =====================
local pageSet = makeScrollPage()
pageTitle(pageSet, "锁定与视野", 0)
makeToggle(pageSet, "右键自动锁定视角", function() return Config.LockOn end, function(v) Config.LockOn = v end, 1)
makeToggle(pageSet, "锁定后自动按 F", function() return Config.AutoF end, function(v) Config.AutoF = v end, 2)
makeToggle(pageSet, "持记录物品时视距 85", function() return Config.FOVEnable end, function(v) Config.FOVEnable = v end, 3)
makeToggle(pageSet, "性能优化模式", function() return Config.Optimize end, function(v) Config.Optimize = v end, 4)
hint(pageSet, "视角锁定与准星互不影响：\n右键自瞄管转镜头，Shift 镜头锁定管准星。", 40, 5)

--===================== 标签 =====================
local pages = {
	{ name = "描边透视", frame = pageESP },
	{ name = "碰撞箱", frame = pageBox },
	{ name = "物品", frame = pageItem },
	{ name = "预判", frame = pagePred },
	{ name = "准星", frame = pageCross },
	{ name = "设置", frame = pageSet },
}

local tabButtons = {}

local function selectTab(idx)
	for i, t in ipairs(pages) do
		t.frame.Visible = (i == idx)
		local b = tabButtons[i]
		if b then
			if i == idx then
				b.btn.BackgroundTransparency = 0
				b.btn.BackgroundColor3 = C.card
				b.lbl.TextColor3 = C.text
			else
				b.btn.BackgroundTransparency = 1
				b.lbl.TextColor3 = C.sub
			end
		end
	end
end

for i, t in ipairs(pages) do
	local btn = newInst("TextButton", {
		Size = UDim2.new(1, 0, 0, 34),
		BackgroundColor3 = C.card,
		BackgroundTransparency = 1,
		BorderSizePixel = 0,
		AutoButtonColor = false,
		LayoutOrder = i,
		Text = "",
		ZIndex = 12,
	}, Sidebar)
	corner(btn, 9)

	local lbl = newInst("TextLabel", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Font = Enum.Font.GothamMedium,
		TextSize = 13,
		TextColor3 = C.sub,
		TextXAlignment = Enum.TextXAlignment.Left,
		Text = t.name,
		ZIndex = 13,
	}, btn)
	local lpad = Instance.new("UIPadding")
	lpad.PaddingLeft = UDim.new(0, 12)
	lpad.Parent = lbl

	btn.MouseButton1Click:Connect(function()
		selectTab(i)
	end)

	tabButtons[i] = { btn = btn, lbl = lbl }
end

selectTab(1)

--===================== 拖拽 =====================
do
	local dragging, dragStart, startPos = false, nil, nil

	TitleBar.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch then
			dragging = true
			dragStart = input.Position
			startPos = Main.Position
		end
	end)

	UserInputService.InputChanged:Connect(function(input)
		if dragging and (input.UserInputType == Enum.UserInputType.MouseMovement
			or input.UserInputType == Enum.UserInputType.Touch) then
			local d = input.Position - dragStart
			Main.Position = UDim2.new(
				startPos.X.Scale, startPos.X.Offset + d.X,
				startPos.Y.Scale, startPos.Y.Offset + d.Y
			)
		end
	end)

	UserInputService.InputEnded:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.MouseButton1
			or input.UserInputType == Enum.UserInputType.Touch then
			dragging = false
		end
	end)
end

--===================== 窗口按钮 =====================
local collapsed = false

local function setCollapsed(state)
	collapsed = state
	TweenService:Create(Main, TweenInfo.new(0.2, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), {
		Size = collapsed and UDim2.fromOffset(WIN_W, 44) or UDim2.fromOffset(WIN_W, WIN_H),
	}):Play()
	Body.Visible = not collapsed
end

closeBtn.MouseButton1Click:Connect(function()
	Main.Visible = false
	setStatus("面板已隐藏，Delete 展开")
end)

collapseBtn.MouseButton1Click:Connect(function()
	setCollapsed(not collapsed)
end)

local allOff = false
powerBtn.MouseButton1Click:Connect(function()
	allOff = not allOff
	Config.ESP = not allOff
	Config.Hitbox = not allOff
	Config.DamageBox = not allOff
	Config.Predict = not allOff
	Config.Cross.Enabled = not allOff
	setStatus(allOff and "全部功能已关闭" or "全部功能已开启")
end)

--===================== 手持轮询 =====================
RunService.Heartbeat:Connect(function(dt)
	heldTimer = heldTimer + dt
	if heldTimer < 0.25 then return end
	heldTimer = 0

	heldKeys, heldPrimary = getHeldKeys()

	if itemLabel and itemLabel.Parent then
		local matched = heldMatched()
		if heldPrimary then
			itemLabel.Text = "当前手持：" .. heldPrimary .. (matched and "  ✔已记录" or "")
			itemLabel.TextColor3 = matched and C.green or C.text
		elseif heldKeys and next(heldKeys) ~= nil then
			itemLabel.Text = "当前手持：" .. tostring((next(heldKeys))) .. (matched and "  ✔已记录" or "")
			itemLabel.TextColor3 = matched and C.green or C.text
		else
			itemLabel.Text = "当前手持：无"
			itemLabel.TextColor3 = C.sub
		end
	end
end)

--===================== 视线缓存 =====================
local function visibleCached(t, char, hrp)
	local now = os.clock()
	if t.visAt and (now - t.visAt) < 0.10 then
		return t.vis
	end
	t.vis = isVisible(char, hrp)
	t.visAt = now
	return t.vis
end

--===================== ESP / 碰撞箱 / 预判 主循环 =====================
local espAcc = 0

RunService.Heartbeat:Connect(function(dt)
	espAcc = espAcc + dt
	if espAcc < (Config.Optimize and 0.12 or 0.06) then return end
	espAcc = 0

	local c = cam()
	if not c then return end
	local camPos = c.CFrame.Position

	for plr, t in pairs(Track) do
		if t.dot then t.dot.Visible = false end
		if t.dotText then t.dotText.Visible = false end

		local char = t.char
		if char and char.Parent then
			local hrp = char:FindFirstChild("HumanoidRootPart")
			local hum = char:FindFirstChildOfClass("Humanoid")
			local alive = hum ~= nil and hum.Health > 0
			local dist = hrp and (hrp.Position - camPos).Magnitude or math.huge
			local inRange = alive and (not (Config.Optimize and dist > Config.MaxDist))

			-- 描边
			if t.highlight then
				if not Config.ESP or not inRange then
					t.highlight.Enabled = false
				else
					local ally = isAlly(plr)
					if ally and not Config.ESPAlly then
						t.highlight.Enabled = false
					else
						t.highlight.Enabled = true

						local visible = false
						if hrp then
							local _, onScreen = c:WorldToViewportPoint(hrp.Position)
							if Config.Optimize and not onScreen and t.vis ~= nil then
								visible = t.vis
							else
								visible = visibleCached(t, char, hrp)
							end
						end

						if ally then
							t.highlight.FillColor = visible
								and Color3.fromRGB(255, 255, 255)
								or Color3.fromRGB(150, 150, 155)
							t.highlight.OutlineColor = visible
								and Color3.fromRGB(255, 255, 255)
								or Color3.fromRGB(110, 110, 115)
						else
							t.highlight.FillColor = visible
								and Color3.fromRGB(255, 69, 58)
								or Color3.fromRGB(48, 209, 88)
							t.highlight.OutlineColor = t.highlight.FillColor
						end
					end
				end
			end

			-- 受击箱
			if t.hitbox then
				if Config.Hitbox and inRange then
					t.hitbox.Parent = AdornHolder
					if hrp then t.hitbox.Size = hrp.Size end
				else
					t.hitbox.Parent = nil
				end
			end

			-- 伤害箱
			for _, b in ipairs(t.boxes) do
				if string.sub(b.Name, 1, 4) == "Dmg_" then
					b.Parent = (Config.DamageBox and inRange) and AdornHolder or nil
				end
			end

			-- 预判点
			if Config.Predict and inRange and hrp then
				local ally = isAlly(plr)
				if (not ally) or Config.PredictAlly then
					local v = hrp.AssemblyLinearVelocity
					local hv = Vector3.new(v.X, 0, v.Z)
					if hv.Magnitude > 2 then
						local p = hrp.Position + hv * Config.PredictTime
						local sp, onScreen = c:WorldToViewportPoint(p)
						if onScreen then
							if not t.dot then
								t.dot = newInst("Frame", {
									Name = "PredDot",
									Size = UDim2.fromOffset(12, 12),
									BackgroundColor3 = Color3.fromRGB(255, 170, 0),
									BackgroundTransparency = 0.15,
									BorderSizePixel = 0,
									Visible = false,
									ZIndex = 6,
								}, Overlay)
								circle(t.dot)
								stroke(t.dot, Color3.fromRGB(0, 0, 0), 1, 0.55)

								t.dotText = newInst("TextLabel", {
									Name = "PredText",
									BackgroundTransparency = 1,
									Size = UDim2.fromOffset(90, 14),
									Font = Enum.Font.GothamBold,
									TextSize = 11,
									TextColor3 = Color3.fromRGB(255, 255, 255),
									TextStrokeTransparency = 0.4,
									Text = "",
									Visible = false,
									ZIndex = 6,
								}, Overlay)
							end

							t.dot.Visible = true
							t.dotText.Visible = true
							t.dot.BackgroundColor3 = ally
								and Color3.fromRGB(0, 255, 200)
								or Color3.fromRGB(255, 170, 0)
							t.dot.Position = UDim2.fromOffset(sp.X - 6, sp.Y - 6)
							t.dotText.Position = UDim2.fromOffset(sp.X + 9, sp.Y - 7)
							t.dotText.Text = string.format("%.0f", hv.Magnitude)
						end
					end
				end
			end
		else
			if t.highlight and t.highlight.Enabled then
				t.highlight.Enabled = false
			end
			if t.hitbox and t.hitbox.Parent then
				t.hitbox.Parent = nil
			end
			for _, b in ipairs(t.boxes) do
				if string.sub(b.Name, 1, 4) == "Dmg_" and b.Parent then
					b.Parent = nil
				end
			end
		end
	end
end)

--===================== FOV =====================
local originalFOV = nil

RunService.Heartbeat:Connect(function()
	local c = cam()
	if not c then return end

	if Config.FOVEnable and heldMatched() then
		if not originalFOV then
			originalFOV = c.FieldOfView
		end
		if math.abs(c.FieldOfView - Config.FOVValue) > 0.05 then
			c.FieldOfView = Config.FOVValue
		end
	elseif originalFOV then
		c.FieldOfView = originalFOV
		originalFOV = nil
	end
end)

--===================== 目标查找 =====================
local function findLockTarget()
	local c = cam()
	if not c then return nil end
	local origin = c.CFrame.Position
	local look = c.CFrame.LookVector
	local best, bestScore = nil, math.huge

	for plr, t in pairs(Track) do
		if plr ~= LP and t.char and t.char.Parent then
			local hum = t.char:FindFirstChildOfClass("Humanoid")
			local hrp = t.char:FindFirstChild("HumanoidRootPart")
			if hum and hum.Health > 0 and hrp and not isAlly(plr) then
				local delta = hrp.Position - origin
				local d = delta.Magnitude
				if d > 5 and d < 500 then
					local dot = look:Dot(delta.Unit)
					if dot > 0.55 then
						local score = d * (2 - dot)
						if score < bestScore then
							bestScore = score
							best = hrp.Position
						end
					end
				end
			end
		end
	end

	return best
end

--===================== 准星目标 =====================
local function getCrosshairTarget()
	local c = cam()
	if not c then return nil, nil end

	local v = c.ViewportSize
	local ray = c:ViewportPointToRay(v.X / 2, v.Y / 2)

	local params = newRaycastParams()
	local filter = {}
	if LP.Character then
		table.insert(filter, LP.Character)
	end
	params.FilterDescendantsInstances = filter

	local hit = Workspace:Raycast(ray.Origin, ray.Direction * 600, params)
	if not hit or not hit.Instance then
		return nil, nil
	end

	local plr = ownerPlayer(hit.Instance)
	if not plr or plr == LP then
		return nil, nil
	end

	local hum = plr.Character and plr.Character:FindFirstChildOfClass("Humanoid")
	if not hum or hum.Health <= 0 then
		return nil, nil
	end

	return plr, isAlly(plr) and "ally" or "enemy"
end

--===================== 发送按键 =====================
local function sendKey(keycode)
	local ok = pcall(function()
		VirtualInputManager:SendKeyEvent(true, keycode, false, game)
	end)
	task.wait(0.03)
	pcall(function()
		VirtualInputManager:SendKeyEvent(false, keycode, false, game)
	end)

	if not ok then
		pcall(function()
			if typeof(keypress) == "function" then
				keypress(0x46)
				task.wait(0.03)
				keyrelease(0x46)
			end
		end)
	end
end

--===================== 左键 =====================
local function leftClick()
	local done = false

	pcall(function()
		if typeof(mouse1press) == "function" then
			mouse1press()
			done = true
			task.delay(0.02, function()
				pcall(function() mouse1release() end)
			end)
		end
	end)
	if done then return end

	pcall(function()
		local c = cam()
		local v = (c and c.ViewportSize) or Vector2.new(640, 480)
		VirtualInputManager:SendMouseButtonEvent(v.X / 2, v.Y / 2, 1, true, game, 0)
		VirtualInputManager:SendMouseButtonEvent(v.X / 2, v.Y / 2, 1, false, game, 0)
	end)
end

--===================== 输入 =====================
local function canLock()
	if not Config.LockOn then return false end
	if not heldKeys then return false end
	return heldMatched()
end

UserInputService.InputBegan:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton2 then
		if canLock() then
			local target = findLockTarget()
			if target then
				locked = true
				lockPos = target
				lockReady = true
				setStatus("已锁定目标")

				if Config.AutoF then
					task.delay(0.12, function()
						if locked and lockReady then
							sendKey(Enum.KeyCode.F)
							setStatus("已发送 F")
						end
					end)
				end
			else
				setStatus("未找到可锁定目标")
			end
		end
	elseif input.KeyCode == Enum.KeyCode.Delete then
		Main.Visible = not Main.Visible
		if Main.Visible then
			setCollapsed(collapsed)
		end
	end
end)

UserInputService.InputEnded:Connect(function(input)
	if input.UserInputType == Enum.UserInputType.MouseButton2 then
		locked = false
		lockPos = nil
		lockReady = false
	end
end)

RunService:BindToRenderStep("MeowLockCam", Enum.RenderPriority.Camera.Value + 1, function()
	if not locked or not lockPos then return end
	local c = cam()
	if not c then return end
	local pos = c.CFrame.Position
	if (lockPos - pos).Magnitude < 0.1 then return end
	c.CFrame = CFrame.lookAt(pos, lockPos)
end)

--===================== 准星渲染 + 自动开火 =====================
local fireTimer = 0

RunService.RenderStepped:Connect(function(dt)
	local show = Config.Cross.Enabled and isShiftLocked() and heldMatched()
	CrossRoot.Visible = show

	if not show then
		fireTimer = 0
		return
	end

	local plr, kind = getCrosshairTarget()

	if kind == "enemy" then
		setCrossColor(Config.Cross.Enemy)
	elseif kind == "ally" then
		setCrossColor(Config.Cross.Ally)
	else
		setCrossColor(Config.Cross.Base)
	end

	if Config.Cross.AutoFire and kind == "enemy" then
		fireTimer = fireTimer - dt
		if fireTimer <= 0 then
			fireTimer = Config.Cross.FireDelay
			leftClick()
		end
	else
		fireTimer = 0
	end
end)

--===================== 收尾 =====================
setStatus("就绪 · Delete 展开")
print("[猫猫] 加载完成喵")