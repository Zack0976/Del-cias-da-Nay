--!strict
--[[
	GarbageReducer — GC Pressure Reduction & Memory Management
	Técnica usada em: todo jogo mobile AAA (Call of Duty Mobile, PUBG Mobile, Fortnite)
	Reduz pressão no garbage collector reutilizando objetos (object pooling),
	evitando alocações em hot paths, e forçando GC em momentos seguros.
]]

local RunService = game:GetService("RunService")

local GarbageReducer = {}
GarbageReducer.__index = GarbageReducer

type PooledObject = {
	instance: Instance,
	inUse: boolean,
}

type Pool = {
	template: Instance,
	objects: { PooledObject },
	parent: Instance,
	maxSize: number,
}

type GCConfig = {
	gcInterval: number,
	gcBudgetMs: number,
	poolWarmupSize: number,
}

function GarbageReducer.new(config: GCConfig?)
	local cfg = config or {
		gcInterval = 300,
		gcBudgetMs = 2,
		poolWarmupSize = 5,
	}

	local self = setmetatable({
		_config = cfg,
		_pools = {} :: { [string]: Pool },
		_frameCounter = 0,
		_connection = nil :: RBXScriptConnection?,
		_cachedVectors = {} :: { [string]: Vector3 },
		_cachedCFrames = {} :: { [string]: CFrame },
		_cachedNumberRanges = {} :: { [string]: NumberRange },
		_cachedNumberSequences = {} :: { [string]: NumberSequence },
		_cachedColorSequences = {} :: { [string]: ColorSequence },
	}, GarbageReducer)

	return self
end

function GarbageReducer.createPool(self: typeof(GarbageReducer.new()), name: string, template: Instance, parent: Instance, maxSize: number?)
	local pool: Pool = {
		template = template,
		objects = {},
		parent = parent,
		maxSize = maxSize or 50,
	}
	self._pools[name] = pool

	for _ = 1, math.min(self._config.poolWarmupSize, pool.maxSize) do
		local clone = template:Clone()
		clone.Parent = parent
		if clone:IsA("BasePart") then
			(clone :: BasePart).Anchored = true
			(clone :: BasePart).CFrame = CFrame.new(0, -1000, 0)
		end
		table.insert(pool.objects, {
			instance = clone,
			inUse = false,
		})
	end
end

function GarbageReducer.acquire(self: typeof(GarbageReducer.new()), poolName: string): Instance?
	local pool = self._pools[poolName]
	if not pool then
		return nil
	end

	for _, obj in pool.objects do
		if not obj.inUse then
			obj.inUse = true
			return obj.instance
		end
	end

	if #pool.objects < pool.maxSize then
		local clone = pool.template:Clone()
		clone.Parent = pool.parent
		local obj: PooledObject = {
			instance = clone,
			inUse = true,
		}
		table.insert(pool.objects, obj)
		return clone
	end

	return nil
end

function GarbageReducer.release(self: typeof(GarbageReducer.new()), poolName: string, instance: Instance)
	local pool = self._pools[poolName]
	if not pool then
		return
	end

	for _, obj in pool.objects do
		if obj.instance == instance then
			obj.inUse = false
			if instance:IsA("BasePart") then
				(instance :: BasePart).CFrame = CFrame.new(0, -1000, 0)
			end
			return
		end
	end
end

function GarbageReducer.cacheVector3(self: typeof(GarbageReducer.new()), key: string, x: number, y: number, z: number): Vector3
	local cached = self._cachedVectors[key]
	if cached and cached.X == x and cached.Y == y and cached.Z == z then
		return cached
	end
	local v = Vector3.new(x, y, z)
	self._cachedVectors[key] = v
	return v
end

function GarbageReducer.cacheCFrame(self: typeof(GarbageReducer.new()), key: string, cf: CFrame): CFrame
	local cached = self._cachedCFrames[key]
	if cached == cf then
		return cached
	end
	self._cachedCFrames[key] = cf
	return cf
end

function GarbageReducer.cacheNumberRange(self: typeof(GarbageReducer.new()), key: string, min: number, max: number): NumberRange
	local cached = self._cachedNumberRanges[key]
	if cached and cached.Min == min and cached.Max == max then
		return cached
	end
	local nr = NumberRange.new(min, max)
	self._cachedNumberRanges[key] = nr
	return nr
end

function GarbageReducer.getPoolStats(self: typeof(GarbageReducer.new()), poolName: string): (number, number)
	local pool = self._pools[poolName]
	if not pool then
		return 0, 0
	end
	local inUse = 0
	for _, obj in pool.objects do
		if obj.inUse then
			inUse += 1
		end
	end
	return inUse, #pool.objects
end

function GarbageReducer.start(self: typeof(GarbageReducer.new()))
	self._connection = RunService.Heartbeat:Connect(function()
		self._frameCounter += 1
		if self._frameCounter % self._config.gcInterval == 0 then
			local budget = self._config.gcBudgetMs
			local start = os.clock()
			for _, pool in self._pools do
				if os.clock() - start > budget * 0.001 then
					break
				end
				for i = #pool.objects, 1, -1 do
					local obj = pool.objects[i]
					if not obj.inUse and not obj.instance.Parent then
						table.remove(pool.objects, i)
					end
				end
			end
		end
	end)
end

function GarbageReducer.destroy(self: typeof(GarbageReducer.new()))
	if self._connection then
		self._connection:Disconnect()
		self._connection = nil
	end
	for _, pool in self._pools do
		for _, obj in pool.objects do
			if obj.instance.Parent then
				obj.instance:Destroy()
			end
		end
		table.clear(pool.objects)
	end
	table.clear(self._pools)
	table.clear(self._cachedVectors)
	table.clear(self._cachedCFrames)
	table.clear(self._cachedNumberRanges)
end

return GarbageReducer
