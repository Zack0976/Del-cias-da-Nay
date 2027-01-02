--!strict
--[[
	AtmosphereController: gerencia o Atmosphere instance dentro de Lighting.
	Controla neblina, haze, glare e cor de fundo do céu.
	Todas as transições são suaves para evitar stutter visual.
]]

local Lighting = game:GetService("Lighting")
local TweenService = game:GetService("TweenService")

local QualityPresets = require(script.Parent.Parent.Config.QualityPresets)
local WeatherData = require(script.Parent.Parent.Config.WeatherData)

type QualityPreset = QualityPresets.QualityPreset
type WeatherState = WeatherData.WeatherState

local TWEEN_INFO = TweenInfo.new(3, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)

local AtmosphereController = {}
AtmosphereController.__index = AtmosphereController

export type AtmosphereInstance = typeof(setmetatable({} :: {
	atmosphere: Atmosphere,
	_baseDensity: number,
	_baseOffset: number,
	_baseHaze: number,
	_baseGlare: number,
	_activeTween: Tween?,
}, AtmosphereController))

function AtmosphereController.new(): AtmosphereInstance
	local self = setmetatable({}, AtmosphereController) :: any

	local atmo = Lighting:FindFirstChildOfClass("Atmosphere")
	if not atmo then
		atmo = Instance.new("Atmosphere")
		atmo.Name = "ECC_Atmosphere"
		atmo.Parent = Lighting
	end

	self.atmosphere = atmo
	self._baseDensity = 0.3
	self._baseOffset = 0
	self._baseHaze = 0.2
	self._baseGlare = 0.1

	return self
end

function AtmosphereController.applyPreset(self: AtmosphereInstance, preset: QualityPreset)
	self._baseDensity = preset.FogDensity
	self._baseOffset = preset.FogOffset
	self._baseHaze = preset.HazeRise
	self._baseGlare = preset.GlareIntensity
end

function AtmosphereController.applyWeather(self: AtmosphereInstance, weather: WeatherState, isNight: boolean, transitionTime: number?)
	local duration = transitionTime or weather.TransitionTime
	local fogColor = if isNight then weather.FogColorNight else weather.FogColorDay

	local targetDensity = self._baseDensity * weather.FogDensityMult
	local targetHaze = self._baseHaze * weather.HazeMult
	local targetGlare = self._baseGlare * weather.GlareMult

	targetDensity = math.clamp(targetDensity, 0, 1)
	targetHaze = math.clamp(targetHaze, 0, 10)
	targetGlare = math.clamp(targetGlare, 0, 1)

	if self._activeTween then
		self._activeTween:Cancel()
	end

	local info = TweenInfo.new(duration, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
	self._activeTween = TweenService:Create(self.atmosphere, info, {
		Density = targetDensity,
		Offset = self._baseOffset,
		Color = fogColor,
		Decay = fogColor,
		Haze = targetHaze,
		Glare = targetGlare,
	})
	self._activeTween:Play()
end

function AtmosphereController.setFogColor(self: AtmosphereInstance, color: Color3, duration: number?)
	local info = TweenInfo.new(duration or 2, Enum.EasingStyle.Sine)
	local tw = TweenService:Create(self.atmosphere, info, {
		Color = color,
		Decay = color,
	})
	tw:Play()
end

function AtmosphereController.destroy(self: AtmosphereInstance)
	if self._activeTween then
		self._activeTween:Cancel()
	end
end

return AtmosphereController
