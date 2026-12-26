--!strict
-- Dados de cada estado climático para o cenário pós-apocalíptico.

export type WeatherState = {
	Name: string,
	-- Atmosphere
	FogDensityMult: number,
	FogColorDay: Color3,
	FogColorNight: Color3,
	HazeMult: number,
	GlareMult: number,
	-- Lighting overrides
	AmbientMult: number,
	BrightnessMult: number,
	-- Color grading
	Saturation: number,
	Contrast: number,
	TintColor: Color3,
	-- Particles
	HasRain: boolean,
	HasDust: boolean,
	RainIntensity: number,
	DustIntensity: number,
	-- Wind
	WindSpeed: number,
	WindDirection: Vector3,
	-- Transition
	TransitionTime: number,
	-- Audio cue tag
	AudioTag: string,
}

local WeatherData = {}

WeatherData.Clear: WeatherState = {
	Name = "Clear",
	FogDensityMult = 1.0,
	FogColorDay = Color3.fromRGB(180, 170, 155),
	FogColorNight = Color3.fromRGB(20, 18, 25),
	HazeMult = 1.0,
	GlareMult = 0.8,
	AmbientMult = 1.0,
	BrightnessMult = 1.0,
	Saturation = -0.15,
	Contrast = 0.1,
	TintColor = Color3.fromRGB(255, 245, 230),
	HasRain = false,
	HasDust = false,
	RainIntensity = 0,
	DustIntensity = 0,
	WindSpeed = 5,
	WindDirection = Vector3.new(1, 0, 0.3),
	TransitionTime = 8,
	AudioTag = "weather_clear",
}

WeatherData.Overcast: WeatherState = {
	Name = "Overcast",
	FogDensityMult = 1.2,
	FogColorDay = Color3.fromRGB(140, 135, 125),
	FogColorNight = Color3.fromRGB(15, 13, 18),
	HazeMult = 1.5,
	GlareMult = 0.3,
	AmbientMult = 0.7,
	BrightnessMult = 0.65,
	Saturation = -0.3,
	Contrast = 0.05,
	TintColor = Color3.fromRGB(200, 195, 190),
	HasRain = false,
	HasDust = false,
	RainIntensity = 0,
	DustIntensity = 0,
	WindSpeed = 10,
	WindDirection = Vector3.new(0.8, 0, 0.6),
	TransitionTime = 12,
	AudioTag = "weather_overcast",
}

WeatherData.AcidRain: WeatherState = {
	Name = "AcidRain",
	FogDensityMult = 1.8,
	FogColorDay = Color3.fromRGB(100, 115, 85),
	FogColorNight = Color3.fromRGB(10, 15, 8),
	HazeMult = 2.0,
	GlareMult = 0.1,
	AmbientMult = 0.5,
	BrightnessMult = 0.4,
	Saturation = -0.1,
	Contrast = 0.2,
	TintColor = Color3.fromRGB(160, 185, 130),
	HasRain = true,
	HasDust = false,
	RainIntensity = 0.8,
	DustIntensity = 0,
	WindSpeed = 20,
	WindDirection = Vector3.new(0.6, -0.2, 0.8),
	TransitionTime = 15,
	AudioTag = "weather_acid_rain",
}

WeatherData.DustStorm: WeatherState = {
	Name = "DustStorm",
	FogDensityMult = 2.5,
	FogColorDay = Color3.fromRGB(160, 130, 90),
	FogColorNight = Color3.fromRGB(30, 22, 12),
	HazeMult = 3.0,
	GlareMult = 0.05,
	AmbientMult = 0.4,
	BrightnessMult = 0.35,
	Saturation = -0.4,
	Contrast = 0.15,
	TintColor = Color3.fromRGB(190, 155, 100),
	HasRain = false,
	HasDust = true,
	RainIntensity = 0,
	DustIntensity = 1.0,
	WindSpeed = 40,
	WindDirection = Vector3.new(1, 0.1, 0.5),
	TransitionTime = 10,
	AudioTag = "weather_dust_storm",
}

WeatherData.RadFog: WeatherState = {
	Name = "RadFog",
	FogDensityMult = 3.0,
	FogColorDay = Color3.fromRGB(120, 140, 110),
	FogColorNight = Color3.fromRGB(15, 20, 10),
	HazeMult = 3.5,
	GlareMult = 0.2,
	AmbientMult = 0.55,
	BrightnessMult = 0.5,
	Saturation = 0.05,
	Contrast = 0.25,
	TintColor = Color3.fromRGB(140, 170, 120),
	HasRain = false,
	HasDust = false,
	RainIntensity = 0,
	DustIntensity = 0,
	WindSpeed = 3,
	WindDirection = Vector3.new(0.2, 0, 0.1),
	TransitionTime = 20,
	AudioTag = "weather_rad_fog",
}

WeatherData.NuclearWinter: WeatherState = {
	Name = "NuclearWinter",
	FogDensityMult = 2.0,
	FogColorDay = Color3.fromRGB(170, 175, 180),
	FogColorNight = Color3.fromRGB(12, 12, 15),
	HazeMult = 2.5,
	GlareMult = 0.4,
	AmbientMult = 0.6,
	BrightnessMult = 0.55,
	Saturation = -0.5,
	Contrast = 0.0,
	TintColor = Color3.fromRGB(200, 205, 215),
	HasRain = false,
	HasDust = true,
	RainIntensity = 0,
	DustIntensity = 0.4,
	WindSpeed = 15,
	WindDirection = Vector3.new(0.5, -0.1, 0.7),
	TransitionTime = 25,
	AudioTag = "weather_nuclear_winter",
}

function WeatherData.getAll(): { [string]: WeatherState }
	return {
		Clear = WeatherData.Clear,
		Overcast = WeatherData.Overcast,
		AcidRain = WeatherData.AcidRain,
		DustStorm = WeatherData.DustStorm,
		RadFog = WeatherData.RadFog,
		NuclearWinter = WeatherData.NuclearWinter,
	}
end

function WeatherData.getRandomWeight(): { [string]: number }
	return {
		Clear = 30,
		Overcast = 25,
		AcidRain = 15,
		DustStorm = 10,
		RadFog = 12,
		NuclearWinter = 8,
	}
end

return WeatherData
