--!strict
--[[
	DebugHUD: HUD minimalista para monitorar performance em tempo real.
	Mostra FPS, tier de qualidade, clima e horário.
	Ativável via chat "/debugshaders" ou tecla F9.

	Leve: um TextLabel atualizado a cada 0.5s.
]]

local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")

local DebugHUD = {}
DebugHUD.__index = DebugHUD

export type DebugHUDInstance = typeof(setmetatable({} :: {
	_screenGui: ScreenGui?,
	_label: TextLabel?,
	_visible: boolean,
	_getDebugInfo: (() -> string)?,
	_updateTimer: number,
	_heartbeatConn: RBXScriptConnection?,
	_inputConn: RBXScriptConnection?,
}, DebugHUD))

function DebugHUD.new(getDebugInfoFn: () -> string): DebugHUDInstance
	local self = setmetatable({}, DebugHUD) :: any
	self._getDebugInfo = getDebugInfoFn
	self._visible = false
	self._updateTimer = 0
	return self
end

function DebugHUD.start(self: DebugHUDInstance)
	local player = Players.LocalPlayer
	if not player then return end

	local gui = Instance.new("ScreenGui")
	gui.Name = "ECC_DebugHUD"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 999
	gui.IgnoreGuiInset = true
	gui.Parent = player:WaitForChild("PlayerGui")
	self._screenGui = gui

	local label = Instance.new("TextLabel")
	label.Name = "DebugLabel"
	label.Size = UDim2.new(0, 400, 0, 28)
	label.Position = UDim2.new(0, 8, 0, 8)
	label.BackgroundColor3 = Color3.fromRGB(0, 0, 0)
	label.BackgroundTransparency = 0.5
	label.TextColor3 = Color3.fromRGB(0, 255, 100)
	label.Font = Enum.Font.RobotoMono
	label.TextSize = 14
	label.TextXAlignment = Enum.TextXAlignment.Left
	label.Text = ""
	label.Visible = false
	label.Parent = gui

	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0, 4)
	corner.Parent = label

	local padding = Instance.new("UIPadding")
	padding.PaddingLeft = UDim.new(0, 8)
	padding.Parent = label

	self._label = label

	self._inputConn = UserInputService.InputBegan:Connect(function(input, processed)
		if processed then return end
		if input.KeyCode == Enum.KeyCode.F9 then
			self:toggle()
		end
	end)

	self._heartbeatConn = RunService.Heartbeat:Connect(function(dt)
		if not self._visible then return end
		self._updateTimer += dt
		if self._updateTimer < 0.5 then return end
		self._updateTimer = 0

		if self._label and self._getDebugInfo then
			self._label.Text = self._getDebugInfo()
		end
	end)
end

function DebugHUD.toggle(self: DebugHUDInstance)
	self._visible = not self._visible
	if self._label then
		self._label.Visible = self._visible
	end
end

function DebugHUD.show(self: DebugHUDInstance)
	self._visible = true
	if self._label then
		self._label.Visible = true
	end
end

function DebugHUD.hide(self: DebugHUDInstance)
	self._visible = false
	if self._label then
		self._label.Visible = false
	end
end

function DebugHUD.destroy(self: DebugHUDInstance)
	if self._heartbeatConn then
		self._heartbeatConn:Disconnect()
	end
	if self._inputConn then
		self._inputConn:Disconnect()
	end
	if self._screenGui then
		self._screenGui:Destroy()
	end
end

return DebugHUD
