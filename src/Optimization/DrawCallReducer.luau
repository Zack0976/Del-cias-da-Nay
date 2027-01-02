--!strict
--[[
	DrawCallReducer — Draw Call Batching & Reduction
	Técnica usada em: GTA V (instance batching), Unreal (ISM/HISM), Unity (SRP batcher)
	Reduz draw calls agrupando partes similares e desabilitando
	sombras/colisão em objetos pequenos ou distantes.
	Roblox SLIM (2025) já faz isso para meshes, mas este módulo
	complementa desabilitando features que o engine não otimiza sozinho.
]]

local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local DrawCallReducer = {}
DrawCallReducer.__index = DrawCallReducer

local TAG = "DrawCallManaged"

type DrawCallEntry = {
	instance: BasePart,
	originalCastShadow: boolean,
	originalCanCollide: boolean,
	currentState: "full" | "reduced" | "minimal",
}

type DrawCallConfig = {
	shadowDistance: number,
	collisionDistance: number,
	smallPartThreshold: number,
	updateInterval: number,
	batchSize: number,
}

function DrawCallReducer.new(config: DrawCallConfig?)
	local cfg = config or {
		shadowDistance = 100,
		collisionDistance = 150,
		smallPartThreshold = 4,
		updateInterval = 10,
		batchSize = 60,
	}

	local self = setmetatable({
		_config = cfg,
		_entries = {} :: { DrawCallEntry },
		_frameCounter = 0,
		_batchIndex = 1,
		_connection = nil :: RBXScriptConnection?,
		_tagConnections = {} :: { RBXScriptConnection },
	}, DrawCallReducer)

	return self
end

function DrawCallReducer._isSmallPart(self: typeof(DrawCallReducer.new()), part: BasePart): boolean
	local size = part.Size
	local maxDim = math.max(size.X, size.Y, size.Z)
	return maxDim < self._config.smallPartThreshold
end

function DrawCallReducer._register(self: typeof(DrawCallReducer.new()), inst: Instance)
	if not inst:IsA("BasePart") then
		return
	end
	local part = inst :: BasePart
	local entry: DrawCallEntry = {
		instance = part,
		originalCastShadow = part.CastShadow,
		originalCanCollide = part.CanCollide,
		currentState = "full",
	}
	table.insert(self._entries, entry)
end

function DrawCallReducer._unregister(self: typeof(DrawCallReducer.new()), inst: Instance)
	for i = #self._entries, 1, -1 do
		local entry = self._entries[i]
		if entry.instance == inst then
			if entry.instance.Parent then
				entry.instance.CastShadow = entry.originalCastShadow
				entry.instance.CanCollide = entry.originalCanCollide
			end
			table.remove(self._entries, i)
			break
		end
	end
end

function DrawCallReducer._applyState(self: typeof(DrawCallReducer.new()), entry: DrawCallEntry, state: "full" | "reduced" | "minimal")
	if entry.currentState == state then
		return
	end
	entry.currentState = state

	local part = entry.instance

	if state == "full" then
		part.CastShadow = entry.originalCastShadow
		part.CanCollide = entry.originalCanCollide
	elseif state == "reduced" then
		if self:_isSmallPart(part) then
			part.CastShadow = false
		end
		part.CanCollide = entry.originalCanCollide
	elseif state == "minimal" then
		part.CastShadow = false
		if not part.Anchored then
			part.CanCollide = entry.originalCanCollide
		else
			part.CanCollide = false
		end
	end
end

function DrawCallReducer._determineState(self: typeof(DrawCallReducer.new()), distSq: number): "full" | "reduced" | "minimal"
	local cfg = self._config
	if distSq <= cfg.shadowDistance * cfg.shadowDistance then
		return "full"
	elseif distSq <= cfg.collisionDistance * cfg.collisionDistance then
		return "reduced"
	else
		return "minimal"
	end
end

function DrawCallReducer.start(self: typeof(DrawCallReducer.new()))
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
				local delta = camPos - entry.instance.Position
				local distSq = delta.X * delta.X + delta.Y * delta.Y + delta.Z * delta.Z
				local state = self:_determineState(distSq)
				self:_applyState(entry, state)
			end
		end

		self._batchIndex = if batchEnd >= count then 1 else batchEnd + 1
	end)
end

function DrawCallReducer.destroy(self: typeof(DrawCallReducer.new()))
	if self._connection then
		self._connection:Disconnect()
		self._connection = nil
	end
	for _, conn in self._tagConnections do
		conn:Disconnect()
	end
	table.clear(self._tagConnections)
	for _, entry in self._entries do
		if entry.instance.Parent then
			entry.instance.CastShadow = entry.originalCastShadow
			entry.instance.CanCollide = entry.originalCanCollide
		end
	end
	table.clear(self._entries)
end

return DrawCallReducer
