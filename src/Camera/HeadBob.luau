--!strict
-- HeadBob: balanço realista da câmera ao andar/correr.
-- Simula o movimento da cabeça de um soldado.
-- Colocar como ModuleScript em ShaderSystem/Camera/HeadBob

local RunService = game:GetService("RunService")
local Players = game:GetService("Players")
local UserInputService = game:GetService("UserInputService")

local HeadBob = {}
HeadBob.__index = HeadBob

export type HeadBobInstance = typeof(setmetatable({} :: {
	_enabled: boolean,
	_intensity: number,
	_speed: number,
	_sprintMultiplier: number,
	_timer: number,
	_currentOffset: CFrame,
	_targetOffset: CFrame,
	_smoothing: number,
	_connection: RBXScriptConnection?,
	_isSprinting: boolean,
	_sprintConnection: RBXScriptConnection?,
	_sprintEndConnection: RBXScriptConnection?,
}, { __index = HeadBob }))

function HeadBob.new(): HeadBobInstance
	local self = setmetatable({
		_enabled = true,
		_intensity = 0.08,
		_speed = 8,
		_sprintMultiplier = 1.6,
		_timer = 0,
		_currentOffset = CFrame.new(),
		_targetOffset = CFrame.new(),
		_smoothing = 10,
		_connection = nil :: RBXScriptConnection?,
		_isSprinting = false,
		_sprintConnection = nil :: RBXScriptConnection?,
		_sprintEndConnection = nil :: RBXScriptConnection?,
	}, HeadBob)

	return self
end

function HeadBob.start(self: HeadBobInstance)
	if self._connection then return end

	self._sprintConnection = UserInputService.InputBegan:Connect(function(input, processed)
		if processed then return end
		if input.KeyCode == Enum.KeyCode.LeftShift then
			self._isSprinting = true
		end
	end)

	self._sprintEndConnection = UserInputService.InputEnded:Connect(function(input)
		if input.KeyCode == Enum.KeyCode.LeftShift then
			self._isSprinting = false
		end
	end)

	self._connection = RunService.RenderStepped:Connect(function(dt: number)
		self:_update(dt)
	end)
end

function HeadBob._update(self: HeadBobInstance, dt: number)
	if not self._enabled then
		self._currentOffset = CFrame.new()
		return
	end

	local player = Players.LocalPlayer
	if not player then return end

	local character = player.Character
	if not character then return end

	local humanoid = character:FindFirstChildOfClass("Humanoid")
	if not humanoid then return end

	local camera = workspace.CurrentCamera
	if not camera then return end

	local moveSpeed = humanoid.MoveDirection.Magnitude
	local isMoving = moveSpeed > 0.1
	local isGrounded = humanoid.FloorMaterial ~= Enum.Material.Air

	if isMoving and isGrounded and humanoid.Health > 0 then
		local speedMult = if self._isSprinting then self._sprintMultiplier else 1.0
		local bobSpeed = self._speed * speedMult
		local bobIntensity = self._intensity * speedMult

		self._timer += dt * bobSpeed

		-- Movimento vertical (cima/baixo) — frequência principal
		local verticalBob = math.sin(self._timer * 2) * bobIntensity

		-- Movimento horizontal (lado a lado) — metade da frequência
		local horizontalBob = math.cos(self._timer) * bobIntensity * 0.5

		-- Leve rotação (inclinação da cabeça ao andar)
		local rollBob = math.sin(self._timer) * bobIntensity * 0.3

		self._targetOffset = CFrame.new(horizontalBob, verticalBob, 0)
			* CFrame.Angles(0, 0, math.rad(rollBob * 5))
	else
		-- Parado: volta suavemente ao centro
		self._timer = 0
		self._targetOffset = CFrame.new()
	end

	-- Interpolação suave para evitar tremor
	local alpha = math.min(1, dt * self._smoothing)
	self._currentOffset = self._currentOffset:Lerp(self._targetOffset, alpha)

	-- Aplica na câmera
	camera.CFrame = camera.CFrame * self._currentOffset
end

function HeadBob.setIntensity(self: HeadBobInstance, intensity: number)
	self._intensity = math.clamp(intensity, 0, 0.3)
end

function HeadBob.setEnabled(self: HeadBobInstance, enabled: boolean)
	self._enabled = enabled
	if not enabled then
		self._currentOffset = CFrame.new()
		self._targetOffset = CFrame.new()
		self._timer = 0
	end
end

function HeadBob.onQualityChanged(self: HeadBobInstance, tier: string)
	if tier == "Potato" then
		self._smoothing = 15
		self._intensity = 0.04
	elseif tier == "Low" then
		self._smoothing = 12
		self._intensity = 0.06
	elseif tier == "Medium" then
		self._smoothing = 10
		self._intensity = 0.08
	else
		self._smoothing = 8
		self._intensity = 0.10
	end
end

function HeadBob.destroy(self: HeadBobInstance)
	if self._connection then
		self._connection:Disconnect()
		self._connection = nil
	end
	if self._sprintConnection then
		self._sprintConnection:Disconnect()
		self._sprintConnection = nil
	end
	if self._sprintEndConnection then
		self._sprintEndConnection:Disconnect()
		self._sprintEndConnection = nil
	end
end

return HeadBob
