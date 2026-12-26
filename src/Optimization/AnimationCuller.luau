--!strict
--[[
	AnimationCuller — Distance-Based Animation LOD
	Técnica usada em: GTA V (ped animation LOD), RDR2 (NPC simplification), Assassin's Creed
	NPCs/inimigos distantes param de animar ou usam animações simplificadas.
	Roblox continua calculando AnimationTracks mesmo fora de tela.
	Este módulo pausa/resume animações baseado na distância ao jogador.
]]

local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local AnimationCuller = {}
AnimationCuller.__index = AnimationCuller

local TAG = "AnimationCulled"

type AnimEntry = {
	model: Model,
	animator: Animator?,
	cachedTracks: { AnimationTrack },
	lastTrackRefresh: number,
	wasPaused: boolean,
	speedMultiplier: number,
}

type AnimCullConfig = {
	fullAnimDistance: number,
	halfRateDistance: number,
	pauseDistance: number,
	updateInterval: number,
	batchSize: number,
}

function AnimationCuller.new(config: AnimCullConfig?)
	local cfg = config or {
		fullAnimDistance = 60,
		halfRateDistance = 120,
		pauseDistance = 250,
		updateInterval = 5,
		batchSize = 20,
	}

	local self = setmetatable({
		_config = cfg,
		_entries = {} :: { AnimEntry },
		_frameCounter = 0,
		_batchIndex = 1,
		_connection = nil :: RBXScriptConnection?,
		_tagConnections = {} :: { RBXScriptConnection },
	}, AnimationCuller)

	return self
end

function AnimationCuller._findAnimator(_self: typeof(AnimationCuller.new()), model: Model): Animator?
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if humanoid then
		local animator = humanoid:FindFirstChildOfClass("Animator")
		if animator then
			return animator
		end
	end
	local animController = model:FindFirstChildOfClass("AnimationController")
	if animController then
		local animator = animController:FindFirstChildOfClass("Animator")
		if animator then
			return animator
		end
	end
	return nil
end

function AnimationCuller._register(self: typeof(AnimationCuller.new()), inst: Instance)
	if not inst:IsA("Model") then
		return
	end
	local model = inst :: Model
	local animator = self:_findAnimator(model)

	local entry: AnimEntry = {
		model = model,
		animator = animator,
		cachedTracks = {},
		lastTrackRefresh = 0,
		wasPaused = false,
		speedMultiplier = 1,
	}
	table.insert(self._entries, entry)
end

function AnimationCuller._unregister(self: typeof(AnimationCuller.new()), inst: Instance)
	for i = #self._entries, 1, -1 do
		if self._entries[i].model == inst then
			local entry = self._entries[i]
			self:_applyAnimState(entry, 1, false)
			table.remove(self._entries, i)
			break
		end
	end
end

local TRACK_REFRESH_INTERVAL = 60

function AnimationCuller._refreshTracks(_self: typeof(AnimationCuller.new()), entry: AnimEntry)
	local now = os.clock()
	if now - entry.lastTrackRefresh < TRACK_REFRESH_INTERVAL and #entry.cachedTracks > 0 then
		return
	end
	local animator = entry.animator
	if not animator then
		return
	end
	entry.cachedTracks = animator:GetPlayingAnimationTracks()
	entry.lastTrackRefresh = now
end

function AnimationCuller._applyAnimState(self: typeof(AnimationCuller.new()), entry: AnimEntry, speed: number, shouldPause: boolean)
	if entry.wasPaused == shouldPause and entry.speedMultiplier == speed then
		return
	end

	if not entry.animator then
		return
	end

	self:_refreshTracks(entry)
	local tracks = entry.cachedTracks

	if shouldPause and not entry.wasPaused then
		for _, track in tracks do
			track:AdjustSpeed(0)
		end
	elseif not shouldPause and entry.wasPaused then
		for _, track in tracks do
			track:AdjustSpeed(speed)
		end
	elseif not shouldPause and speed ~= entry.speedMultiplier then
		for _, track in tracks do
			track:AdjustSpeed(speed)
		end
	end

	entry.wasPaused = shouldPause
	entry.speedMultiplier = speed
end

function AnimationCuller._getPosition(_self: typeof(AnimationCuller.new()), model: Model): Vector3?
	local primary = model.PrimaryPart
	if primary then
		return primary.Position
	end
	local rootPart = model:FindFirstChild("HumanoidRootPart")
	if rootPart and rootPart:IsA("BasePart") then
		return (rootPart :: BasePart).Position
	end
	return nil
end

function AnimationCuller.start(self: typeof(AnimationCuller.new()))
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
			if entry.model.Parent then
				local pos = self:_getPosition(entry.model)
				if pos then
					local delta = camPos - pos
					local distSq = delta.X * delta.X + delta.Y * delta.Y + delta.Z * delta.Z
					local cfg = self._config

					if distSq > cfg.pauseDistance * cfg.pauseDistance then
						self:_applyAnimState(entry, 0, true)
					elseif distSq > cfg.halfRateDistance * cfg.halfRateDistance then
						self:_applyAnimState(entry, 0.5, false)
					else
						self:_applyAnimState(entry, 1, false)
					end
				end
			end
		end

		self._batchIndex = if batchEnd >= count then 1 else batchEnd + 1
	end)
end

function AnimationCuller.destroy(self: typeof(AnimationCuller.new()))
	if self._connection then
		self._connection:Disconnect()
		self._connection = nil
	end
	for _, conn in self._tagConnections do
		conn:Disconnect()
	end
	table.clear(self._tagConnections)
	for _, entry in self._entries do
		self:_applyAnimState(entry, 1, false)
	end
	table.clear(self._entries)
end

return AnimationCuller
