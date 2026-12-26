--!strict
--[[
	ReflectionSystem: reflexos simulados para superfícies molhadas/metálicas.

	Estratégia de otimização mobile:
	- Usa SurfaceAppearance com metalness/roughness em vez de raytrace.
	- Atualiza reflexos em frame-skip (a cada N frames conforme tier).
	- Pool de materiais reutilizáveis para evitar GC.
	- Tags CollectionService para selecionar superfícies reflexivas.
]]

local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")
local Lighting = game:GetService("Lighting")

local QualityPresets = require(script.Parent.Parent.Config.QualityPresets)
type QualityPreset = QualityPresets.QualityPreset

local REFLECTIVE_TAG = "ReflectiveSurface"
local WET_TAG = "WetSurface"

local ReflectionSystem = {}
ReflectionSystem.__index = ReflectionSystem

export type ReflectionInstance = typeof(setmetatable({} :: {
	_enabled: boolean,
	_updateRate: number,
	_frameCounter: number,
	_surfaces: { BasePart },
	_originalMaterials: { [BasePart]: { Material: Enum.Material, Reflectance: number } },
	_wetMode: boolean,
	_lastReflectance: number,
	_heartbeatConn: RBXScriptConnection?,
	_tagConn: RBXScriptConnection?,
	_tagRemoveConn: RBXScriptConnection?,
}, ReflectionSystem))

function ReflectionSystem.new(): ReflectionInstance
	local self = setmetatable({}, ReflectionSystem) :: any
	self._enabled = false
	self._updateRate = 3
	self._frameCounter = 0
	self._surfaces = {}
	self._originalMaterials = {}
	self._wetMode = false
	self._lastReflectance = -1
	return self
end

function ReflectionSystem.start(self: ReflectionInstance)
	for _, obj in CollectionService:GetTagged(REFLECTIVE_TAG) do
		if obj:IsA("BasePart") then
			self:_registerSurface(obj :: BasePart)
		end
	end

	self._tagConn = CollectionService:GetInstanceAddedSignal(REFLECTIVE_TAG):Connect(function(obj)
		if obj:IsA("BasePart") then
			self:_registerSurface(obj :: BasePart)
		end
	end)

	self._tagRemoveConn = CollectionService:GetInstanceRemovedSignal(REFLECTIVE_TAG):Connect(function(obj)
		if obj:IsA("BasePart") then
			self:_unregisterSurface(obj :: BasePart)
		end
	end)

	self._heartbeatConn = RunService.Heartbeat:Connect(function()
		if not self._enabled then return end

		self._frameCounter += 1
		if self._frameCounter < self._updateRate then return end
		self._frameCounter = 0

		self:_updateReflections()
	end)
end

function ReflectionSystem._registerSurface(self: ReflectionInstance, part: BasePart)
	if self._originalMaterials[part] then return end

	self._originalMaterials[part] = {
		Material = part.Material,
		Reflectance = part.Reflectance,
	}
	table.insert(self._surfaces, part)
end

function ReflectionSystem._unregisterSurface(self: ReflectionInstance, part: BasePart)
	local orig = self._originalMaterials[part]
	if orig then
		part.Material = orig.Material
		part.Reflectance = orig.Reflectance
		self._originalMaterials[part] = nil
	end

	local idx = table.find(self._surfaces, part)
	if idx then
		table.remove(self._surfaces, idx)
	end
end

function ReflectionSystem._updateReflections(self: ReflectionInstance)
	local targetReflectance = if self._wetMode then 0.4 else 0.2
	local clockTime = Lighting.ClockTime
	local isNight = clockTime < 6 or clockTime > 19

	if isNight then
		targetReflectance *= 1.3
	end

	if self._lastReflectance == targetReflectance then return end
	self._lastReflectance = targetReflectance

	for _, part in self._surfaces do
		if part.Parent then
			part.Reflectance = targetReflectance
		end
	end
end

function ReflectionSystem.applyPreset(self: ReflectionInstance, preset: QualityPreset)
	self._enabled = preset.ReflectionEnabled
	self._updateRate = preset.ReflectionUpdateRate

	if not self._enabled then
		for part, orig in self._originalMaterials do
			if part.Parent then
				part.Reflectance = orig.Reflectance
			end
		end
	end
end

function ReflectionSystem.setWetMode(self: ReflectionInstance, wet: boolean)
	self._wetMode = wet
	self._lastReflectance = -1
	if wet then
		for _, obj in CollectionService:GetTagged(WET_TAG) do
			if obj:IsA("BasePart") then
				self:_registerSurface(obj :: BasePart)
			end
		end
	else
		for _, obj in CollectionService:GetTagged(WET_TAG) do
			if obj:IsA("BasePart") and not CollectionService:HasTag(obj, REFLECTIVE_TAG) then
				self:_unregisterSurface(obj :: BasePart)
			end
		end
	end
end

function ReflectionSystem.destroy(self: ReflectionInstance)
	if self._heartbeatConn then
		self._heartbeatConn:Disconnect()
	end
	if self._tagConn then
		self._tagConn:Disconnect()
	end
	if self._tagRemoveConn then
		self._tagRemoveConn:Disconnect()
	end

	for part, orig in self._originalMaterials do
		if part.Parent then
			part.Material = orig.Material
			part.Reflectance = orig.Reflectance
		end
	end
end

return ReflectionSystem
