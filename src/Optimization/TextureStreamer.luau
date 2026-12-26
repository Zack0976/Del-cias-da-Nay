--!strict
--[[
	TextureStreamer — Distance-Based Texture Quality
	Técnica usada em: Unreal Nanite/Virtual Textures, GTA V (texture pop-in), idTech megatextures
	Objetos distantes usam texturas de menor qualidade (ou nenhuma textura).
	Em Roblox: controla Decal/Texture transparency e SurfaceAppearance por distância.
]]

local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local TextureStreamer = {}
TextureStreamer.__index = TextureStreamer

local TAG = "TextureStreamed"

type TextureEntry = {
	instance: BasePart,
	decals: { Decal | Texture },
	surfaceAppearances: { SurfaceAppearance },
	saOriginalParents: { BasePart },
	currentQuality: number,
}

type TextureConfig = {
	fullQualityDistance: number,
	reducedQualityDistance: number,
	noTextureDistance: number,
	updateInterval: number,
	batchSize: number,
}

function TextureStreamer.new(config: TextureConfig?)
	local cfg = config or {
		fullQualityDistance = 80,
		reducedQualityDistance = 200,
		noTextureDistance = 400,
		updateInterval = 8,
		batchSize = 30,
	}

	local storageFolder = Instance.new("Folder")
	storageFolder.Name = "ECC_TextureStorage"
	storageFolder.Parent = game:GetService("ReplicatedStorage")

	local self = setmetatable({
		_config = cfg,
		_entries = {} :: { TextureEntry },
		_frameCounter = 0,
		_batchIndex = 1,
		_connection = nil :: RBXScriptConnection?,
		_tagConnections = {} :: { RBXScriptConnection },
		_storageFolder = storageFolder,
	}, TextureStreamer)

	return self
end

function TextureStreamer._collectTextures(_self: typeof(TextureStreamer.new()), part: BasePart): ({ Decal | Texture }, { SurfaceAppearance })
	local decals: { Decal | Texture } = {}
	local surfaces: { SurfaceAppearance } = {}

	for _, child in part:GetChildren() do
		if child:IsA("Decal") or child:IsA("Texture") then
			table.insert(decals, child :: Decal | Texture)
		elseif child:IsA("SurfaceAppearance") then
			table.insert(surfaces, child :: SurfaceAppearance)
		end
	end

	return decals, surfaces
end

function TextureStreamer._register(self: typeof(TextureStreamer.new()), inst: Instance)
	if not inst:IsA("BasePart") then
		return
	end
	local part = inst :: BasePart
	local decals, surfaces = self:_collectTextures(part)

	local saParents: { BasePart } = {}
	for _ in surfaces do
		table.insert(saParents, part)
	end

	local entry: TextureEntry = {
		instance = part,
		decals = decals,
		surfaceAppearances = surfaces,
		saOriginalParents = saParents,
		currentQuality = 1,
	}
	table.insert(self._entries, entry)
end

function TextureStreamer._unregister(self: typeof(TextureStreamer.new()), inst: Instance)
	for i = #self._entries, 1, -1 do
		if self._entries[i].instance == inst then
			self:_applyQuality(self._entries[i], 1)
			table.remove(self._entries, i)
			break
		end
	end
end

function TextureStreamer._applyQuality(self: typeof(TextureStreamer.new()), entry: TextureEntry, quality: number)
	if entry.currentQuality == quality then
		return
	end
	entry.currentQuality = quality

	if quality == 1 then
		for _, decal in entry.decals do
			decal.Transparency = 0
		end
		for i, sa in entry.surfaceAppearances do
			sa.Parent = entry.saOriginalParents[i]
		end
	elseif quality == 0.5 then
		for _, decal in entry.decals do
			decal.Transparency = 0.3
		end
		for _, sa in entry.surfaceAppearances do
			sa.Parent = self._storageFolder
		end
	else
		for _, decal in entry.decals do
			decal.Transparency = 1
		end
		for _, sa in entry.surfaceAppearances do
			sa.Parent = self._storageFolder
		end
	end
end

function TextureStreamer._determineQuality(self: typeof(TextureStreamer.new()), distSq: number): number
	local cfg = self._config
	if distSq <= cfg.fullQualityDistance * cfg.fullQualityDistance then
		return 1
	elseif distSq <= cfg.reducedQualityDistance * cfg.reducedQualityDistance then
		return 0.5
	else
		return 0
	end
end

function TextureStreamer.start(self: typeof(TextureStreamer.new()))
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
				local quality = self:_determineQuality(distSq)
				self:_applyQuality(entry, quality)
			end
		end

		self._batchIndex = if batchEnd >= count then 1 else batchEnd + 1
	end)
end

function TextureStreamer.destroy(self: typeof(TextureStreamer.new()))
	if self._connection then
		self._connection:Disconnect()
		self._connection = nil
	end
	for _, conn in self._tagConnections do
		conn:Disconnect()
	end
	table.clear(self._tagConnections)
	for _, entry in self._entries do
		self:_applyQuality(entry, 1)
	end
	table.clear(self._entries)
	if self._storageFolder then
		self._storageFolder:Destroy()
	end
end

return TextureStreamer
