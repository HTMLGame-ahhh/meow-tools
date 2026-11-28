--==============================================================
--  猫猫客户端助手  |  Highlight ESP · Hitbox · Item Watch · Aim Lock
--  打开 / 收起面板： RightShift
--  纯客户端运行，不涉及任何服务端逻辑
--==============================================================

local Players             = game:GetService("Players")
local RunService          = game:GetService("RunService")
local UserInputService    = game:GetService("UserInputService")
local TweenService        = game:GetService("TweenService")
local Workspace           = game:GetService("Workspace")
local VirtualInputManager = game:GetService("VirtualInputManager")

local LP = Players.LocalPlayer
local PG = LP:WaitForChild("PlayerGui")

local function cam()
	return Workspace.CurrentCamera
end

--===================== GUI 容器 =====================
local function guiParent()
	local ok, hid = pcall(function()
		if typeof(gethui) == "function" then
			return gethui()
		end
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
	ESP          = true,
	ESPAlly      = true,
	Hitbox       = false,
	DamageBox    = false,
	Predict      = false,
	PredictAlly  = false,
	PredictTime  = 0.30,
	ItemWatch    = true,
	FOVEnable    = true,
	FOVValue     = 85,
	LockOn       = true,
	AutoF        = true,
	SavedIds     = {},
	CustomAllyCheck = nil, -- function(plr) return true/false end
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
		local raw = readfile(SAVE_FILE) or ""
		for line in string.gmatch(raw, "[^\r\n]+") do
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
	if parent then
		inst.Parent = parent
	end
	return inst
end

local function corner(inst, r)
	local c = Instance.new("UICorner")
	c.CornerRadius = UDim.new(0, r or 12)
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
local itemLabel   = nil
local heldIdCache = nil
local heldIdTimer = 0

--===================== 队友 / 敌人判定 =====================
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

--===================== 手持物品 ID =====================
local function getHeldToolId(char)
	if not char then return nil end

	local tool = char:FindFirstChildOfClass("Tool")
	if tool then
		for _, attr in ipairs({ "ItemId", "ID", "Id", "WeaponId" }) do
			local ok, v = pcall(function() return tool:GetAttribute(attr) end)
			if ok and v ~= nil then
				return tostring(v)
			end
		end
		return tool.Name
	end

	local hum = char:FindFirstChildOfClass("Humanoid")
	if hum then
		for _, attr in ipairs({ "EquippedTool", "ToolId", "WeaponId", "ItemId" }) do
			local ok, v = pcall(function() return hum:GetAttribute(attr) end)
			if ok and v ~= nil then
				return tostring(v)
			end
		end
	end

	for _, inst in ipairs(char:GetChildren()) do
		for _, attr in ipairs({ "ItemId", "WeaponId", "ID" }) do
			local ok, v = pcall(function() return inst:GetAttribute(attr) end)
			if ok and v ~= nil then
				return tostring(v)
			end
		end
	end
	return nil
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
			if not t.dmgbox then
				t.dmgbox = b
			end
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
		if t and t.highlight then
			t.highlight:Destroy()
			t.highlight = nil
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
local WIN_W = math.clamp(math.floor(vp.X - 80), 340, 520)
local WIN_H = math.clamp(math.floor(vp.Y - 120), 260, 360)

--===================== 预判点覆盖层 =====================
local Overlay = newInst("Frame", {
	Name = "MeowOverlay",
	Size = UDim2.fromScale(1, 1),
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	ZIndex = 5,
}, Screen)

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
	corner(b, 6)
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
	Text = "猫猫助手  ·  RightShift 展开",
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

--===================== 组件：开关 =====================
local function makeToggle(parent, text, get, set, order)
	local row = newInst("Frame", {
		Size = UDim2.new(1, 0, 0, 38),
		BackgroundColor3 = C.card,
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
	corner(knob, 11)

	local btn = newInst("TextButton", {
		Size = UDim2.fromScale(1, 1),
		BackgroundTransparency = 1,
		Text = "",
		ZIndex = 15,
	}, row)

	local state = get()

	local function render(anim)
		if state then
			if anim then
				TweenService:Create(track, TweenInfo.new(0.16), { BackgroundColor3 = C.accent }):Play()
				TweenService:Create(knob, TweenInfo.new(0.16, Enum.EasingStyle.Quad), { Position = UDim2.fromOffset(20, 2) }):Play()
			else
				track.BackgroundColor3 = C.accent
				knob.Position = UDim2.fromOffset(20, 2)
			end
		else
			if anim then
				TweenService:Create(track, TweenInfo.new(0.16), { BackgroundColor3 = C.deep }):Play()
				TweenService:Create(knob, TweenInfo.new(0.16, Enum.EasingStyle.Quad), { Position = UDim2.fromOffset(2, 2) }):Play()
			else
				track.BackgroundColor3 = C.deep
				knob.Position = UDim2.fromOffset(2, 2)
			end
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

--===================== 组件：页面 =====================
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

--===================== 页面 1：描边透视 =====================
local pageESP = makePage()
pageTitle(pageESP, "描边透视", 0)
makeToggle(pageESP, "启用描边透视", function() return Config.ESP end, function(v) Config.ESP = v end, 1)
makeToggle(pageESP, "同时描边队友", function() return Config.ESPAlly end, function(v) Config.ESPAlly = v end, 2)

newInst("TextLabel", {
	Size = UDim2.new(1, 0, 0, 46),
	BackgroundTransparency = 1,
	Font = Enum.Font.Gotham,
	TextSize = 11,
	TextColor3 = C.sub,
	TextXAlignment = Enum.TextXAlignment.Left,
	TextWrapped = true,
	Text = "敌人 · 墙后绿色 / 出墙红色\n队友 · 墙后灰色 / 出墙白色",
	LayoutOrder = 3,
	ZIndex = 12,
}, pageESP)

--===================== 页面 2：碰撞箱 =====================
local pageBox = makePage()
pageTitle(pageBox, "碰撞箱", 0)
makeToggle(pageBox, "受击碰撞箱显示", function() return Config.Hitbox end, function(v) Config.Hitbox = v end, 1)
makeToggle(pageBox, "伤害箱显示", function() return Config.DamageBox end, function(v) Config.DamageBox = v end, 2)

newInst("TextLabel", {
	Size = UDim2.new(1, 0, 0, 40),
	BackgroundTransparency = 1,
	Font = Enum.Font.Gotham,
	TextSize = 11,
	TextColor3 = C.sub,
	TextXAlignment = Enum.TextXAlignment.Left,
	TextWrapped = true,
	Text = "橙色 = 受击判定主体\n红色 = 伤害部位（头 / 躯干）",
	LayoutOrder = 3,
	ZIndex = 12,
}, pageBox)

--===================== 页面 3：物品 =====================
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
	TextSize = 13,
	TextColor3 = C.sub,
	TextXAlignment = Enum.TextXAlignment.Left,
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
	AutoButtonColor = true,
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
	PlaceholderText = "手动输入物品 ID",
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

local idList = newInst("ScrollingFrame", {
	Size = UDim2.new(1, 0, 1, -150),
	BackgroundColor3 = C.card,
	BackgroundTransparency = 1,
	BorderSizePixel = 0,
	ScrollBarThickness = 3,
	ScrollBarImageColor3 = C.deep,
	CanvasSize = UDim2.fromOffset(0, 0),
	LayoutOrder = 3,
	ZIndex = 12,
}, pageItem)

newInst("UIListLayout", {
	Padding = UDim.new(0, 4),
	SortOrder = Enum.SortOrder.LayoutOrder,
}, idList)

local function refreshIdList()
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
	if not heldIdCache then
		setStatus("未检测到手持物品")
		return
	end
	Config.SavedIds[heldIdCache] = true
	saveIds()
	refreshIdList()
	setStatus("已记录 " .. heldIdCache)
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

--===================== 页面 4：预判 =====================
local pagePred = makePage()
pageTitle(pagePred, "移动预判", 0)
makeToggle(pagePred, "启用移动预判", function() return Config.Predict end, function(v) Config.Predict = v end, 1)
makeToggle(pagePred, "预判时包含队友", function() return Config.PredictAlly end, function(v) Config.PredictAlly = v end, 2)

local timeRow = newInst("Frame", {
	Size = UDim2.new(1, 0, 0, 38),
	BackgroundColor3 = C.card,
	BorderSizePixel = 0,
	LayoutOrder = 3,
	ZIndex = 12,
}, pagePred)
corner(timeRow, 10)

local timeLabel = newInst("TextLabel", {
	Size = UDim2.new(1, -110, 1, 0),
	Position = UDim2.fromOffset(12, 0),
	BackgroundTransparency = 1,
	Font = Enum.Font.GothamMedium,
	TextSize = 13,
	TextColor3 = C.text,
	TextXAlignment = Enum.TextXAlignment.Left,
	Text = string.format("预测时间 %.2fs", Config.PredictTime),
	ZIndex = 13,
}, timeRow)

local function stepBtn(text, x, delta)
	local b = newInst("TextButton", {
		Size = UDim2.fromOffset(34, 26),
		Position = UDim2.new(1, x, 0.5, -13),
		BackgroundColor3 = C.deep,
		BorderSizePixel = 0,
		Font = Enum.Font.GothamBold,
		TextSize = 15,
		TextColor3 = C.text,
		Text = text,
		ZIndex = 13,
	}, timeRow)
	corner(b, 8)
	b.MouseButton1Click:Connect(function()
		Config.PredictTime = math.clamp(Config.PredictTime + delta, 0.05, 1.5)
		timeLabel.Text = string.format("预测时间 %.2fs", Config.PredictTime)
	end)
end
stepBtn("-", -88, -0.05)
stepBtn("+", -48, 0.05)

newInst("TextLabel", {
	Size = UDim2.new(1, 0, 0, 40),
	BackgroundTransparency = 1,
	Font = Enum.Font.Gotham,
	TextSize = 11,
	TextColor3 = C.sub,
	TextXAlignment = Enum.TextXAlignment.Left,
	TextWrapped = true,
	Text = "橙色点 = 敌人下一步位置（旁附速度 m/s）\n青绿点 = 队友下一步位置",
	LayoutOrder = 4,
	ZIndex = 12,
}, pagePred)

--===================== 页面 5：设置 =====================
local pageSet = makePage()
pageTitle(pageSet, "锁定与视野", 0)
makeToggle(pageSet, "右键自动锁定视角", function() return Config.LockOn end, function(v) Config.LockOn = v end, 1)
makeToggle(pageSet, "锁定后自动按 F", function() return Config.AutoF end, function(v) Config.AutoF = v end, 2)
makeToggle(pageSet, "持记录物品时视距 85", function() return Config.FOVEnable end, function(v) Config.FOVEnable = v end, 3)

newInst("TextLabel", {
	Size = UDim2.new(1, 0, 0, 60),
	BackgroundTransparency = 1,
	Font = Enum.Font.Gotham,
	TextSize = 11,
	TextColor3 = C.sub,
	TextXAlignment = Enum.TextXAlignment.Left,
	TextWrapped = true,
	Text = "手持已记录的物品 ID 时，自动把视距调成 85；\n按住鼠标右键可自动把视角锁定到最近的敌人，\n并自动发送一次 F 键。",
	LayoutOrder = 4,
	ZIndex = 12,
}, pageSet)

--===================== 标签 =====================
local pages = {
	{ name = "描边透视", frame = pageESP },
	{ name = "碰撞箱", frame = pageBox },
	{ name = "物品", frame = pageItem },
	{ name = "预判", frame = pagePred },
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
	local lp = Instance.new("UIPadding")
	lp.PaddingLeft = UDim.new(0, 12)
	lp.Parent = lbl

	btn.MouseButton1Click:Connect(function()
		selectTab(i)
	end)

	tabButtons[i] = { btn = btn, lbl = lbl }
end

selectTab(1)

--===================== 拖拽 =====================
do
	local dragging = false
	local dragStart = nil
	local startPos = nil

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
			local delta = input.Position - dragStart
			Main.Position = UDim2.new(
				startPos.X.Scale, startPos.X.Offset + delta.X,
				startPos.Y.Scale, startPos.Y.Offset + delta.Y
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
	setStatus("面板已隐藏，RightShift 展开")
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
	setStatus(allOff and "全部功能已关闭" or "全部功能已开启")
end)

--===================== 手持 ID 轮询 =====================
RunService.Heartbeat:Connect(function(dt)
	heldIdTimer = heldIdTimer + dt
	if heldIdTimer < 0.2 then return end
	heldIdTimer = 0

	heldIdCache = getHeldToolId(LP.Character)

	if itemLabel and itemLabel.Parent then
		if heldIdCache then
			local saved = Config.SavedIds[heldIdCache] == true
			itemLabel.Text = "当前手持：" .. heldIdCache .. (saved and "  ✔已记录" or "")
			itemLabel.TextColor3 = saved and C.green or C.text
		else
			itemLabel.Text = "当前手持：无"
			itemLabel.TextColor3 = C.sub
		end
	end
end)

--===================== 透视 / 碰撞箱 / 预判 主循环 =====================
local espAcc = 0

RunService.Heartbeat:Connect(function(dt)
	espAcc = espAcc + dt
	if espAcc < 0.06 then return end
	espAcc = 0

	local c = cam()
	if not c then return end

	for plr, t in pairs(Track) do
		local char = t.char
		if char and char.Parent then
			local hrp = char:FindFirstChild("HumanoidRootPart")
			local hum = char:FindFirstChildOfClass("Humanoid")
			local alive = hum ~= nil and hum.Health > 0

			-- 描边
			if t.highlight then
				if not Config.ESP or not alive then
					t.highlight.Enabled = false
				else
					local ally = isAlly(plr)
					if ally and not Config.ESPAlly then
						t.highlight.Enabled = false
					else
						t.highlight.Enabled = true
						local visible = hrp and isVisible(char, hrp) or false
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

			-- 受击碰撞箱
			if t.hitbox then
				if Config.Hitbox and alive then
					t.hitbox.Parent = AdornHolder
					if hrp then
						t.hitbox.Size = hrp.Size
					end
				else
					t.hitbox.Parent = nil
				end
			end

			-- 伤害箱
			for _, b in ipairs(t.boxes) do
				if string.sub(b.Name, 1, 4) == "Dmg_" then
					if Config.DamageBox and alive then
						b.Parent = AdornHolder
					else
						b.Parent = nil
					end
				end
			end

			-- 预判点
			local needDot = false
			if Config.Predict and alive and hrp then
				local ally = isAlly(plr)
				needDot = (not ally) or Config.PredictAlly
			end

			if needDot then
				local v = hrp.AssemblyLinearVelocity
				local hv = Vector3.new(v.X, 0, v.Z)

				if hv.Magnitude > 2 then
					local p = hrp.Position + hv * Config.PredictTime
					local sp, onScreen = c:WorldToViewportPoint(p)
					local ally = isAlly(plr)

					if onScreen then
						if not t.dot then
							t.dot = newInst("Frame", {
								Name = "PredDot",
								Size = UDim2.fromOffset(10, 10),
								BackgroundColor3 = Color3.fromRGB(255, 170, 0),
								BackgroundTransparency = 0.1,
								BorderSizePixel = 0,
								ZIndex = 6,
							}, Overlay)
							corner(t.dot, 5)
							stroke(t.dot, Color3.fromRGB(0, 0, 0), 1, 0.6)

							t.dotText = newInst("TextLabel", {
								Name = "PredText",
								BackgroundTransparency = 1,
								Size = UDim2.fromOffset(90, 14),
								Font = Enum.Font.GothamBold,
								TextSize = 11,
								TextColor3 = Color3.fromRGB(255, 255, 255),
								TextStrokeTransparency = 0.4,
								Text = "",
								ZIndex = 6,
							}, Overlay)
						end

						t.dot.Visible = true
						t.dotText.Visible = true
						t.dot.BackgroundColor3 = ally
							and Color3.fromRGB(0, 255, 200)
							or Color3.fromRGB(255, 170, 0)
						t.dot.Position = UDim2.fromOffset(sp.X - 5, sp.Y - 5)
						t.dotText.Position = UDim2.fromOffset(sp.X + 8, sp.Y - 7)
						t.dotText.Text = string.format("%.0f", hv.Magnitude)
					else
						if t.dot then t.dot.Visible = false end
						if t.dotText then t.dotText.Visible = false end
					end
				else
					if t.dot then t.dot.Visible = false end
					if t.dotText then t.dotText.Visible = false end
				end
			else
				if t.dot then t.dot.Visible = false end
				if t.dotText then t.dotText.Visible = false end
			end
		end
	end
end)

--===================== FOV =====================
local originalFOV = nil

RunService.Heartbeat:Connect(function()
	local c = cam()
	if not c then return end

	local should = Config.FOVEnable
		and heldIdCache ~= nil
		and Config.SavedIds[heldIdCache] == true

	if should then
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
				local pos = hrp.Position
				local delta = pos - origin
				local d = delta.Magnitude
				if d > 5 and d < 500 then
					local dot = look:Dot(delta.Unit)
					if dot > 0.55 then
						local score = d * (2 - dot)
						if score < bestScore then
							bestScore = score
							best = pos
						end
					end
				end
			end
		end
	end

	return best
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

--===================== 锁定视角 =====================
local locked    = false
local lockPos   = nil
local lockReady = false

local function canLock()
	if not Config.LockOn then return false end
	if not Config.ItemWatch then return false end
	if heldIdCache == nil then return false end
	if Config.SavedIds[heldIdCache] ~= true then return false end
	return true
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
	elseif input.KeyCode == Enum.KeyCode.RightShift then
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

--===================== 收尾 =====================
setStatus("就绪 · RightShift 展开")
print("[猫猫] 加载完成喵")