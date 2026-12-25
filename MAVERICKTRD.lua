-- PASTE THIS WHOLE FILE INTO THE STUDIO COMMAND BAR AND PRESS ENTER (not in Play mode)
local serverSource = [====[
-- SERVER: put in ServerScriptService as a Script. Delete the old AdminAllInOne script.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

---------------- settings ----------------
local EVERYONE_IS_ADMIN = true -- set to false before real players join
local ADMINS = {
	-- [123456789] = true,
}
local STATUE_SCRIPT, BAG_SCRIPT = "StatueScript", "BagScript"
local CHALLENGES_NAME = "challenge" -- lowercase
local AUTOWIN_HEIGHT = 3.5
local MAX_ACCESSORIES = 10
local ACCESSORY_TYPES = {Hat=true, Hair=true, Face=true, Neck=true, Shoulder=true, Front=true, Back=true, Waist=true}
local COLOR_PROPS = {"HeadColor", "TorsoColor", "LeftArmColor", "RightArmColor", "LeftLegColor", "RightLegColor"}

local voteLog, original, current, busy = {}, {}, {}, {}

local remote = Instance.new("RemoteFunction")
remote.Name = "CuteAdminRemote"
remote.Parent = ReplicatedStorage

-- Your game's voting code can add to the log with:
-- game.ServerStorage.RecordVote:Fire(voterPlayer, targetPlayer)
local recordVote = Instance.new("BindableEvent")
recordVote.Name = "RecordVote"
recordVote.Parent = ServerStorage
recordVote.Event:Connect(function(voter, target)
	table.insert(voteLog, os.date("!%H:%M:%S") .. "  " .. voter.DisplayName .. " → " .. target.DisplayName)
	if #voteLog > 50 then table.remove(voteLog, 1) end
end)

local function isAdmin(player)
	local isOwner = game.CreatorType == Enum.CreatorType.User and player.UserId == game.CreatorId
	return EVERYONE_IS_ADMIN or isOwner or ADMINS[player.UserId] == true
end

---------------- world features ----------------
local function ancestor(object, test)
	while object and object ~= workspace do
		if test(object) then return object end
		object = object.Parent
	end
	return nil
end

local function moveTo(player, position)
	if player.Character then
		player.Character:PivotTo(CFrame.new(position))
	end
end

local function goToItem(player, scriptName)
	for _, object in workspace:GetDescendants() do
		if object.Name == scriptName and object:IsA("LuaSourceContainer") then
			local item = ancestor(object.Parent, function(o) return o:IsA("PVInstance") end)
			if item then
				moveTo(player, item:GetPivot().Position + Vector3.new(0, 5, 0))
				return true, "Teleported!"
			end
		end
	end
	return false, "Item not found yet"
end

local function autoWin(player)
	for _, object in workspace:GetDescendants() do
		if object:IsA("TouchTransmitter") and object.Parent:IsA("BasePart")
			and ancestor(object.Parent, function(o) return o.Name:lower() == CHALLENGES_NAME end) then
			local part = object.Parent
			moveTo(player, part.Position + Vector3.new(0, part.Size.Y / 2 + AUTOWIN_HEIGHT, 0))
			return true, "Sent to the challenge!"
		end
	end
	return false, "No TouchInterest under Challenge yet"
end

---------------- avatar ----------------
local function getHumanoid(player)
	return player.Character and player.Character:FindFirstChildOfClass("Humanoid")
end

local function apply(humanoid, description)
	return pcall(function()
		humanoid:ApplyDescriptionAsync(description)
	end)
end

local function summary(description)
	local list = {}
	for _, a in description:GetAccessories(true) do
		table.insert(list, {id = a.AssetId, kind = a.AccessoryType.Name})
	end
	return {shirt = description.Shirt, pants = description.Pants, accessories = list}
end

local function validId(id)
	return type(id) == "number" and id > 0 and id < 2^53 and id % 1 == 0
end

-- each edit changes a copy of the description, then applies it
local edits = {
	equip = function(d, arg)
		if type(arg) ~= "table" or not validId(arg.id) or not ACCESSORY_TYPES[arg.kind] then return false end
		local list = d:GetAccessories(true)
		if #list >= MAX_ACCESSORIES then return false, "Remove an accessory first" end
		for _, a in list do
			if a.AssetId == arg.id then return false, "Already wearing it" end
		end
		table.insert(list, {AssetId = arg.id, AccessoryType = Enum.AccessoryType[arg.kind], IsLayered = false})
		d:SetAccessories(list, true)
		return true
	end,
	remove = function(d, id)
		local list = d:GetAccessories(true)
		for i = #list, 1, -1 do
			if list[i].AssetId == id then table.remove(list, i) end
		end
		d:SetAccessories(list, true)
		return true
	end,
	shirt = function(d, id)
		if id ~= 0 and not validId(id) then return false end
		d.Shirt = id
		return true
	end,
	pants = function(d, id)
		if id ~= 0 and not validId(id) then return false end
		d.Pants = id
		return true
	end,
	skin = function(d, color)
		if typeof(color) ~= "Color3" then return false end
		for _, prop in COLOR_PROPS do d[prop] = color end
		return true
	end,
	skinReset = function(d, _, first)
		for _, prop in COLOR_PROPS do d[prop] = first[prop] end
		return true
	end,
}

local function avatar(player, action, arg)
	local humanoid = getHumanoid(player)
	if not humanoid then return false, "Wait for your character to load" end
	if action == "state" then
		return true, "", summary(humanoid:GetAppliedDescription())
	end
	if busy[player] then return false, "Still applying, one moment" end

	local id = player.UserId
	original[id] = original[id] or humanoid:GetAppliedDescription()
	local description
	if action == "reset" then
		description = original[id]:Clone()
	else
		if not edits[action] then return false, "Unknown action" end
		description = humanoid:GetAppliedDescription()
		local ok, why = edits[action](description, arg, original[id])
		if not ok then return false, why or "That item can't be used" end
	end

	busy[player] = true
	local ok = apply(humanoid, description)
	busy[player] = nil
	if not ok then return false, "Roblox couldn't load that item" end
	current[id] = action ~= "reset" and description or nil
	return true, action == "reset" and "Original avatar restored" or "Applied!", summary(humanoid:GetAppliedDescription())
end

---------------- requests ----------------
remote.OnServerInvoke = function(player, action, arg)
	if action == "isAdmin" then return isAdmin(player) end
	if not isAdmin(player) then return false, "Not allowed" end
	if action == "statue" then return goToItem(player, STATUE_SCRIPT) end
	if action == "bag" then return goToItem(player, BAG_SCRIPT) end
	if action == "autowin" then return autoWin(player) end
	if action == "log" then return true, "", voteLog end
	return avatar(player, action, arg)
end

-- keep the custom look after respawning
local function watch(player)
	player.CharacterAppearanceLoaded:Connect(function(character)
		local saved = current[player.UserId]
		local humanoid = character:FindFirstChildOfClass("Humanoid")
		if saved and humanoid then
			task.defer(apply, humanoid, saved)
		end
	end)
end
Players.PlayerAdded:Connect(watch)
for _, player in Players:GetPlayers() do watch(player) end

Players.PlayerRemoving:Connect(function(player)
	original[player.UserId], current[player.UserId], busy[player] = nil, nil, nil
end)
]====]

local clientSource = [====[
-- CLIENT: put in StarterPlayer > StarterPlayerScripts as a LocalScript.
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")
local AvatarEditorService = game:GetService("AvatarEditorService")
local MarketplaceService = game:GetService("MarketplaceService")

local player = Players.LocalPlayer
local playerGui = player:WaitForChild("PlayerGui")
local remote = ReplicatedStorage:WaitForChild("CuteAdminRemote")
if not remote:InvokeServer("isAdmin") then return end

----------------------------------------------------------------
-- FEATURE LOGIC (no menu code here)
----------------------------------------------------------------
local Features = {FLY_SPEED = 60}

-- Fly
local flyParts, flyStep, velocity = {}, nil, Vector3.zero
Features.touchVertical = 0

local function getControls()
	local module = player:WaitForChild("PlayerScripts"):WaitForChild("PlayerModule")
	return require(module):GetControls()
end

local function down(...)
	for _, key in {...} do
		if UserInputService:IsKeyDown(key) then return true end
	end
	return false
end

function Features.setFly(on)
	local character = player.Character
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local root = character and character:FindFirstChild("HumanoidRootPart")
	if flyStep then flyStep:Disconnect() flyStep = nil end
	for _, object in flyParts do object:Destroy() end
	flyParts, velocity = {}, Vector3.zero
	if humanoid then humanoid.PlatformStand = false end
	if not on then
		if humanoid then humanoid:ChangeState(Enum.HumanoidStateType.GettingUp) end
		return false
	end
	if not (humanoid and root) then return false end

	local attachment = Instance.new("Attachment", root)
	local mover = Instance.new("LinearVelocity")
	mover.Attachment0 = attachment
	mover.RelativeTo = Enum.ActuatorRelativeTo.World
	mover.MaxForce = 1e7
	mover.VectorVelocity = Vector3.zero
	mover.Parent = root
	local turner = Instance.new("AlignOrientation")
	turner.Mode = Enum.OrientationAlignmentMode.OneAttachment
	turner.Attachment0 = attachment
	turner.MaxTorque = 1e7
	turner.Responsiveness = 30
	turner.CFrame = root.CFrame.Rotation
	turner.Parent = root
	flyParts = {mover, turner, attachment}
	humanoid.PlatformStand = true

	local controls = getControls()
	flyStep = RunService.RenderStepped:Connect(function(dt)
		local camera = workspace.CurrentCamera
		local direction = camera.CFrame:VectorToWorldSpace(controls:GetMoveVector())
		local vertical = Features.touchVertical
		if not UserInputService:GetFocusedTextBox() then
			if down(Enum.KeyCode.Space, Enum.KeyCode.E) then vertical += 1 end
			if down(Enum.KeyCode.LeftControl, Enum.KeyCode.Q) then vertical -= 1 end
		end
		direction += Vector3.new(0, vertical, 0)
		local target = direction.Magnitude > 0.05 and direction.Unit * Features.FLY_SPEED or Vector3.zero
		velocity = velocity:Lerp(target, math.min(1, dt * 8)) -- smooth start and stop
		mover.VectorVelocity = velocity
		local look = camera.CFrame.LookVector * Vector3.new(1, 0, 1)
		if look.Magnitude > 0.01 then
			turner.CFrame = CFrame.lookAt(Vector3.zero, look)
		end
	end)
	return true
end

-- Noclip
local noclipStep, changed = nil, {}
function Features.setNoclip(on)
	if noclipStep then noclipStep:Disconnect() noclipStep = nil end
	if on then
		noclipStep = RunService.Stepped:Connect(function()
			if not player.Character then return end
			for _, part in player.Character:GetDescendants() do
				if part:IsA("BasePart") and part.CanCollide then
					changed[part] = true
					part.CanCollide = false
				end
			end
		end)
	else
		for part in changed do part.CanCollide = true end
		changed = {}
	end
	return on
end

-- ESP
local espOn, markers = {}, {}
local ITEMS = {
	Statue = {script = "StatueScript", color = Color3.fromRGB(255, 196, 60)},
	Bag = {script = "BagScript", color = Color3.fromRGB(80, 210, 255)},
}
local espFolder = Instance.new("Folder") -- not a ScreenGui: nested BillboardGuis would not draw
espFolder.Name = "CuteEsp"
espFolder.Parent = playerGui

local function clearMarker(item)
	for _, object in markers[item].objects do object:Destroy() end
	markers[item] = nil
end

local function mark(item, name)
	local color = ITEMS[name].color
	local highlight = Instance.new("Highlight")
	highlight.Adornee = item
	highlight.FillColor = color
	highlight.DepthMode = Enum.HighlightDepthMode.AlwaysOnTop
	highlight.Parent = espFolder
	local board = Instance.new("BillboardGui")
	board.Adornee = item
	board.AlwaysOnTop = true
	board.Size = UDim2.fromOffset(140, 28)
	board.Parent = espFolder
	local label = Instance.new("TextLabel", board)
	label.Size = UDim2.fromScale(1, 1)
	label.BackgroundTransparency = 1
	label.TextColor3 = color
	label.TextStrokeTransparency = 0
	label.Font = Enum.Font.FredokaOne
	label.TextSize = 16
	markers[item] = {name = name, label = label, objects = {highlight, board}}
end

local function updateEsp()
	if next(espOn) then
		for _, object in workspace:GetDescendants() do
			if object:IsA("LuaSourceContainer") then
				for name, info in ITEMS do
					if espOn[name] and object.Name == info.script then
						local item = object.Parent
						while item and item ~= workspace and not item:IsA("PVInstance") do item = item.Parent end
						if item and item ~= workspace and not markers[item] then mark(item, name) end
					end
				end
			end
		end
	end
	local root = player.Character and player.Character:FindFirstChild("HumanoidRootPart")
	for item, marker in markers do
		if not item:IsDescendantOf(workspace) or not espOn[marker.name] then
			clearMarker(item)
		else
			local far = root and math.floor((item:GetPivot().Position - root.Position).Magnitude)
			marker.label.Text = marker.name .. (far and (" · " .. far) or "")
		end
	end
end

function Features.setEsp(name, on)
	espOn[name] = on or nil
	updateEsp()
	return on
end
task.spawn(function()
	while task.wait(0.5) do updateEsp() end
end)

-- Catalog search
function Features.search(keyword, assetType)
	local params = CatalogSearchParams.new()
	params.SearchKeyword = keyword
	params.AssetTypes = {assetType}
	return AvatarEditorService:SearchCatalogAsync(params)
end

-- Skin preview (only you see it until you press Apply)
local previewColors = {}
local BODY = {Head=1, Torso=1, UpperTorso=1, LowerTorso=1, ["Left Arm"]=1, ["Right Arm"]=1, ["Left Leg"]=1, ["Right Leg"]=1,
	LeftUpperArm=1, LeftLowerArm=1, LeftHand=1, RightUpperArm=1, RightLowerArm=1, RightHand=1,
	LeftUpperLeg=1, LeftLowerLeg=1, LeftFoot=1, RightUpperLeg=1, RightLowerLeg=1, RightFoot=1}
function Features.cancelPreview()
	for part, color in previewColors do part.Color = color end
	previewColors = {}
end
function Features.previewSkin(color)
	if not player.Character then return end
	for _, part in player.Character:GetChildren() do
		if part:IsA("BasePart") and BODY[part.Name] then
			previewColors[part] = previewColors[part] or part.Color
			part.Color = color
		end
	end
end

----------------------------------------------------------------
-- GUI
----------------------------------------------------------------
local rgb = Color3.fromRGB
local THEME = {
	back = rgb(255, 244, 250), card = rgb(255, 255, 255), pink = rgb(255, 140, 186),
	lilac = rgb(177, 150, 255), mint = rgb(110, 214, 170), text = rgb(92, 62, 104), soft = rgb(240, 228, 246),
}

local function tween(object, goal, time, style)
	TweenService:Create(object, TweenInfo.new(time or 0.2, style or Enum.EasingStyle.Quad), goal):Play()
end

local function make(class, props, parent)
	local object = Instance.new(class)
	for key, value in props do object[key] = value end
	object.Parent = parent
	return object
end

local function round(object, radius)
	make("UICorner", {CornerRadius = UDim.new(0, radius or 12)}, object)
end

local function label(parent, text, size, props)
	local l = make("TextLabel", {BackgroundTransparency = 1, Text = text, TextSize = size or 16,
		Font = Enum.Font.FredokaOne, TextColor3 = THEME.text, TextWrapped = true}, parent)
	for key, value in props or {} do l[key] = value end
	return l
end

local function button(parent, text, color, onClick)
	local b = make("TextButton", {AutoButtonColor = false, Text = text, TextSize = 15, Font = Enum.Font.FredokaOne,
		TextColor3 = THEME.text, BackgroundColor3 = color or THEME.soft, TextWrapped = true}, parent)
	round(b)
	local scale = make("UIScale", {}, b)
	b.MouseEnter:Connect(function() tween(scale, {Scale = 1.04}, 0.12) end)
	b.MouseLeave:Connect(function() tween(scale, {Scale = 1}, 0.12) end)
	b.MouseButton1Down:Connect(function() tween(scale, {Scale = 0.94}, 0.08) end)
	b.MouseButton1Up:Connect(function() tween(scale, {Scale = 1}, 0.2, Enum.EasingStyle.Back) end)
	if onClick then b.Activated:Connect(onClick) end
	return b
end

local gui = make("ScreenGui", {Name = "CuteMenu", ResetOnSpawn = false, ZIndexBehavior = Enum.ZIndexBehavior.Sibling}, playerGui)

local window = make("Frame", {AnchorPoint = Vector2.new(0.5, 0.5), Position = UDim2.fromScale(0.5, 0.5),
	Size = UDim2.fromOffset(440, 370), BackgroundColor3 = Color3.new(1, 1, 1), Visible = false}, gui)
round(window, 22)
make("UIGradient", {Rotation = 90, Color = ColorSequence.new(THEME.back, rgb(238, 232, 255))}, window)
make("UIStroke", {Color = THEME.pink, Thickness = 3}, window)
local windowScale = make("UIScale", {}, window)

label(window, "✿ Cute Panel ✿", 22, {Size = UDim2.new(1, 0, 0, 40), Active = true})

-- toast and loading spinner
local toast = label(gui, "", 16, {AnchorPoint = Vector2.new(0.5, 0), Position = UDim2.new(0.5, 0, 0, -60),
	Size = UDim2.fromOffset(280, 40), BackgroundColor3 = THEME.card, BackgroundTransparency = 0, ZIndex = 20})
round(toast)
make("UIStroke", {Color = THEME.lilac, Thickness = 2}, toast)
local toastId = 0
local function notify(text)
	toastId += 1
	local mine = toastId
	toast.Text = text
	tween(toast, {Position = UDim2.new(0.5, 0, 0, 12)}, 0.35, Enum.EasingStyle.Back)
	task.delay(2.5, function()
		if mine == toastId then tween(toast, {Position = UDim2.new(0.5, 0, 0, -60)}) end
	end)
end

local spinner = label(window, "✿", 26, {Size = UDim2.fromOffset(30, 30), Position = UDim2.fromOffset(12, 6),
	TextColor3 = THEME.pink, Visible = false})
local loading = 0
local function busy(amount)
	loading += amount
	spinner.Visible = loading > 0
end
RunService.RenderStepped:Connect(function(dt)
	if spinner.Visible then spinner.Rotation += dt * 300 end
end)

local function request(action, arg)
	busy(1)
	local ok, success, message, data = pcall(remote.InvokeServer, remote, action, arg)
	busy(-1)
	if not ok then notify("Something went wrong") return false end
	if message and message ~= "" then notify(message) end
	return success, data
end

-- open and close
local open = false
local function fit()
	local view = workspace.CurrentCamera.ViewportSize
	return math.min(1.15, (view.X - 20) / 440, (view.Y - 70) / 370)
end
local function setOpen(value)
	open = value
	if value then
		window.Visible = true
		windowScale.Scale = fit() * 0.6
		tween(windowScale, {Scale = fit()}, 0.35, Enum.EasingStyle.Back)
	else
		Features.cancelPreview()
		tween(windowScale, {Scale = 0.01}, 0.2)
		task.delay(0.2, function()
			if not open then window.Visible = false end
		end)
	end
end
workspace.CurrentCamera:GetPropertyChangedSignal("ViewportSize"):Connect(function()
	if open then windowScale.Scale = fit() end
end)
local opener = button(gui, "✿ Menu", THEME.pink, function() setOpen(not open) end)
opener.Size = UDim2.fromOffset(90, 38)
opener.Position = UDim2.new(0, 10, 0.3, 0)
local close = button(window, "✕", THEME.soft, function() setOpen(false) end)
close.Size = UDim2.fromOffset(30, 30)
close.Position = UDim2.new(1, -40, 0, 6)

-- a row of tabs with sliding pages
local function tabs(parent, names, onSwitch)
	local bar = make("Frame", {Size = UDim2.new(1, 0, 0, 30), BackgroundTransparency = 1}, parent)
	local holder = make("Frame", {Position = UDim2.fromOffset(0, 36), Size = UDim2.new(1, 0, 1, -36),
		BackgroundTransparency = 1, ClipsDescendants = true}, parent)
	local pages, buttons = {}, {}
	local function show(name)
		for other, page in pages do
			page.Visible = other == name
			tween(buttons[other], {BackgroundColor3 = other == name and THEME.pink or THEME.soft})
		end
		pages[name].Position = UDim2.fromOffset(40, 0)
		tween(pages[name], {Position = UDim2.new()}, 0.25)
		if onSwitch then onSwitch(name) end
	end
	for i, name in names do
		pages[name] = make("Frame", {Size = UDim2.fromScale(1, 1), BackgroundTransparency = 1, Visible = false}, holder)
		buttons[name] = button(bar, name, THEME.soft, function() show(name) end)
		buttons[name].Size = UDim2.new(1 / #names, -4, 1, 0)
		buttons[name].Position = UDim2.new((i - 1) / #names, 2, 0, 0)
	end
	return pages, show
end

local function scroller(parent, position, size, grid)
	local s = make("ScrollingFrame", {Position = position, Size = size, BackgroundTransparency = 1, BorderSizePixel = 0,
		ScrollBarThickness = 4, ScrollBarImageColor3 = THEME.lilac, CanvasSize = UDim2.new(),
		AutomaticCanvasSize = Enum.AutomaticSize.Y}, parent)
	if grid then
		make("UIGridLayout", {CellSize = grid, CellPadding = UDim2.fromOffset(6, 6), SortOrder = Enum.SortOrder.LayoutOrder}, s)
	else
		make("UIListLayout", {Padding = UDim.new(0, 6), SortOrder = Enum.SortOrder.LayoutOrder}, s)
	end
	make("UIPadding", {PaddingTop = UDim.new(0, 3), PaddingLeft = UDim.new(0, 4), PaddingRight = UDim.new(0, 8)}, s)
	return s
end

local body = make("Frame", {Position = UDim2.fromOffset(12, 44), Size = UDim2.new(1, -24, 1, -54), BackgroundTransparency = 1}, window)
local refreshLog, refreshWearing
local mainPages, showMain = tabs(body, {"Tools", "Avatar", "Vote Log"}, function(name)
	Features.cancelPreview()
	if name == "Vote Log" then task.spawn(refreshLog) end
end)

-- Tools tab
local tools = scroller(mainPages.Tools, UDim2.new(), UDim2.fromScale(1, 1))

local function toggle(text, callback)
	local on = false
	local row = button(tools, "", THEME.card)
	row.Size = UDim2.new(1, 0, 0, 40)
	label(row, text, 15, {Size = UDim2.new(1, -110, 1, 0), Position = UDim2.fromOffset(12, 0), TextXAlignment = Enum.TextXAlignment.Left})
	local state = label(row, "OFF", 13, {Size = UDim2.fromOffset(34, 40), Position = UDim2.new(1, -100, 0, 0)})
	local track = make("Frame", {Size = UDim2.fromOffset(48, 24), Position = UDim2.new(1, -60, 0.5, -12), BackgroundColor3 = THEME.soft}, row)
	round(track)
	local knob = make("Frame", {Size = UDim2.fromOffset(18, 18), Position = UDim2.fromOffset(3, 3), BackgroundColor3 = THEME.lilac}, track)
	round(knob, 9)
	local function set(value)
		on = callback(value) == true
		state.Text = on and "ON" or "OFF"
		tween(track, {BackgroundColor3 = on and THEME.mint or THEME.soft})
		tween(knob, {Position = UDim2.fromOffset(on and 27 or 3, 3)}, 0.25, Enum.EasingStyle.Back)
	end
	row.Activated:Connect(function()
		set(not on)
		notify(text .. (on and " is ON" or " is OFF"))
	end)
	return set
end

-- on-screen up/down buttons while flying
local pad = make("Frame", {Size = UDim2.fromOffset(56, 120), Position = UDim2.new(1, -70, 0.35, 0),
	BackgroundTransparency = 1, Visible = false}, gui)
for i, info in {{"▲", 1}, {"▼", -1}} do
	local b = button(pad, info[1], THEME.lilac)
	b.Size = UDim2.fromOffset(56, 56)
	b.Position = UDim2.fromOffset(0, (i - 1) * 62)
	b.InputBegan:Connect(function(input)
		if input.UserInputType == Enum.UserInputType.Touch or input.UserInputType == Enum.UserInputType.MouseButton1 then
			Features.touchVertical = info[2]
			input.Changed:Connect(function()
				if input.UserInputState == Enum.UserInputState.End then Features.touchVertical = 0 end
			end)
		end
	end)
end

local setFly = toggle("Fly (Space/E up, Ctrl/Q down)", function(on)
	local result = Features.setFly(on)
	pad.Visible = result
	Features.touchVertical = 0
	return result
end)
local setNoclip = toggle("Noclip", Features.setNoclip)
toggle("Statue ESP", function(on) return Features.setEsp("Statue", on) end)
toggle("Bag ESP", function(on) return Features.setEsp("Bag", on) end)
for _, info in {{"Go to Statue", "statue"}, {"Go to Bag", "bag"}, {"Auto Win", "autowin"}} do
	local b = button(tools, info[1], THEME.soft, function() request(info[2]) end)
	b.Size = UDim2.new(1, 0, 0, 36)
end

player.CharacterRemoving:Connect(function()
	setFly(false)
	setNoclip(false)
end)

-- Vote log tab
local logList = scroller(mainPages["Vote Log"], UDim2.new(), UDim2.new(1, 0, 1, -40))
local refresh = button(mainPages["Vote Log"], "Refresh", THEME.lilac, function() refreshLog() end)
refresh.Size = UDim2.new(1, 0, 0, 34)
refresh.Position = UDim2.new(0, 0, 1, -34)
function refreshLog()
	local ok, log = request("log")
	if not ok then return end
	for _, child in logList:GetChildren() do
		if child:IsA("TextLabel") then child:Destroy() end
	end
	if #log == 0 then label(logList, "No votes recorded yet ♡", 16, {Size = UDim2.new(1, 0, 0, 40)}) end
	for i = #log, 1, -1 do
		label(logList, log[i], 15, {Size = UDim2.new(1, 0, 0, 28), BackgroundColor3 = THEME.card, BackgroundTransparency = 0,
			LayoutOrder = #log - i})
	end
end

-- Avatar tab
local avatarPages, showAvatar = tabs(mainPages.Avatar, {"Items", "Shirts", "Pants", "Skin", "Wearing"}, function(name)
	Features.cancelPreview()
	if name == "Wearing" then task.spawn(refreshWearing) end
end)

local function thumbnail(id)
	return "rbxthumb://type=Asset&id=" .. id .. "&w=150&h=150"
end

local function card(parent, id, name, onClick)
	local b = button(parent, "", THEME.card, onClick)
	make("ImageLabel", {Size = UDim2.new(1, -8, 1, -34), Position = UDim2.fromOffset(4, 2), BackgroundTransparency = 1,
		Image = thumbnail(id), ScaleType = Enum.ScaleType.Fit}, b)
	local title = label(b, name or "Loading...", 11, {Size = UDim2.new(1, -6, 0, 30), Position = UDim2.new(0, 3, 1, -31)})
	if not name then
		task.spawn(function()
			local ok, info = pcall(MarketplaceService.GetProductInfo, MarketplaceService, id)
			title.Text = ok and info.Name or ("Item " .. id)
		end)
	end
	return b
end

-- search page used by Items, Shirts and Pants
local function browser(page, top, getType, onPick)
	local box = make("TextBox", {Position = UDim2.fromOffset(2, top), Size = UDim2.new(1, -84, 0, 30), Text = "",
		PlaceholderText = "Search, or paste an item ID", ClearTextOnFocus = false, Font = Enum.Font.FredokaOne,
		TextSize = 14, TextColor3 = THEME.text, BackgroundColor3 = THEME.card}, page)
	round(box)
	local grid = scroller(page, UDim2.fromOffset(0, top + 36), UDim2.new(1, 0, 1, -(top + 36)), UDim2.fromOffset(92, 112))
	local pages, serial, more = nil, 0, nil
	local function addResults(mine)
		for _, item in pages:GetCurrentPage() do
			if mine == serial and item.Id then
				card(grid, item.Id, item.Name, function() onPick(item.Id) end).LayoutOrder = #grid:GetChildren()
			end
		end
		if not pages.IsFinished then
			more = button(grid, "More ♡", THEME.lilac, function()
				more:Destroy()
				busy(1)
				local ok = pcall(pages.AdvanceToNextPageAsync, pages)
				busy(-1)
				if ok then addResults(mine) else notify("Couldn't load more") end
			end)
			more.LayoutOrder = 100000
		end
	end
	local function run()
		serial += 1
		local mine = serial
		for _, child in grid:GetChildren() do
			if child:IsA("GuiButton") then child:Destroy() end
		end
		busy(1)
		local ok, result = pcall(Features.search, box.Text, getType())
		busy(-1)
		if mine ~= serial then return end
		if not ok then notify("Search failed, try again") return end
		pages = result
		addResults(mine)
	end
	local go = button(page, "Search", THEME.pink, function()
		local id = tonumber(box.Text)
		if id then onPick(id) else run() end
	end)
	go.Position = UDim2.new(1, -76, 0, top)
	go.Size = UDim2.fromOffset(74, 30)
	box.FocusLost:Connect(function(enter)
		if enter then
			local id = tonumber(box.Text)
			if id then onPick(id) else run() end
		end
	end)
	return run
end

-- accessories with category chips
local CATEGORIES = {{"Hat", "Hat"}, {"Hair", "HairAccessory"}, {"Face", "FaceAccessory"}, {"Neck", "NeckAccessory"},
	{"Shoulder", "ShoulderAccessory"}, {"Front", "FrontAccessory"}, {"Back", "BackAccessory"}, {"Waist", "WaistAccessory"}}
local category, chips, searchItems = CATEGORIES[1], {}, nil
for i, c in CATEGORIES do
	chips[i] = button(avatarPages.Items, c[1], i == 1 and THEME.lilac or THEME.soft, function()
		category = c
		for j, chip in chips do tween(chip, {BackgroundColor3 = i == j and THEME.lilac or THEME.soft}) end
		searchItems()
	end)
	chips[i].Size = UDim2.new(0.25, -4, 0, 24)
	chips[i].Position = UDim2.new(((i - 1) % 4) / 4, 2, 0, math.floor((i - 1) / 4) * 28)
	chips[i].TextSize = 13
end
searchItems = browser(avatarPages.Items, 58, function() return Enum.AvatarAssetType[category[2]] end, function(id)
	request("equip", {id = id, kind = category[1]})
end)

local searchShirts = browser(avatarPages.Shirts, 0, function() return Enum.AvatarAssetType.Shirt end, function(id) request("shirt", id) end)
local searchPants = browser(avatarPages.Pants, 0, function() return Enum.AvatarAssetType.Pants end, function(id) request("pants", id) end)

-- skin colours
local skin = avatarPages.Skin
local swatches = scroller(skin, UDim2.new(), UDim2.new(1, 0, 1, -112), UDim2.fromOffset(44, 44))
local chosen = nil
local preview = label(skin, "Pick a tone to preview it", 15, {Position = UDim2.new(0, 2, 1, -106), Size = UDim2.new(1, -4, 0, 30),
	BackgroundTransparency = 0, BackgroundColor3 = THEME.card})
round(preview)
for _, c in {{255,224,200}, {245,205,175}, {234,184,146}, {215,160,120}, {190,135,95}, {160,108,75},
	{128,82,55}, {100,64,45}, {72,46,34}, {255,240,225}, {255,182,206}, {190,170,255}, {170,230,210}, {175,215,255}} do
	local color = rgb(c[1], c[2], c[3])
	local b = button(swatches, "", color, function()
		chosen = color
		Features.previewSkin(color)
		preview.Text = "Previewing (only you can see this)"
		tween(preview, {BackgroundColor3 = color})
	end)
	round(b, 22)
end
local function skinButton(text, column, row, color, onClick)
	local b = button(skin, text, color, onClick)
	b.Size = UDim2.new(0.5, -4, 0, 32)
	b.Position = UDim2.new(column / 2, 2, 1, -70 + row * 36)
end
local function clearPreview()
	chosen = nil
	Features.cancelPreview()
	preview.Text = "Pick a tone to preview it"
	tween(preview, {BackgroundColor3 = THEME.card})
end
skinButton("Apply", 0, 0, THEME.mint, function()
	if not chosen then notify("Pick a tone first") return end
	local color = chosen
	clearPreview()
	request("skin", color)
end)
skinButton("Cancel preview", 1, 0, THEME.soft, clearPreview)
skinButton("Original skin", 0, 1, THEME.lilac, function()
	clearPreview()
	request("skinReset")
end)
skinButton("Reset whole avatar", 1, 1, THEME.pink, function()
	clearPreview()
	request("reset")
end)

-- currently equipped
local wearing = scroller(avatarPages.Wearing, UDim2.new(), UDim2.new(1, 0, 1, -40), UDim2.fromOffset(92, 112))
local resetAll = button(avatarPages.Wearing, "Reset whole avatar", THEME.pink, function()
	if request("reset") then refreshWearing() end
end)
resetAll.Size = UDim2.new(1, 0, 0, 34)
resetAll.Position = UDim2.new(0, 0, 1, -34)
function refreshWearing()
	local ok, data = request("state")
	if not ok then return end
	for _, child in wearing:GetChildren() do
		if child:IsA("GuiButton") then child:Destroy() end
	end
	local function entry(id, kind, action, arg)
		local b = card(wearing, id, nil, function()
			if request(action, arg) then refreshWearing() end
		end)
		label(b, kind .. " ✕", 11, {Size = UDim2.new(1, 0, 0, 16), ZIndex = 2})
	end
	if data.shirt > 0 then entry(data.shirt, "Shirt", "shirt", 0) end
	if data.pants > 0 then entry(data.pants, "Pants", "pants", 0) end
	for _, a in data.accessories do entry(a.id, a.kind, "remove", a.id) end
end

-- drag by the title
local dragStart, startPosition
window.InputBegan:Connect(function(input)
	local isPress = input.UserInputType == Enum.UserInputType.MouseButton1 or input.UserInputType == Enum.UserInputType.Touch
	if isPress and input.Position.Y - window.AbsolutePosition.Y < 40 * windowScale.Scale then
		dragStart, startPosition = input.Position, window.Position
		input.Changed:Connect(function()
			if input.UserInputState == Enum.UserInputState.End then dragStart = nil end
		end)
	end
end)
UserInputService.InputChanged:Connect(function(input)
	if dragStart and (input.UserInputType == Enum.UserInputType.MouseMovement or input.UserInputType == Enum.UserInputType.Touch) then
		local moved = input.Position - dragStart
		window.Position = startPosition + UDim2.fromOffset(moved.X, moved.Y)
	end
end)

showMain("Tools")
showAvatar("Items")
task.spawn(searchItems)
task.spawn(searchShirts)
task.spawn(searchPants)
]====]

local function install(className, name, parent, source)
	local old = parent:FindFirstChild(name)
	if old then old:Destroy() end
	local new = Instance.new(className)
	new.Name = name
	new.Source = source
	new.Parent = parent
end

install("Script", "CuteServer", game:GetService("ServerScriptService"), serverSource)
install("LocalScript", "CuteClient", game:GetService("StarterPlayer").StarterPlayerScripts, clientSource)
print("Cute Panel installed! Press Play.")
