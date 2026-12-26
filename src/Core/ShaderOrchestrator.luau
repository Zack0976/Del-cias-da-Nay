--!strict
--[[
	ShaderOrchestrator: ponto central que conecta todos os subsistemas.

	Responsável por:
	1. Inicializar todos os módulos na ordem correta
	2. Propagar mudanças de qualidade para todos os subsistemas
	3. Sincronizar clima + hora do dia + post-processing
	4. Gerenciar ciclo de vida (cleanup)

	Coloque este script dentro de StarterPlayerScripts.
]]

local Players = game:GetService("Players")
local Lighting = game:GetService("Lighting")

local DeviceProfiler = require(script.Parent.Parent.Optimization.DeviceProfiler)
local ParticleThrottler = require(script.Parent.Parent.Optimization.ParticleThrottler)
local PostProcessingController = require(script.Parent.Parent.Effects.PostProcessingController)
local AtmosphereController = require(script.Parent.Parent.Effects.AtmosphereController)
local ReflectionSystem = require(script.Parent.Parent.Effects.ReflectionSystem)
local WeatherEngine = require(script.Parent.Parent.Weather.WeatherEngine)
local TimeOfDayController = require(script.Parent.Parent.Core.TimeOfDayController)
local WeatherData = require(script.Parent.Parent.Config.WeatherData)

local ShaderOrchestrator = {}
ShaderOrchestrator.__index = ShaderOrchestrator

export type OrchestratorInstance = typeof(setmetatable({} :: {
	profiler: DeviceProfiler.DeviceProfilerInstance,
	particles: ParticleThrottler.ParticleThrottlerInstance,
	postProcess: PostProcessingController.PPInstance,
	atmosphere: AtmosphereController.AtmosphereInstance,
	reflections: ReflectionSystem.ReflectionInstance,
	weather: WeatherEngine.WeatherEngineInstance,
	timeController: TimeOfDayController.TimeControllerInstance,
	_connections: { RBXScriptConnection },
	_initialized: boolean,
}, ShaderOrchestrator))

function ShaderOrchestrator.new(): OrchestratorInstance
	local self = setmetatable({}, ShaderOrchestrator) :: any
	self._connections = {}
	self._initialized = false

	-- Instanciar subsistemas
	self.profiler = DeviceProfiler.new()
	self.particles = ParticleThrottler.new()
	self.postProcess = PostProcessingController.new()
	self.atmosphere = AtmosphereController.new()
	self.reflections = ReflectionSystem.new()
	self.weather = WeatherEngine.new()
	self.timeController = TimeOfDayController.new()

	return self
end

function ShaderOrchestrator.initialize(self: OrchestratorInstance)
	if self._initialized then return end
	self._initialized = true

	-- Configuração inicial de Lighting para cenário pós-apocalíptico
	Lighting.Technology = Enum.Technology.Future
	Lighting.EnvironmentDiffuseScale = 0.5
	Lighting.EnvironmentSpecularScale = 0.3
	Lighting.GeographicLatitude = -15 -- Brasil

	-- Aplicar preset inicial baseado no dispositivo
	local preset = self.profiler.currentPreset
	self:_applyFullPreset(preset)

	-- Iniciar subsistemas
	self.profiler:start()
	self.particles:start()
	self.reflections:start()
	self.timeController:start()

	-- Aguardar character para partículas de clima
	local player = Players.LocalPlayer
	if player then
		if player.Character then
			self.weather:start()
		end
		table.insert(self._connections, player.CharacterAdded:Connect(function()
			task.wait(0.5)
			self.weather:start()
		end))
	end

	-- Reagir a mudanças de qualidade automáticas
	table.insert(self._connections, self.profiler.onPresetChanged.Event:Connect(function(newPreset)
		self:_applyFullPreset(newPreset)
	end))

	-- Sincronizar clima com atmosfera e pós-processamento
	table.insert(self._connections, self.weather.onWeatherChanged.Event:Connect(function(weatherState)
		local isNight = self.timeController:isNight()
		self.atmosphere:applyWeather(weatherState, isNight)
		self.postProcess:applyColorGrading(
			weatherState.Saturation,
			weatherState.Contrast,
			weatherState.TintColor
		)
		self.reflections:setWetMode(weatherState.HasRain)
	end))

	-- Sincronizar hora com color grading
	table.insert(self._connections, self.timeController.onTimeChanged.Event:Connect(function(clockTime, alpha, prev, next_kf)
		local lerped_sat = prev.Saturation + (next_kf.Saturation - prev.Saturation) * alpha
		local lerped_con = prev.Contrast + (next_kf.Contrast - prev.Contrast) * alpha
		local lerped_tint = prev.TintColor:Lerp(next_kf.TintColor, alpha)

		-- Mesclar com weather
		local w = self.weather:getCurrentWeather()
		local finalSat = (lerped_sat + w.Saturation) / 2
		local finalCon = (lerped_con + w.Contrast) / 2
		local finalTint = lerped_tint:Lerp(w.TintColor, 0.4)

		self.postProcess:applyColorGrading(finalSat, finalCon, finalTint)
	end))

	-- Aplicar clima inicial
	self.weather:setWeatherImmediate(WeatherData.Clear)
end

function ShaderOrchestrator._applyFullPreset(self: OrchestratorInstance, preset: any)
	self.postProcess:applyPreset(preset)
	self.atmosphere:applyPreset(preset)
	self.reflections:applyPreset(preset)
	self.particles:applyPreset(preset)
	self.weather:applyPreset(preset)

	-- Lighting quality
	if preset.GlobalShadows ~= nil then
		Lighting.GlobalShadows = preset.GlobalShadows
	end
	if preset.ShadowMapSize ~= nil then
		Lighting.ShadowSoftness = preset.ShadowMapSize * 0.25
	end
end

-- API pública para o jogo
function ShaderOrchestrator.setWeather(self: OrchestratorInstance, weatherName: string)
	local all = WeatherData.getAll()
	local weather = all[weatherName]
	if weather then
		self.weather:transitionTo(weather)
	end
end

function ShaderOrchestrator.setTime(self: OrchestratorInstance, clockTime: number)
	self.timeController:setTime(clockTime)
end

function ShaderOrchestrator.pauseTime(self: OrchestratorInstance, paused: boolean)
	self.timeController:setPaused(paused)
end

function ShaderOrchestrator.setAutoWeather(self: OrchestratorInstance, enabled: boolean)
	self.weather:setAutoChange(enabled)
end

function ShaderOrchestrator.getDebugInfo(self: OrchestratorInstance): string
	local fps = self.profiler:getAverageFPS()
	local tier = self.profiler.currentPreset.Tier
	local weather = self.weather:getCurrentWeather().Name
	local time = self.timeController:getTimeString()
	return string.format(
		"FPS: %.0f | Tier: %s | Weather: %s | Time: %s",
		fps, tier, weather, time
	)
end

function ShaderOrchestrator.destroy(self: OrchestratorInstance)
	for _, conn in self._connections do
		conn:Disconnect()
	end
	self.profiler:destroy()
	self.particles:destroy()
	self.postProcess:destroy()
	self.atmosphere:destroy()
	self.reflections:destroy()
	self.weather:destroy()
	self.timeController:destroy()
end

return ShaderOrchestrator
