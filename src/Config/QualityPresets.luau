--!strict
-- Presets de qualidade por tier de dispositivo.
-- Cada preset controla TODOS os parâmetros visuais do jogo.

export type QualityPreset = {
	Tier: string,
	-- Lighting
	ShadowMapSize: number,
	GlobalShadows: boolean,
	-- Atmosphere
	FogDensity: number,
	FogOffset: number,
	HazeRise: number,
	GlareIntensity: number,
	-- Post-processing
	BloomEnabled: boolean,
	BloomIntensity: number,
	BloomThreshold: number,
	BloomSize: number,
	ColorCorrectionEnabled: boolean,
	SunRaysEnabled: boolean,
	SunRaysIntensity: number,
	DepthOfFieldEnabled: boolean,
	-- Reflections
	ReflectionEnabled: boolean,
	ReflectionUpdateRate: number, -- frames entre updates
	ReflectionResolution: number,
	-- Particles / VFX
	ParticleMultiplier: number,
	MaxParticles: number,
	-- Draw distance
	StreamingRadius: number,
	-- General
	TargetFPS: number,
}

local QualityPresets = {}

QualityPresets.Ultra: QualityPreset = {
	Tier = "Ultra",
	ShadowMapSize = 4,
	GlobalShadows = true,
	FogDensity = 0.35,
	FogOffset = 0,
	HazeRise = 0.2,
	GlareIntensity = 0.15,
	BloomEnabled = true,
	BloomIntensity = 1.2,
	BloomThreshold = 0.9,
	BloomSize = 24,
	ColorCorrectionEnabled = true,
	SunRaysEnabled = true,
	SunRaysIntensity = 0.12,
	DepthOfFieldEnabled = true,
	ReflectionEnabled = true,
	ReflectionUpdateRate = 1,
	ReflectionResolution = 512,
	ParticleMultiplier = 1.0,
	MaxParticles = 500,
	StreamingRadius = 1024,
	TargetFPS = 60,
}

QualityPresets.High: QualityPreset = {
	Tier = "High",
	ShadowMapSize = 2,
	GlobalShadows = true,
	FogDensity = 0.3,
	FogOffset = 2,
	HazeRise = 0.15,
	GlareIntensity = 0.1,
	BloomEnabled = true,
	BloomIntensity = 0.9,
	BloomThreshold = 1.0,
	BloomSize = 18,
	ColorCorrectionEnabled = true,
	SunRaysEnabled = true,
	SunRaysIntensity = 0.08,
	DepthOfFieldEnabled = false,
	ReflectionEnabled = true,
	ReflectionUpdateRate = 3,
	ReflectionResolution = 256,
	ParticleMultiplier = 0.75,
	MaxParticles = 300,
	StreamingRadius = 768,
	TargetFPS = 60,
}

QualityPresets.Medium: QualityPreset = {
	Tier = "Medium",
	ShadowMapSize = 1,
	GlobalShadows = true,
	FogDensity = 0.25,
	FogOffset = 5,
	HazeRise = 0.1,
	GlareIntensity = 0.06,
	BloomEnabled = true,
	BloomIntensity = 0.6,
	BloomThreshold = 1.1,
	BloomSize = 12,
	ColorCorrectionEnabled = true,
	SunRaysEnabled = false,
	SunRaysIntensity = 0,
	DepthOfFieldEnabled = false,
	ReflectionEnabled = true,
	ReflectionUpdateRate = 6,
	ReflectionResolution = 128,
	ParticleMultiplier = 0.5,
	MaxParticles = 150,
	StreamingRadius = 512,
	TargetFPS = 50,
}

QualityPresets.Low: QualityPreset = {
	Tier = "Low",
	ShadowMapSize = 0,
	GlobalShadows = false,
	FogDensity = 0.2,
	FogOffset = 10,
	HazeRise = 0.05,
	GlareIntensity = 0.03,
	BloomEnabled = false,
	BloomIntensity = 0,
	BloomThreshold = 2,
	BloomSize = 0,
	ColorCorrectionEnabled = true,
	SunRaysEnabled = false,
	SunRaysIntensity = 0,
	DepthOfFieldEnabled = false,
	ReflectionEnabled = false,
	ReflectionUpdateRate = 0,
	ReflectionResolution = 0,
	ParticleMultiplier = 0.25,
	MaxParticles = 50,
	StreamingRadius = 384,
	TargetFPS = 50,
}

QualityPresets.Potato: QualityPreset = {
	Tier = "Potato",
	ShadowMapSize = 0,
	GlobalShadows = false,
	FogDensity = 0.15,
	FogOffset = 15,
	HazeRise = 0.02,
	GlareIntensity = 0,
	BloomEnabled = false,
	BloomIntensity = 0,
	BloomThreshold = 2,
	BloomSize = 0,
	ColorCorrectionEnabled = false,
	SunRaysEnabled = false,
	SunRaysIntensity = 0,
	DepthOfFieldEnabled = false,
	ReflectionEnabled = false,
	ReflectionUpdateRate = 0,
	ReflectionResolution = 0,
	ParticleMultiplier = 0.1,
	MaxParticles = 20,
	StreamingRadius = 256,
	TargetFPS = 45,
}

local _orderedTiers: { QualityPreset } = {
	QualityPresets.Ultra,
	QualityPresets.High,
	QualityPresets.Medium,
	QualityPresets.Low,
	QualityPresets.Potato,
}

function QualityPresets.getOrderedTiers(): { QualityPreset }
	return _orderedTiers
end

return QualityPresets
