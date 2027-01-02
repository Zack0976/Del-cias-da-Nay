--!strict
--[[
	ParticleThrottler: controla quantidade e lifetime de partículas
	baseado no tier de qualidade ativo. Escala emitters existentes
	e aplica caps a novos emitters.
]]

local CollectionService = game:GetService("CollectionService")

local QualityPresets = require(script.Parent.Parent.Config.QualityPresets)
type QualityPreset = QualityPresets.QualityPreset

local PARTICLE_TAG = "ManagedParticle"

local ParticleThrottler = {}
ParticleThrottler.__index = ParticleThrottler

export type ParticleThrottlerInstance = typeof(setmetatable({} :: {
	_originalRates: { [ParticleEmitter]: number },
	_maxParticles: number,
	_multiplier: number,
	_tagConn: RBXScriptConnection?,
	_tagRemoveConn: RBXScriptConnection?,
}, ParticleThrottler))

function ParticleThrottler.new(): ParticleThrottlerInstance
	local self = setmetatable({}, ParticleThrottler) :: any
	self._originalRates = {}
	self._maxParticles = 500
	self._multiplier = 1.0
	return self
end

function ParticleThrottler.start(self: ParticleThrottlerInstance)
	for _, obj in CollectionService:GetTagged(PARTICLE_TAG) do
		if obj:IsA("ParticleEmitter") then
			self:_registerEmitter(obj :: ParticleEmitter)
		end
	end

	self._tagConn = CollectionService:GetInstanceAddedSignal(PARTICLE_TAG):Connect(function(obj)
		if obj:IsA("ParticleEmitter") then
			self:_registerEmitter(obj :: ParticleEmitter)
		end
	end)

	self._tagRemoveConn = CollectionService:GetInstanceRemovedSignal(PARTICLE_TAG):Connect(function(obj)
		if obj:IsA("ParticleEmitter") then
			self._originalRates[obj :: ParticleEmitter] = nil
		end
	end)
end

function ParticleThrottler._registerEmitter(self: ParticleThrottlerInstance, emitter: ParticleEmitter)
	if not self._originalRates[emitter] then
		self._originalRates[emitter] = emitter.Rate
	end
	emitter.Rate = math.floor(self._originalRates[emitter] * self._multiplier)
end

function ParticleThrottler.applyPreset(self: ParticleThrottlerInstance, preset: QualityPreset)
	self._multiplier = preset.ParticleMultiplier
	self._maxParticles = preset.MaxParticles

	local activeCount = 0
	for emitter, originalRate in self._originalRates do
		if emitter.Parent then
			activeCount += 1
			if activeCount > self._maxParticles then
				emitter.Enabled = false
			else
				emitter.Enabled = true
				emitter.Rate = math.floor(originalRate * self._multiplier)
			end
		end
	end
end

function ParticleThrottler.destroy(self: ParticleThrottlerInstance)
	for emitter, originalRate in self._originalRates do
		if emitter.Parent then
			emitter.Rate = originalRate
			emitter.Enabled = true
		end
	end
	self._originalRates = {}

	if self._tagConn then
		self._tagConn:Disconnect()
	end
	if self._tagRemoveConn then
		self._tagRemoveConn:Disconnect()
	end
end

return ParticleThrottler
