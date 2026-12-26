--!strict
--[[
	OcclusionCuller — Occlusion Culling via Raycasting
	Técnica usada em: GTA V (Hi-Z buffer), Unreal (software occlusion), Unity (umbra)
	Objetos bloqueados por geometria sólida (paredes, prédios) são desativados.
	Em Roblox não temos acesso ao depth buffer, então usamos raycasts amostrais.
]]

local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local OcclusionCuller = {}
OcclusionCuller.__index = OcclusionCuller

local TAG = "OcclusionManaged"

type OcclusionEntry = {
	instance: BasePart | Model,
	isOccluded: boolean,
	lastCheckFrame: number,
}

type OcclusionConfig = {
	updateInterval: number,
	batchSize: number,
	maxRayDistance: number,
	minOccluderSize: number,
}

function OcclusionCuller.new(config: OcclusionConfig?)
	local cfg = config or {
		updateInterval = 6,
		batchSize = 20,
		maxRayDistance = 500,
		minOccluderSize = 10,
	}

	local rayParams = RaycastParams.new()
	rayParams.FilterType = Enum.RaycastFilterType.Exclude
	rayParams.IgnoreWater = true

	local self = setmetatable({
		_config = cfg,
		_entries = {} :: { OcclusionEntry },
		_frameCounter = 0,
		_batchIndex = 1,
		_connection = nil :: RBXScriptConnection?,
		_tagConnections = {} :: { RBXScriptConnection },
		_localCharFilter = {} :: { Instance },
		_rayParams = rayParams,
		_charConn = nil :: RBXScriptConnection?,
	}, OcclusionCuller)

	return self
end

function OcclusionCuller._getPosition(_self: typeof(OcclusionCuller.new()), inst: Instance): Vector3?
	if inst:IsA("BasePart") then
		return (inst :: BasePart).Position
	elseif inst:IsA("Model") then
		local primary = (inst :: Model).PrimaryPart
		if primary then
			return primary.Position
		end
		local first = inst:FindFirstChildWhichIsA("BasePart")
		if first then
			return (first :: BasePart).Position
		end
	end
	return nil
end

function OcclusionCuller._isOccluded(self: typeof(OcclusionCuller.new()), camPos: Vector3, targetPos: Vector3): boolean
	local direction = targetPos - camPos
	local distance = direction.Magnitude
	if distance > self._config.maxRayDistance or distance < 1 then
		return false
	end

	self._rayParams.FilterDescendantsInstances = self._localCharFilter

	local result = Workspace:Raycast(camPos, direction, self._rayParams)
	if not result then
		return false
	end

	local hitPart = result.Instance
	local hitDist = result.Distance

	if hitDist >= distance - 2 then
		return false
	end

	if hitPart:IsA("BasePart") then
		local size = hitPart.Size
		local minDim = math.min(size.X, size.Y, size.Z)
		if minDim < self._config.minOccluderSize then
			return false
		end
	end

	return true
end

function OcclusionCuller._applyOcclusion(_self: typeof(OcclusionCuller.new()), entry: OcclusionEntry, occluded: boolean)
	if entry.isOccluded == occluded then
		return
	end
	entry.isOccluded = occluded

	local inst = entry.instance

	local function setDescendants(parent: Instance, hidden: boolean)
		for _, desc in parent:GetDescendants() do
			if desc:IsA("ParticleEmitter") or desc:IsA("Fire") or desc:IsA("Smoke")
				or desc:IsA("Sparkles") or desc:IsA("Beam") or desc:IsA("Trail") then
				(desc :: any).Enabled = not hidden
			elseif desc:IsA("PointLight") or desc:IsA("SpotLight") or desc:IsA("SurfaceLight") then
				(desc :: any).Enabled = not hidden
			elseif desc:IsA("Sound") then
				local snd = desc :: Sound
				if hidden then
					snd.Volume = 0
				else
					snd.Volume = snd:GetAttribute("OriginalVolume") or 0.5
				end
			end
		end
	end

	if occluded then
		for _, desc in inst:GetDescendants() do
			if desc:IsA("Sound") then
				(desc :: Sound):SetAttribute("OriginalVolume", (desc :: Sound).Volume)
			end
		end
	end

	setDescendants(inst, occluded)
end

function OcclusionCuller._register(self: typeof(OcclusionCuller.new()), inst: Instance)
	if not (inst:IsA("BasePart") or inst:IsA("Model")) then
		return
	end
	local entry: OcclusionEntry = {
		instance = inst :: BasePart | Model,
		isOccluded = false,
		lastCheckFrame = 0,
	}
	table.insert(self._entries, entry)
end

function OcclusionCuller._unregister(self: typeof(OcclusionCuller.new()), inst: Instance)
	for i = #self._entries, 1, -1 do
		if self._entries[i].instance == inst then
			self:_applyOcclusion(self._entries[i], false)
			table.remove(self._entries, i)
			break
		end
	end
end

function OcclusionCuller.start(self: typeof(OcclusionCuller.new()))
	local Players = game:GetService("Players")
	local player = Players.LocalPlayer
	if not player then
		return
	end
	if player.Character then
		self._localCharFilter = { player.Character }
	end
	self._charConn = player.CharacterAdded:Connect(function(char)
		self._localCharFilter = { char }
	end)

	for _, inst in CollectionService:GetTagged(TAG) do
		self:_register(inst)
	end

	table.insert(self._tagConnections, CollectionService:GetInstanceAddedSignal(TAG):Connect(function(inst)
		self:_register(inst)
	end))

	table.insert(self._tagConnections, CollectionService:GetInstanceRemovedSignal(TAG):Connect(function(inst)
		self:_unregister(inst)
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
				local pos = self:_getPosition(entry.instance)
				if pos then
					local occluded = self:_isOccluded(camPos, pos)
					self:_applyOcclusion(entry, occluded)
				end
			end
		end

		self._batchIndex = if batchEnd >= count then 1 else batchEnd + 1
	end)
end

function OcclusionCuller.destroy(self: typeof(OcclusionCuller.new()))
	if self._connection then
		self._connection:Disconnect()
		self._connection = nil
	end
	if self._charConn then
		self._charConn:Disconnect()
		self._charConn = nil
	end
	for _, conn in self._tagConnections do
		conn:Disconnect()
	end
	table.clear(self._tagConnections)
	for _, entry in self._entries do
		self:_applyOcclusion(entry, false)
	end
	table.clear(self._entries)
end

return OcclusionCuller
