--!strict
-- FastReload: segurar o botão de recarga acelera a animação.
-- Quanto mais tempo segura, mais rápido recarrega (até 2x).
-- Colocar como ModuleScript em ShaderSystem/Weapons/FastReload

local UserInputService = game:GetService("UserInputService")
local RunService = game:GetService("RunService")

local FastReload = {}
FastReload.__index = FastReload

local RELOAD_KEY = Enum.KeyCode.R
local MIN_SPEED = 1.0
local MAX_SPEED = 2.5
local RAMP_TIME = 1.5

export type FastReloadInstance = typeof(setmetatable({} :: {
	_enabled: boolean,
	_isHolding: boolean,
	_holdTime: number,
	_currentSpeed: number,
	_minSpeed: number,
	_maxSpeed: number,
	_rampTime: number,
	_reloadKey: Enum.KeyCode,
	_isReloading: boolean,
	_reloadCallback: ((speed: number) -> ())?,
	_onReloadStart: ((speed: number) -> ())?,
	_onReloadEnd: (() -> ())?,
	_connections: { RBXScriptConnection },
}, { __index = FastReload }))

function FastReload.new(): FastReloadInstance
	local self = setmetatable({
		_enabled = true,
		_isHolding = false,
		_holdTime = 0,
		_currentSpeed = MIN_SPEED,
		_minSpeed = MIN_SPEED,
		_maxSpeed = MAX_SPEED,
		_rampTime = RAMP_TIME,
		_reloadKey = RELOAD_KEY,
		_isReloading = false,
		_reloadCallback = nil :: ((speed: number) -> ())?,
		_onReloadStart = nil :: ((speed: number) -> ())?,
		_onReloadEnd = nil :: (() -> ())?,
		_connections = {} :: { RBXScriptConnection },
	}, FastReload)

	return self
end

function FastReload.start(self: FastReloadInstance)
	-- Detecta quando começa a segurar R
	table.insert(self._connections, UserInputService.InputBegan:Connect(function(input, processed)
		if processed then return end
		if not self._enabled then return end

		if input.KeyCode == self._reloadKey then
			self._isHolding = true
			self._holdTime = 0
			self._currentSpeed = self._minSpeed
			self._isReloading = true

			if self._onReloadStart then
				self._onReloadStart(self._currentSpeed)
			end
		end
	end))

	-- Detecta quando solta R
	table.insert(self._connections, UserInputService.InputEnded:Connect(function(input)
		if input.KeyCode == self._reloadKey then
			self._isHolding = false

			if self._isReloading then
				self._isReloading = false
				if self._onReloadEnd then
					self._onReloadEnd()
				end
			end
		end
	end))

	-- Touch: detecta toque no botão de recarga (mobile)
	table.insert(self._connections, UserInputService.TouchStarted:Connect(function()
		-- Mobile usa o callback direto, não a tecla R
	end))

	-- Update loop
	table.insert(self._connections, RunService.Heartbeat:Connect(function(dt: number)
		self:_update(dt)
	end))
end

function FastReload._update(self: FastReloadInstance, dt: number)
	if not self._isHolding or not self._isReloading then return end

	self._holdTime += dt

	-- Rampa de velocidade: começa em 1x, chega em MAX_SPEED após RAMP_TIME
	local alpha = math.clamp(self._holdTime / self._rampTime, 0, 1)

	-- Curva suave (ease-in)
	local easedAlpha = alpha * alpha

	self._currentSpeed = self._minSpeed + (self._maxSpeed - self._minSpeed) * easedAlpha

	-- Chama o callback com a velocidade atual
	if self._reloadCallback then
		self._reloadCallback(self._currentSpeed)
	end
end

-- Registra função chamada a cada frame durante recarga
-- Use para ajustar AnimationTrack.Speed
function FastReload.onSpeedUpdate(self: FastReloadInstance, callback: (speed: number) -> ())
	self._reloadCallback = callback
end

-- Registra função chamada quando recarga COMEÇA
function FastReload.onReloadStarted(self: FastReloadInstance, callback: (speed: number) -> ())
	self._onReloadStart = callback
end

-- Registra função chamada quando recarga TERMINA
function FastReload.onReloadEnded(self: FastReloadInstance, callback: () -> ())
	self._onReloadEnd = callback
end

-- Chame isso do seu script de arma quando o jogador aperta o botão de recarga no mobile
function FastReload.triggerMobileReload(self: FastReloadInstance)
	if not self._enabled then return end
	self._isHolding = true
	self._holdTime = 0
	self._currentSpeed = self._minSpeed
	self._isReloading = true

	if self._onReloadStart then
		self._onReloadStart(self._currentSpeed)
	end
end

function FastReload.stopMobileReload(self: FastReloadInstance)
	self._isHolding = false
	if self._isReloading then
		self._isReloading = false
		if self._onReloadEnd then
			self._onReloadEnd()
		end
	end
end

function FastReload.getCurrentSpeed(self: FastReloadInstance): number
	return self._currentSpeed
end

function FastReload.isReloading(self: FastReloadInstance): boolean
	return self._isReloading
end

function FastReload.setReloadKey(self: FastReloadInstance, key: Enum.KeyCode)
	self._reloadKey = key
end

function FastReload.getDebugInfo(self: FastReloadInstance): string
	if self._isReloading then
		return string.format("Reload:%.1fx Hold:%.1fs", self._currentSpeed, self._holdTime)
	end
	return "Reload:idle"
end

function FastReload.destroy(self: FastReloadInstance)
	for _, conn in self._connections do
		conn:Disconnect()
	end
	table.clear(self._connections)
end

return FastReload
