--!strict
-- WeaponSway: faz a arma balançar naturalmente ao mover o mouse e ao andar.
-- Simula inércia da arma como em jogos FPS realistas (COD, Battlefield).
-- Colocar como ModuleScript em ShaderSystem/Camera/WeaponSway

local RunService = game:GetService("RunService")
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local WeaponSway = {}
WeaponSway.__index = WeaponSway

export type WeaponSwayInstance = typeof(setmetatable({} :: {
	_enabled: boolean,
	_swayAmount: number,
	_swaySpeed: number,
	_mouseSway: number,
	_returnSpeed: number,
	_currentSway: Vector3,
	_currentRotation: Vector3,
	_targetSway: Vector3,
	_targetRotation: Vector3,
	_lastMouseDelta: Vector2,
	_connection: RBXScriptConnection?,
	_weaponModel: Model?,
	_originalCFrame: CFrame?,
}, { __index = WeaponSway }))

function WeaponSway.new(): WeaponSwayInstance
	local self = setmetatable({
		_enabled = true,
		_swayAmount = 0.015,
		_swaySpeed = 6,
		_mouseSway = 0.08,
		_returnSpeed = 8,
		_currentSway = Vector3.zero,
		_currentRotation = Vector3.zero,
		_targetSway = Vector3.zero,
		_targetRotation = Vector3.zero,
		_lastMouseDelta = Vector2.zero,
		_connection = nil :: RBXScriptConnection?,
		_weaponModel = nil :: Model?,
		_originalCFrame = nil :: CFrame?,
	}, WeaponSway)

	return self
end

function WeaponSway.start(self: WeaponSwayInstance)
	if self._connection then return end

	self._connection = RunService.RenderStepped:Connect(function(dt: number)
		self:_update(dt)
	end)
end

function WeaponSway._update(self: WeaponSwayInstance, dt: number)
	if not self._enabled then return end

	local player = Players.LocalPlayer
	if not player then return end

	local character = player.Character
	if not character then return end

	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid then return end

	-- Mouse sway (inércia ao mover o mouse)
	local mouseDelta = UserInputService:GetMouseDelta()
	local mouseX = math.clamp(mouseDelta.X * self._mouseSway * 0.01, -0.05, 0.05)
	local mouseY = math.clamp(mouseDelta.Y * self._mouseSway * 0.01, -0.05, 0.05)

	-- Walk sway (balanço ao andar)
	local moveDir = humanoid.MoveDirection
	local isMoving = moveDir.Magnitude > 0.1
	local walkSwayX = 0
	local walkSwayY = 0

	if isMoving then
		local t = tick() * self._swaySpeed
		walkSwayX = math.sin(t) * self._swayAmount
		walkSwayY = math.cos(t * 2) * self._swayAmount * 0.5
	end

	self._targetSway = Vector3.new(
		-mouseX + walkSwayX,
		-mouseY + walkSwayY,
		0
	)

	self._targetRotation = Vector3.new(
		mouseY * 2,
		mouseX * 3,
		walkSwayX * 15
	)

	-- Suavização
	local alpha = math.min(1, dt * self._returnSpeed)
	self._currentSway = self._currentSway:Lerp(self._targetSway, alpha)
	self._currentRotation = self._currentRotation:Lerp(self._targetRotation, alpha)

	-- Aplica na câmera (sutil, complementa o HeadBob)
	local camera = workspace.CurrentCamera
	if camera then
		camera.CFrame = camera.CFrame
			* CFrame.new(self._currentSway)
			* CFrame.Angles(
				math.rad(self._currentRotation.X),
				math.rad(self._currentRotation.Y),
				math.rad(self._currentRotation.Z)
			)
	end
end

function WeaponSway.setEnabled(self: WeaponSwayInstance, enabled: boolean)
	self._enabled = enabled
	if not enabled then
		self._currentSway = Vector3.zero
		self._currentRotation = Vector3.zero
		self._targetSway = Vector3.zero
		self._targetRotation = Vector3.zero
	end
end

function WeaponSway.onQualityChanged(self: WeaponSwayInstance, tier: string)
	if tier == "Potato" then
		self._swayAmount = 0.008
		self._mouseSway = 0.04
	elseif tier == "Low" then
		self._swayAmount = 0.010
		self._mouseSway = 0.06
	else
		self._swayAmount = 0.015
		self._mouseSway = 0.08
	end
end

function WeaponSway.destroy(self: WeaponSwayInstance)
	if self._connection then
		self._connection:Disconnect()
		self._connection = nil
	end
end

return WeaponSway
