--!strict
--[[
	WeatherEngine: gerencia transições climáticas, spawn de partículas e
	integração com todos os subsistemas visuais.

	Otimizações mobile:
	- Partículas de chuva/poeira são spawned SOMENTE ao redor da câmera (raio 60 studs).
	- Pool de emitters reutilizados, nunca Destroy/new em loop.
	- Transições suaves sem picos de CPU.
]]

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local WeatherData = require(script.Parent.Parent.Config.WeatherData)
local QualityPresets = require(script.Parent.Parent.Config.QualityPresets)

type WeatherState = WeatherData.WeatherState
type QualityPreset = QualityPresets.QualityPreset

local WeatherEngine = {}
WeatherEngine.__index = WeatherEngine

export type WeatherEngineInstance = typeof(setmetatable({} :: {
	currentWeather: WeatherState,
	targetWeather: WeatherState?,
	transitionAlpha: number,
	transitionSpeed: number,
	isTransitioning: boolean,
	-- Particle pooling
	rainAttachment: Attachment?,
	dustAttachment: Attachment?,
	rainEmitter: ParticleEmitter?,
	dustEmitter: ParticleEmitter?,
	-- Callbacks
	onWeatherChanged: BindableEvent,
	-- Quality
	_particleMultiplier: number,
	_lastWindSpeed: number,
	_heartbeatConn: RBXScriptConnection?,
	_charConn: RBXScriptConnection?,
	-- Auto-change
	_autoChangeEnabled: boolean,
	_nextChangeTime: number,
	_minInterval: number,
	_maxInterval: number,
}, WeatherEngine))

function WeatherEngine.new(): WeatherEngineInstance
	local self = setmetatable({}, WeatherEngine) :: any
	self.currentWeather = WeatherData.Clear
	self.targetWeather = nil
	self.transitionAlpha = 1
	self.transitionSpeed = 0.1
	self.isTransitioning = false
	self._particleMultiplier = 1.0
	self._lastWindSpeed = 0
	self.onWeatherChanged = Instance.new("BindableEvent")
	self._autoChangeEnabled = true
	self._nextChangeTime = os.clock() + math.random(120, 300)
	self._minInterval = 90
	self._maxInterval = 360

	return self
end

function WeatherEngine.start(self: WeatherEngineInstance)
	if self._heartbeatConn then
		self._heartbeatConn:Disconnect()
		self._heartbeatConn = nil
	end

	self:_setupParticlePool()

	local player = Players.LocalPlayer
	if player and not self._charConn then
		self._charConn = player.CharacterAdded:Connect(function()
			task.wait(0.3)
			self:_setupParticlePool()
		end)
	end

	self._heartbeatConn = RunService.Heartbeat:Connect(function(dt: number)
		self:_update(dt)
	end)
end

function WeatherEngine._setupParticlePool(self: WeatherEngineInstance)
	local player = Players.LocalPlayer
	if not player or not player.Character then return end

	local root = player.Character:FindFirstChild("HumanoidRootPart")
	if not root or not root:IsA("BasePart") then return end

	-- Rain emitter
	self.rainAttachment = root:FindFirstChild("ECC_RainAttach") :: Attachment?
	if not self.rainAttachment then
		local att = Instance.new("Attachment")
		att.Name = "ECC_RainAttach"
		att.Position = Vector3.new(0, 50, 0)
		att.Parent = root
		self.rainAttachment = att
	end

	self.rainEmitter = (self.rainAttachment :: Attachment):FindFirstChildOfClass("ParticleEmitter")
	if not self.rainEmitter then
		local pe = Instance.new("ParticleEmitter")
		pe.Name = "ECC_Rain"
		pe.Texture = "rbxassetid://241685484"
		pe.Color = ColorSequence.new(Color3.fromRGB(140, 160, 130))
		pe.Size = NumberSequence.new(0.05, 0.02)
		pe.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.3),
			NumberSequenceKeypoint.new(0.8, 0.3),
			NumberSequenceKeypoint.new(1, 1),
		})
		pe.Lifetime = NumberRange.new(0.8, 1.5)
		pe.Speed = NumberRange.new(60, 80)
		pe.SpreadAngle = Vector2.new(5, 5)
		pe.EmissionDirection = Enum.NormalId.Bottom
		pe.Rate = 0
		pe.RotSpeed = NumberRange.new(0)
		pe.Drag = 1
		pe.Enabled = false
		pe.Parent = self.rainAttachment
		self.rainEmitter = pe
	end

	-- Dust emitter
	self.dustAttachment = root:FindFirstChild("ECC_DustAttach") :: Attachment?
	if not self.dustAttachment then
		local att = Instance.new("Attachment")
		att.Name = "ECC_DustAttach"
		att.Position = Vector3.new(0, 3, 0)
		att.Parent = root
		self.dustAttachment = att
	end

	self.dustEmitter = (self.dustAttachment :: Attachment):FindFirstChildOfClass("ParticleEmitter")
	if not self.dustEmitter then
		local pe = Instance.new("ParticleEmitter")
		pe.Name = "ECC_Dust"
		pe.Texture = "rbxassetid://241685484"
		pe.Color = ColorSequence.new(Color3.fromRGB(160, 140, 100))
		pe.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.3),
			NumberSequenceKeypoint.new(0.5, 0.8),
			NumberSequenceKeypoint.new(1, 0.1),
		})
		pe.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.5),
			NumberSequenceKeypoint.new(0.5, 0.3),
			NumberSequenceKeypoint.new(1, 1),
		})
		pe.Lifetime = NumberRange.new(2, 4)
		pe.Speed = NumberRange.new(10, 25)
		pe.SpreadAngle = Vector2.new(180, 30)
		pe.Rate = 0
		pe.RotSpeed = NumberRange.new(-45, 45)
		pe.Drag = 3
		pe.Enabled = false
		pe.Parent = self.dustAttachment
		self.dustEmitter = pe
	end
end

function WeatherEngine._update(self: WeatherEngineInstance, dt: number)
	if self.isTransitioning and self.targetWeather then
		self.transitionAlpha += dt * self.transitionSpeed
		if self.transitionAlpha >= 1 then
			self.transitionAlpha = 1
			self.currentWeather = self.targetWeather
			self.targetWeather = nil
			self.isTransitioning = false
			self.onWeatherChanged:Fire(self.currentWeather)
		end
	end

	local weather = self.targetWeather or self.currentWeather
	self:_updateParticles(weather)

	if self._autoChangeEnabled and os.clock() >= self._nextChangeTime then
		self:_autoChangeWeather()
		self._nextChangeTime = os.clock() + math.random(self._minInterval, self._maxInterval)
	end
end

function WeatherEngine._updateParticles(self: WeatherEngineInstance, weather: WeatherState)
	if self.rainEmitter then
		if weather.HasRain then
			self.rainEmitter.Enabled = true
			self.rainEmitter.Rate = math.floor(weather.RainIntensity * 200 * self._particleMultiplier)
		else
			self.rainEmitter.Enabled = false
			self.rainEmitter.Rate = 0
		end
	end

	if self.dustEmitter then
		if weather.HasDust then
			self.dustEmitter.Enabled = true
			self.dustEmitter.Rate = math.floor(weather.DustIntensity * 80 * self._particleMultiplier)
			if self._lastWindSpeed ~= weather.WindSpeed then
				self._lastWindSpeed = weather.WindSpeed
				self.dustEmitter.Speed = NumberRange.new(weather.WindSpeed * 0.5, weather.WindSpeed)
			end
		else
			self.dustEmitter.Enabled = false
			self.dustEmitter.Rate = 0
		end
	end
end

function WeatherEngine._autoChangeWeather(self: WeatherEngineInstance)
	local weights = WeatherData.getRandomWeight()
	local candidates = {}
	local totalWeight = 0

	for name, w in weights do
		if name ~= self.currentWeather.Name then
			table.insert(candidates, { name = name, weight = w })
			totalWeight += w
		end
	end

	if totalWeight <= 0 or #candidates == 0 then return end

	local roll = math.random() * totalWeight
	local cumulative = 0
	local all = WeatherData.getAll()

	for _, entry in candidates do
		cumulative += entry.weight
		if roll <= cumulative then
			local newWeather = all[entry.name]
			if newWeather then
				self:transitionTo(newWeather)
			end
			return
		end
	end
end

function WeatherEngine.transitionTo(self: WeatherEngineInstance, weather: WeatherState)
	self.targetWeather = weather
	self.transitionAlpha = 0
	self.transitionSpeed = 1 / weather.TransitionTime
	self.isTransitioning = true
end

function WeatherEngine.setWeatherImmediate(self: WeatherEngineInstance, weather: WeatherState)
	self.currentWeather = weather
	self.targetWeather = nil
	self.transitionAlpha = 1
	self.isTransitioning = false
	self.onWeatherChanged:Fire(weather)
end

function WeatherEngine.applyPreset(self: WeatherEngineInstance, preset: QualityPreset)
	self._particleMultiplier = preset.ParticleMultiplier
end

function WeatherEngine.setAutoChange(self: WeatherEngineInstance, enabled: boolean)
	self._autoChangeEnabled = enabled
end

function WeatherEngine.getCurrentWeather(self: WeatherEngineInstance): WeatherState
	return self.currentWeather
end

function WeatherEngine.destroy(self: WeatherEngineInstance)
	if self._heartbeatConn then
		self._heartbeatConn:Disconnect()
	end
	if self._charConn then
		self._charConn:Disconnect()
	end
	if self.rainEmitter then
		self.rainEmitter:Destroy()
	end
	if self.dustEmitter then
		self.dustEmitter:Destroy()
	end
	if self.rainAttachment then
		self.rainAttachment:Destroy()
	end
	if self.dustAttachment then
		self.dustAttachment:Destroy()
	end
	self.onWeatherChanged:Destroy()
end

return WeatherEngine
