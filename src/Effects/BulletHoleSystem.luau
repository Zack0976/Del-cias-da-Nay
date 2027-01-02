--!strict
-- BulletHoleSystem: cria buracos REAIS nas superfícies usando CSG (SubtractAsync).
-- Deforma a parede de verdade em vez de só colocar um decal preto.
-- Colocar como ModuleScript em ShaderSystem/Effects/BulletHoleSystem

local Players = game:GetService("Players")
local Debris = game:GetService("Debris")

local BulletHoleSystem = {}
BulletHoleSystem.__index = BulletHoleSystem

local MAX_HOLES = 30
local HOLE_LIFETIME = 60
local HOLE_RADIUS = 0.3
local CRATER_DEPTH = 0.15

export type BulletHoleInstance = typeof(setmetatable({} :: {
	_enabled: boolean,
	_holeCount: number,
	_maxHoles: number,
	_holeRadius: number,
	_craterDepth: number,
	_holeLifetime: number,
	_activeHoles: { BasePart },
	_useCSG: boolean,
}, { __index = BulletHoleSystem }))

function BulletHoleSystem.new(): BulletHoleInstance
	local self = setmetatable({
		_enabled = true,
		_holeCount = 0,
		_maxHoles = MAX_HOLES,
		_holeRadius = HOLE_RADIUS,
		_craterDepth = CRATER_DEPTH,
		_holeLifetime = HOLE_LIFETIME,
		_activeHoles = {} :: { BasePart },
		_useCSG = true,
	}, BulletHoleSystem)

	return self
end

function BulletHoleSystem.createHole(
	self: BulletHoleInstance,
	hitPosition: Vector3,
	hitNormal: Vector3,
	hitPart: BasePart
)
	if not self._enabled then return end
	if not hitPart or not hitPart.Parent then return end

	-- Não deforma personagens, armas ou UI
	local player = Players.LocalPlayer
	if player and player.Character then
		if hitPart:IsDescendantOf(player.Character) then return end
	end

	-- Não deforma parts muito pequenas ou locked
	if hitPart.Size.Magnitude < 1 then return end

	-- Limpa buracos antigos se atingir o limite
	if self._holeCount >= self._maxHoles then
		self:_removeOldestHole()
	end

	if self._useCSG then
		self:_createCSGHole(hitPosition, hitNormal, hitPart)
	else
		self:_createDecalHole(hitPosition, hitNormal, hitPart)
	end
end

function BulletHoleSystem._createCSGHole(
	self: BulletHoleInstance,
	hitPosition: Vector3,
	hitNormal: Vector3,
	hitPart: BasePart
)
	-- Cria a esfera que vai "cortar" a superfície
	local cutter = Instance.new("Part")
	cutter.Shape = Enum.PartType.Ball
	cutter.Size = Vector3.new(
		self._holeRadius * 2,
		self._holeRadius * 2,
		self._holeRadius * 2
	)
	cutter.CFrame = CFrame.new(hitPosition - hitNormal * self._craterDepth)
	cutter.Anchored = true
	cutter.CanCollide = false
	cutter.Parent = workspace

	-- Tenta a operação CSG em pcall (pode falhar em parts complexas)
	local success, result = pcall(function()
		return hitPart:SubtractAsync({ cutter })
	end)

	cutter:Destroy()

	if success and result then
		-- Substitui a part original pela versão com buraco
		result.Parent = hitPart.Parent
		result.CFrame = hitPart.CFrame
		result.Anchored = hitPart.Anchored
		result.Material = hitPart.Material
		result.Color = hitPart.Color
		result.CanCollide = hitPart.CanCollide
		result.Name = hitPart.Name

		-- Copia propriedades visuais
		local transparency = hitPart.Transparency
		result.Transparency = transparency

		-- Adiciona marca de queimadura no buraco (efeito visual)
		self:_addScorchMark(result, hitPosition, hitNormal)

		-- Remove a part original
		hitPart:Destroy()

		-- Rastreia para limpeza
		table.insert(self._activeHoles, result)
		self._holeCount += 1

		-- Auto-destruição após tempo
		Debris:AddItem(result, self._holeLifetime)

		-- Agenda remoção do rastreamento
		task.delay(self._holeLifetime, function()
			self:_removeHoleFromTracking(result)
		end)
	else
		-- Fallback: usa decal se CSG falhar
		self:_createDecalHole(hitPosition, hitNormal, hitPart)
	end
end

function BulletHoleSystem._addScorchMark(
	_self: BulletHoleInstance,
	part: BasePart,
	hitPosition: Vector3,
	hitNormal: Vector3
)
	-- Decal de queimadura ao redor do buraco
	local scorch = Instance.new("Part")
	scorch.Size = Vector3.new(0.4, 0.4, 0.01)
	scorch.CFrame = CFrame.lookAt(hitPosition + hitNormal * 0.01, hitPosition + hitNormal)
	scorch.Anchored = true
	scorch.CanCollide = false
	scorch.Transparency = 0.3
	scorch.Color = Color3.fromRGB(30, 25, 20)
	scorch.Material = Enum.Material.SmoothPlastic
	scorch.Parent = part

	-- Partículas de impacto (poeira)
	local emitter = Instance.new("ParticleEmitter")
	emitter.Rate = 0
	emitter.Color = ColorSequence.new(Color3.fromRGB(150, 140, 120))
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.1),
		NumberSequenceKeypoint.new(1, 0.4),
	})
	emitter.Lifetime = NumberRange.new(0.3, 0.8)
	emitter.Speed = NumberRange.new(2, 5)
	emitter.SpreadAngle = Vector2.new(30, 30)
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.2),
		NumberSequenceKeypoint.new(1, 1),
	})
	emitter.Parent = scorch

	-- Burst de partículas (uma vez)
	emitter:Emit(8)

	Debris:AddItem(scorch, 0.5)
end

function BulletHoleSystem._createDecalHole(
	self: BulletHoleInstance,
	hitPosition: Vector3,
	hitNormal: Vector3,
	hitPart: BasePart
)
	-- Fallback: decal escuro que simula profundidade
	local hole = Instance.new("Part")
	hole.Size = Vector3.new(self._holeRadius * 1.5, self._holeRadius * 1.5, 0.02)
	hole.CFrame = CFrame.lookAt(hitPosition + hitNormal * 0.005, hitPosition + hitNormal)
	hole.Anchored = true
	hole.CanCollide = false
	hole.Color = Color3.fromRGB(15, 12, 10)
	hole.Material = Enum.Material.SmoothPlastic
	hole.Transparency = 0.1
	hole.Parent = hitPart

	-- Borda de queimadura (anel ao redor)
	local ring = Instance.new("Part")
	ring.Size = Vector3.new(self._holeRadius * 2.5, self._holeRadius * 2.5, 0.01)
	ring.CFrame = hole.CFrame
	ring.Anchored = true
	ring.CanCollide = false
	ring.Color = Color3.fromRGB(50, 40, 30)
	ring.Material = Enum.Material.SmoothPlastic
	ring.Transparency = 0.5
	ring.Parent = hitPart

	table.insert(self._activeHoles, hole)
	self._holeCount += 1

	Debris:AddItem(hole, self._holeLifetime)
	Debris:AddItem(ring, self._holeLifetime)

	task.delay(self._holeLifetime, function()
		self:_removeHoleFromTracking(hole)
	end)
end

function BulletHoleSystem._removeOldestHole(self: BulletHoleInstance)
	if #self._activeHoles == 0 then return end

	local oldest = table.remove(self._activeHoles, 1)
	if oldest and oldest.Parent then
		oldest:Destroy()
	end
	self._holeCount = math.max(0, self._holeCount - 1)
end

function BulletHoleSystem._removeHoleFromTracking(self: BulletHoleInstance, hole: BasePart)
	for i, h in self._activeHoles do
		if h == hole then
			table.remove(self._activeHoles, i)
			self._holeCount = math.max(0, self._holeCount - 1)
			break
		end
	end
end

function BulletHoleSystem.onQualityChanged(self: BulletHoleInstance, tier: string)
	if tier == "Potato" then
		self._useCSG = false
		self._maxHoles = 10
		self._holeRadius = 0.2
	elseif tier == "Low" then
		self._useCSG = false
		self._maxHoles = 15
		self._holeRadius = 0.25
	elseif tier == "Medium" then
		self._useCSG = true
		self._maxHoles = 25
		self._holeRadius = 0.3
	else
		self._useCSG = true
		self._maxHoles = 40
		self._holeRadius = 0.35
	end
end

function BulletHoleSystem.getDebugInfo(self: BulletHoleInstance): string
	return string.format(
		"Holes:%d/%d CSG:%s",
		self._holeCount,
		self._maxHoles,
		if self._useCSG then "ON" else "OFF"
	)
end

function BulletHoleSystem.destroy(self: BulletHoleInstance)
	for _, hole in self._activeHoles do
		if hole and hole.Parent then
			hole:Destroy()
		end
	end
	table.clear(self._activeHoles)
	self._holeCount = 0
end

return BulletHoleSystem
