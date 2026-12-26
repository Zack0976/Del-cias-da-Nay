--!strict
--[[
	LODManager — Level of Detail system
	Técnica usada em: GTA V, RDR2, Unreal Engine Nanite
	Objetos distantes recebem meshes simplificadas ou são substituídos por impostores (billboards).
	Roblox não expõe meshes customizadas em runtime, então usamos:
	  - Redução de detalhes via RenderFidelity/DecalTransparency
	  - Troca de modelos tagueados por CollectionService
	  - Desativação de efeitos (Beam, Trail, Fire, Smoke, ParticleEmitter)
]]

local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")
local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")

local LODManager = {}
LODManager.__index = LODManager

export type LODTier = "Full" | "Medium" | "Low" | "Billboard" | "Hidden"

type LODEntry = {
	instance: BasePart | Model,
	origin: Vector3,
	currentTier: LODTier,
	fullChildren: { Instance }?,
}

type LODConfig = {
	fullDistance: number,
	mediumDistance: number,
	lowDistance: number,
	billboardDistance: number,
	hideDistance: number,
	updateInterval: number,
	batchSize: number,
}

local TAG_LOD = "LODManaged"
local TAG_LOD_DETAIL = "LODDetail"
local TAG_LOD_BILLBOARD = "LODBillboard"

local EFFECT_CLASSES = {
	"ParticleEmitter", "Fire", "Smoke", "Sparkles",
	"Beam", "Trail", "PointLight", "SpotLight", "SurfaceLight",
}

function LODManager.new(config: LODConfig?)
	local cfg = config or {
		fullDistance = 50,
		mediumDistance = 120,
		lowDistance = 250,
		billboardDistance = 400,
		hideDistance = 800,
		updateInterval = 4,
		batchSize = 40,
	}

	local self = setmetatable({
		_config = cfg,
		_entries = {} :: { LODEntry },
		_frameCounter = 0,
		_batchIndex = 1,
		_connection = nil :: RBXScriptConnection?,
		_tagConnections = {} :: { RBXScriptConnection },
	}, LODManager)

	return self
end

function LODManager._getOrigin(_self: typeof(LODManager.new()), inst: Instance): Vector3
	if inst:IsA("Model") then
		local primary = (inst :: Model).PrimaryPart
		if primary then
			return primary.Position
		end
		local first = inst:FindFirstChildWhichIsA("BasePart")
		if first then
			return (first :: BasePart).Position
		end
		return Vector3.zero
	elseif inst:IsA("BasePart") then
		return (inst :: BasePart).Position
	end
	return Vector3.zero
end

function LODManager._determineTier(self: typeof(LODManager.new()), distSq: number): LODTier
	local cfg = self._config
	if distSq <= cfg.fullDistance * cfg.fullDistance then
		return "Full"
	elseif distSq <= cfg.mediumDistance * cfg.mediumDistance then
		return "Medium"
	elseif distSq <= cfg.lowDistance * cfg.lowDistance then
		return "Low"
	elseif distSq <= cfg.billboardDistance * cfg.billboardDistance then
		return "Billboard"
	else
		return "Hidden"
	end
end

function LODManager._setEffectsEnabled(_self: typeof(LODManager.new()), inst: Instance, enabled: boolean)
	for _, className in EFFECT_CLASSES do
		for _, effect in inst:GetDescendants() do
			if effect:IsA(className) then
				(effect :: any).Enabled = enabled
			end
		end
	end
end

function LODManager._applyTier(self: typeof(LODManager.new()), entry: LODEntry, tier: LODTier)
	if entry.currentTier == tier then
		return
	end
	entry.currentTier = tier

	local inst = entry.instance

	if tier == "Hidden" then
		if inst:IsA("Model") then
			for _, part in inst:GetDescendants() do
				if part:IsA("BasePart") then
					(part :: BasePart).Transparency = 1
				end
			end
		elseif inst:IsA("BasePart") then
			inst.Transparency = 1
		end
		self:_setEffectsEnabled(inst, false)
		return
	end

	if inst:IsA("Model") then
		for _, part in inst:GetDescendants() do
			if part:IsA("BasePart") and not CollectionService:HasTag(part, TAG_LOD_DETAIL) then
				(part :: BasePart).Transparency = 0
			end
		end
	elseif inst:IsA("BasePart") then
		inst.Transparency = 0
	end

	if tier == "Full" then
		self:_setEffectsEnabled(inst, true)
		for _, detail in CollectionService:GetTagged(TAG_LOD_DETAIL) do
			if detail:IsDescendantOf(inst) and detail:IsA("BasePart") then
				(detail :: BasePart).Transparency = 0
			end
		end
	elseif tier == "Medium" then
		self:_setEffectsEnabled(inst, true)
		for _, detail in CollectionService:GetTagged(TAG_LOD_DETAIL) do
			if detail:IsDescendantOf(inst) and detail:IsA("BasePart") then
				(detail :: BasePart).Transparency = 1
			end
		end
	elseif tier == "Low" then
		self:_setEffectsEnabled(inst, false)
		for _, detail in CollectionService:GetTagged(TAG_LOD_DETAIL) do
			if detail:IsDescendantOf(inst) and detail:IsA("BasePart") then
				(detail :: BasePart).Transparency = 1
			end
		end
	elseif tier == "Billboard" then
		self:_setEffectsEnabled(inst, false)
		for _, detail in CollectionService:GetTagged(TAG_LOD_DETAIL) do
			if detail:IsDescendantOf(inst) and detail:IsA("BasePart") then
				(detail :: BasePart).Transparency = 1
			end
		end
		if inst:IsA("Model") then
			for _, part in inst:GetDescendants() do
				if part:IsA("BasePart") and not CollectionService:HasTag(part, TAG_LOD_BILLBOARD) then
					(part :: BasePart).Transparency = 1
				end
			end
		end
	end
end

function LODManager._registerInstance(self: typeof(LODManager.new()), inst: Instance)
	if not (inst:IsA("BasePart") or inst:IsA("Model")) then
		return
	end

	local entry: LODEntry = {
		instance = inst :: BasePart | Model,
		origin = self:_getOrigin(inst),
		currentTier = "Full",
	}
	table.insert(self._entries, entry)
end

function LODManager._unregisterInstance(self: typeof(LODManager.new()), inst: Instance)
	for i = #self._entries, 1, -1 do
		if self._entries[i].instance == inst then
			table.remove(self._entries, i)
			break
		end
	end
end

function LODManager.start(self: typeof(LODManager.new()))
	for _, inst in CollectionService:GetTagged(TAG_LOD) do
		self:_registerInstance(inst)
	end

	table.insert(self._tagConnections, CollectionService:GetInstanceAddedSignal(TAG_LOD):Connect(function(inst)
		self:_registerInstance(inst)
	end))

	table.insert(self._tagConnections, CollectionService:GetInstanceRemovedSignal(TAG_LOD):Connect(function(inst)
		self:_unregisterInstance(inst)
	end))

	self._connection = RunService.Heartbeat:Connect(function()
		self._frameCounter += 1
		if self._frameCounter % self._config.updateInterval ~= 0 then
			return
		end

		local camera = Workspace.CurrentCamera
		if not camera then
			return
		end
		local camPos = camera.CFrame.Position

		local entries = self._entries
		local count = #entries
		if count == 0 then
			return
		end

		local batchEnd = math.min(self._batchIndex + self._config.batchSize - 1, count)
		for i = self._batchIndex, batchEnd do
			local entry = entries[i]
			if entry.instance.Parent then
				entry.origin = self:_getOrigin(entry.instance)
				local delta = camPos - entry.origin
				local distSq = delta.X * delta.X + delta.Y * delta.Y + delta.Z * delta.Z
				local tier = self:_determineTier(distSq)
				self:_applyTier(entry, tier)
			end
		end

		self._batchIndex = if batchEnd >= count then 1 else batchEnd + 1
	end)
end

function LODManager.updateDistances(self: typeof(LODManager.new()), distances: {
	fullDistance: number?,
	mediumDistance: number?,
	lowDistance: number?,
	billboardDistance: number?,
	hideDistance: number?,
})
	if distances.fullDistance then self._config.fullDistance = distances.fullDistance end
	if distances.mediumDistance then self._config.mediumDistance = distances.mediumDistance end
	if distances.lowDistance then self._config.lowDistance = distances.lowDistance end
	if distances.billboardDistance then self._config.billboardDistance = distances.billboardDistance end
	if distances.hideDistance then self._config.hideDistance = distances.hideDistance end
end

function LODManager.destroy(self: typeof(LODManager.new()))
	if self._connection then
		self._connection:Disconnect()
		self._connection = nil
	end
	for _, conn in self._tagConnections do
		conn:Disconnect()
	end
	table.clear(self._tagConnections)
	table.clear(self._entries)
end

return LODManager
