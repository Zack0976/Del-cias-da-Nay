--!strict
--[[
	FrustumCuller — View Frustum Culling
	Técnica usada em: todo motor 3D (Unreal, Unity, id Tech, RAGE)
	Só processa/renderiza objetos dentro do campo de visão da câmera.
	Roblox já faz frustum culling básico no renderer, mas NÃO desativa
	scripts/efeitos de objetos fora de tela. Este módulo desativa lógica
	pesada (partículas, sons, animações) em objetos fora do frustum.
]]

local CollectionService = game:GetService("CollectionService")
local RunService = game:GetService("RunService")
local Workspace = game:GetService("Workspace")

local FrustumCuller = {}
FrustumCuller.__index = FrustumCuller

local TAG = "FrustumManaged"

type FrustumEntry = {
	instance: BasePart | Model,
	wasVisible: boolean,
	effectInstances: { Instance },
}

type FrustumConfig = {
	updateInterval: number,
	batchSize: number,
	marginDegrees: number,
}

function FrustumCuller.new(config: FrustumConfig?)
	local cfg = config or {
		updateInterval = 3,
		batchSize = 50,
		marginDegrees = 15,
	}

	local self = setmetatable({
		_config = cfg,
		_entries = {} :: { FrustumEntry },
		_frameCounter = 0,
		_batchIndex = 1,
		_connection = nil :: RBXScriptConnection?,
		_tagConnections = {} :: { RBXScriptConnection },
		_cosMargin = math.cos(math.rad(45 + cfg.marginDegrees)),
	}, FrustumCuller)

	return self
end

function FrustumCuller._collectEffects(_self: typeof(FrustumCuller.new()), inst: Instance): { Instance }
	local effects = {}
	for _, desc in inst:GetDescendants() do
		if desc:IsA("ParticleEmitter") or desc:IsA("Fire") or desc:IsA("Smoke")
			or desc:IsA("Sparkles") or desc:IsA("Sound") or desc:IsA("Beam")
			or desc:IsA("Trail") then
			table.insert(effects, desc)
		end
	end
	return effects
end

function FrustumCuller._getPosition(_self: typeof(FrustumCuller.new()), inst: Instance): Vector3?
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

function FrustumCuller._isInFrustum(self: typeof(FrustumCuller.new()), camCF: CFrame, objPos: Vector3): boolean
	local delta = objPos - camCF.Position
	local distSq = delta.X * delta.X + delta.Y * delta.Y + delta.Z * delta.Z
	if distSq < 1 then
		return true
	end
	local forward = camCF.LookVector
	local dot = forward:Dot(delta) / math.sqrt(distSq)
	return dot >= self._cosMargin
end

function FrustumCuller._setVisible(_self: typeof(FrustumCuller.new()), entry: FrustumEntry, visible: boolean)
	if entry.wasVisible == visible then
		return
	end
	entry.wasVisible = visible

	for _, effect in entry.effectInstances do
		if effect:IsA("Sound") then
			if visible then
				if not (effect :: Sound).Playing and (effect :: Sound).TimePosition > 0 then
					(effect :: Sound):Resume()
				end
			else
				if (effect :: Sound).Playing then
					(effect :: Sound):Pause()
				end
			end
		else
			(effect :: any).Enabled = visible
		end
	end
end

function FrustumCuller._register(self: typeof(FrustumCuller.new()), inst: Instance)
	if not (inst:IsA("BasePart") or inst:IsA("Model")) then
		return
	end
	local entry: FrustumEntry = {
		instance = inst :: BasePart | Model,
		wasVisible = true,
		effectInstances = self:_collectEffects(inst),
	}
	table.insert(self._entries, entry)
end

function FrustumCuller._unregister(self: typeof(FrustumCuller.new()), inst: Instance)
	for i = #self._entries, 1, -1 do
		if self._entries[i].instance == inst then
			local entry = self._entries[i]
			self:_setVisible(entry, true)
			table.remove(self._entries, i)
			break
		end
	end
end

function FrustumCuller.start(self: typeof(FrustumCuller.new()))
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
		local camCF = camera.CFrame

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
					local visible = self:_isInFrustum(camCF, pos)
					self:_setVisible(entry, visible)
				end
			end
		end

		self._batchIndex = if batchEnd >= count then 1 else batchEnd + 1
	end)
end

function FrustumCuller.destroy(self: typeof(FrustumCuller.new()))
	if self._connection then
		self._connection:Disconnect()
		self._connection = nil
	end
	for _, conn in self._tagConnections do
		conn:Disconnect()
	end
	table.clear(self._tagConnections)
	for _, entry in self._entries do
		self:_setVisible(entry, true)
	end
	table.clear(self._entries)
end

return FrustumCuller
