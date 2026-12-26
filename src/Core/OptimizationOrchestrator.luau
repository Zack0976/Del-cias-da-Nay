--!strict
--[[
	OptimizationOrchestrator — Central AAA Optimization Manager
	Conecta todos os subsistemas de otimização e ajusta parâmetros
	baseado no tier de qualidade detectado pelo DeviceProfiler.
]]

local LODManager = require(script.Parent.Parent.Optimization.LODManager)
local FrustumCuller = require(script.Parent.Parent.Optimization.FrustumCuller)
local OcclusionCuller = require(script.Parent.Parent.Optimization.OcclusionCuller)
local StreamingController = require(script.Parent.Parent.Optimization.StreamingController)
local TextureStreamer = require(script.Parent.Parent.Optimization.TextureStreamer)
local DrawCallReducer = require(script.Parent.Parent.Optimization.DrawCallReducer)
local GarbageReducer = require(script.Parent.Parent.Optimization.GarbageReducer)
local AnimationCuller = require(script.Parent.Parent.Optimization.AnimationCuller)

local OptimizationOrchestrator = {}
OptimizationOrchestrator.__index = OptimizationOrchestrator

type TierDistances = {
	lodFull: number,
	lodMedium: number,
	lodLow: number,
	lodBillboard: number,
	lodHide: number,
	frustumMargin: number,
	occlusionMaxRay: number,
	textureFull: number,
	textureReduced: number,
	textureNone: number,
	shadowDist: number,
	collisionDist: number,
	animFull: number,
	animHalf: number,
	animPause: number,
}

local TIER_DISTANCES: { [string]: TierDistances } = {
	Ultra = {
		lodFull = 80, lodMedium = 200, lodLow = 400, lodBillboard = 600, lodHide = 1200,
		frustumMargin = 20,
		occlusionMaxRay = 800,
		textureFull = 150, textureReduced = 350, textureNone = 700,
		shadowDist = 200, collisionDist = 300,
		animFull = 100, animHalf = 200, animPause = 400,
	},
	High = {
		lodFull = 60, lodMedium = 150, lodLow = 300, lodBillboard = 500, lodHide = 900,
		frustumMargin = 18,
		occlusionMaxRay = 600,
		textureFull = 100, textureReduced = 250, textureNone = 500,
		shadowDist = 150, collisionDist = 200,
		animFull = 80, animHalf = 150, animPause = 300,
	},
	Medium = {
		lodFull = 50, lodMedium = 120, lodLow = 250, lodBillboard = 400, lodHide = 800,
		frustumMargin = 15,
		occlusionMaxRay = 500,
		textureFull = 80, textureReduced = 200, textureNone = 400,
		shadowDist = 100, collisionDist = 150,
		animFull = 60, animHalf = 120, animPause = 250,
	},
	Low = {
		lodFull = 30, lodMedium = 80, lodLow = 150, lodBillboard = 250, lodHide = 500,
		frustumMargin = 12,
		occlusionMaxRay = 350,
		textureFull = 50, textureReduced = 120, textureNone = 250,
		shadowDist = 60, collisionDist = 100,
		animFull = 40, animHalf = 80, animPause = 150,
	},
	Potato = {
		lodFull = 20, lodMedium = 50, lodLow = 100, lodBillboard = 150, lodHide = 300,
		frustumMargin = 10,
		occlusionMaxRay = 200,
		textureFull = 30, textureReduced = 80, textureNone = 150,
		shadowDist = 30, collisionDist = 60,
		animFull = 25, animHalf = 50, animPause = 100,
	},
}

function OptimizationOrchestrator.new()
	local self = setmetatable({
		_lod = nil :: typeof(LODManager.new())?,
		_frustum = nil :: typeof(FrustumCuller.new())?,
		_occlusion = nil :: typeof(OcclusionCuller.new())?,
		_streaming = nil :: typeof(StreamingController.new())?,
		_texture = nil :: typeof(TextureStreamer.new())?,
		_drawCall = nil :: typeof(DrawCallReducer.new())?,
		_garbage = nil :: typeof(GarbageReducer.new())?,
		_animation = nil :: typeof(AnimationCuller.new())?,
		_currentTier = "Medium",
	}, OptimizationOrchestrator)

	return self
end

function OptimizationOrchestrator.initialize(self: typeof(OptimizationOrchestrator.new()), tierName: string)
	self._currentTier = tierName
	local d = TIER_DISTANCES[tierName] or TIER_DISTANCES.Medium

	self._lod = LODManager.new({
		fullDistance = d.lodFull,
		mediumDistance = d.lodMedium,
		lowDistance = d.lodLow,
		billboardDistance = d.lodBillboard,
		hideDistance = d.lodHide,
		updateInterval = if tierName == "Potato" then 6 else 4,
		batchSize = if tierName == "Potato" then 20 else 40,
	})

	self._frustum = FrustumCuller.new({
		updateInterval = if tierName == "Potato" then 5 else 3,
		batchSize = if tierName == "Potato" then 30 else 50,
		marginDegrees = d.frustumMargin,
	})

	self._occlusion = OcclusionCuller.new({
		updateInterval = if tierName == "Potato" then 10 else 6,
		batchSize = if tierName == "Potato" then 10 else 20,
		maxRayDistance = d.occlusionMaxRay,
		minOccluderSize = 10,
	})

	self._streaming = StreamingController.new()

	self._texture = TextureStreamer.new({
		fullQualityDistance = d.textureFull,
		reducedQualityDistance = d.textureReduced,
		noTextureDistance = d.textureNone,
		updateInterval = if tierName == "Potato" then 12 else 8,
		batchSize = if tierName == "Potato" then 15 else 30,
	})

	self._drawCall = DrawCallReducer.new({
		shadowDistance = d.shadowDist,
		collisionDistance = d.collisionDist,
		smallPartThreshold = if tierName == "Potato" then 6 else 4,
		updateInterval = if tierName == "Potato" then 15 else 10,
		batchSize = if tierName == "Potato" then 30 else 60,
	})

	self._garbage = GarbageReducer.new({
		gcInterval = if tierName == "Potato" then 180 else 300,
		gcBudgetMs = 2,
		poolWarmupSize = if tierName == "Potato" then 3 else 5,
	})

	self._animation = AnimationCuller.new({
		fullAnimDistance = d.animFull,
		halfRateDistance = d.animHalf,
		pauseDistance = d.animPause,
		updateInterval = if tierName == "Potato" then 8 else 5,
		batchSize = if tierName == "Potato" then 10 else 20,
	})
end

function OptimizationOrchestrator.start(self: typeof(OptimizationOrchestrator.new()))
	if self._lod then self._lod:start() end
	if self._frustum then self._frustum:start() end
	if self._occlusion then self._occlusion:start() end
	if self._streaming then
		self._streaming:start()
		self._streaming:applyStreamingSettings(self._currentTier)
	end
	if self._texture then self._texture:start() end
	if self._drawCall then self._drawCall:start() end
	if self._garbage then self._garbage:start() end
	if self._animation then self._animation:start() end
end

function OptimizationOrchestrator.onQualityChanged(self: typeof(OptimizationOrchestrator.new()), tierName: string)
	if tierName == self._currentTier then
		return
	end
	self._currentTier = tierName
	local d = TIER_DISTANCES[tierName] or TIER_DISTANCES.Medium

	if self._lod then
		self._lod:updateDistances({
			fullDistance = d.lodFull,
			mediumDistance = d.lodMedium,
			lowDistance = d.lodLow,
			billboardDistance = d.lodBillboard,
			hideDistance = d.lodHide,
		})
	end

	if self._streaming then
		self._streaming:applyStreamingSettings(tierName)
	end
end

function OptimizationOrchestrator.getGarbageReducer(self: typeof(OptimizationOrchestrator.new())): typeof(GarbageReducer.new())?
	return self._garbage
end

function OptimizationOrchestrator.getStats(self: typeof(OptimizationOrchestrator.new())): string
	return string.format("Opt[%s] LOD:%s Frust:%s Occ:%s Tex:%s DC:%s Anim:%s",
		self._currentTier,
		if self._lod then "ON" else "OFF",
		if self._frustum then "ON" else "OFF",
		if self._occlusion then "ON" else "OFF",
		if self._texture then "ON" else "OFF",
		if self._drawCall then "ON" else "OFF",
		if self._animation then "ON" else "OFF"
	)
end

function OptimizationOrchestrator.destroy(self: typeof(OptimizationOrchestrator.new()))
	if self._lod then self._lod:destroy(); self._lod = nil end
	if self._frustum then self._frustum:destroy(); self._frustum = nil end
	if self._occlusion then self._occlusion:destroy(); self._occlusion = nil end
	if self._streaming then self._streaming:destroy(); self._streaming = nil end
	if self._texture then self._texture:destroy(); self._texture = nil end
	if self._drawCall then self._drawCall:destroy(); self._drawCall = nil end
	if self._garbage then self._garbage:destroy(); self._garbage = nil end
	if self._animation then self._animation:destroy(); self._animation = nil end
end

return OptimizationOrchestrator
