--!strict
--[[
	StreamingController — Distance-Based Streaming Management
	Técnica usada em: GTA V (streaming world), RDR2, Fortnite (world partition)
	Configura e gerencia o Instance Streaming do Roblox para maximizar
	performance em mobile. Ajusta StreamingTargetRadius e StreamingMinRadius
	baseado na qualidade do dispositivo. Também desabilita scripts/lógica
	pesada em objetos streamados para fora.
]]

local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local RunService = game:GetService("RunService")
local CollectionService = game:GetService("CollectionService")

local StreamingController = {}
StreamingController.__index = StreamingController

local TAG_STREAM_AWARE = "StreamAware"

type StreamConfig = {
	targetRadius: { [string]: number },
	minRadius: { [string]: number },
	streamingPauseDistance: number,
	updateInterval: number,
}

type StreamEntry = {
	instance: Model,
	wasStreamed: boolean,
	scripts: { BaseScript },
}

function StreamingController.new(config: StreamConfig?)
	local cfg = config or {
		targetRadius = {
			Ultra = 1024,
			High = 768,
			Medium = 512,
			Low = 256,
			Potato = 128,
		},
		minRadius = {
			Ultra = 256,
			High = 192,
			Medium = 128,
			Low = 64,
			Potato = 32,
		},
		streamingPauseDistance = 20,
		updateInterval = 10,
	}

	local self = setmetatable({
		_config = cfg,
		_entries = {} :: { StreamEntry },
		_connection = nil :: RBXScriptConnection?,
		_tagConnections = {} :: { RBXScriptConnection },
		_frameCounter = 0,
		_currentTier = "Medium",
	}, StreamingController)

	return self
end

function StreamingController.applyStreamingSettings(self: typeof(StreamingController.new()), tierName: string)
	self._currentTier = tierName

	if not Workspace:FindFirstChild("StreamingEnabled") then
		return
	end

	local targetR = self._config.targetRadius[tierName]
	local minR = self._config.minRadius[tierName]

	if targetR then
		Workspace.StreamingTargetRadius = targetR
	end
	if minR then
		Workspace.StreamingMinRadius = minR
	end
end

function StreamingController._collectScripts(_self: typeof(StreamingController.new()), model: Model): { BaseScript }
	local scripts = {}
	for _, desc in model:GetDescendants() do
		if desc:IsA("BaseScript") then
			table.insert(scripts, desc :: BaseScript)
		end
	end
	return scripts
end

function StreamingController._register(self: typeof(StreamingController.new()), inst: Instance)
	if not inst:IsA("Model") then
		return
	end
	local model = inst :: Model
	local entry: StreamEntry = {
		instance = model,
		wasStreamed = false,
		scripts = self:_collectScripts(model),
	}
	table.insert(self._entries, entry)
end

function StreamingController._unregister(self: typeof(StreamingController.new()), inst: Instance)
	for i = #self._entries, 1, -1 do
		if self._entries[i].instance == inst then
			local entry = self._entries[i]
			for _, script in entry.scripts do
				if script.Parent then
					script.Disabled = false
				end
			end
			table.remove(self._entries, i)
			break
		end
	end
end

function StreamingController._checkStreamState(_self: typeof(StreamingController.new()), entry: StreamEntry, camPos: Vector3)
	local primary = entry.instance.PrimaryPart
	if not primary then
		return
	end

	local delta = camPos - primary.Position
	local distSq = delta.X * delta.X + delta.Y * delta.Y + delta.Z * delta.Z
	local streamRadius = Workspace.StreamingTargetRadius
	local thresholdSq = streamRadius * streamRadius

	local shouldDisable = distSq > thresholdSq * 0.8

	if shouldDisable ~= entry.wasStreamed then
		entry.wasStreamed = shouldDisable
		for _, script in entry.scripts do
			if script.Parent then
				script.Disabled = shouldDisable
			end
		end
	end
end

function StreamingController.start(self: typeof(StreamingController.new()))
	for _, inst in CollectionService:GetTagged(TAG_STREAM_AWARE) do
		self:_register(inst)
	end

	table.insert(self._tagConnections, CollectionService:GetInstanceAddedSignal(TAG_STREAM_AWARE):Connect(function(inst)
		self:_register(inst)
	end))

	table.insert(self._tagConnections, CollectionService:GetInstanceRemovedSignal(TAG_STREAM_AWARE):Connect(function(inst)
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

		for _, entry in self._entries do
			if entry.instance.Parent then
				self:_checkStreamState(entry, camPos)
			end
		end
	end)
end

function StreamingController.destroy(self: typeof(StreamingController.new()))
	if self._connection then
		self._connection:Disconnect()
		self._connection = nil
	end
	for _, conn in self._tagConnections do
		conn:Disconnect()
	end
	table.clear(self._tagConnections)
	for _, entry in self._entries do
		for _, script in entry.scripts do
			if script.Parent then
				script.Disabled = false
			end
		end
	end
	table.clear(self._entries)
end

return StreamingController
