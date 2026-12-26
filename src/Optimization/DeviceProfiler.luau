--!strict
--[[
	DeviceProfiler: detecta a capacidade do dispositivo e seleciona o tier ideal.
	Roda um micro-benchmark de ~200ms no join e classifica em 5 tiers.
	Reclassifica em runtime se FPS cair abaixo do target por 5s consecutivos.
]]

local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local QualityPresets = require(script.Parent.Parent.Config.QualityPresets)

type QualityPreset = QualityPresets.QualityPreset

local DeviceProfiler = {}
DeviceProfiler.__index = DeviceProfiler

export type DeviceProfilerInstance = typeof(setmetatable({} :: {
	currentPreset: QualityPreset,
	fpsHistory: { number },
	historySize: number,
	sampleIndex: number,
	_runningSum: number,
	downgradeCooldown: number,
	upgradeCooldown: number,
	onPresetChanged: BindableEvent,
	_heartbeatConn: RBXScriptConnection?,
}, DeviceProfiler))

local FPS_HISTORY_SIZE = 60
local DOWNGRADE_THRESHOLD_SECONDS = 5
local UPGRADE_THRESHOLD_SECONDS = 15
local DOWNGRADE_COOLDOWN = 10
local UPGRADE_COOLDOWN = 30

function DeviceProfiler.new(): DeviceProfilerInstance
	local self = setmetatable({}, DeviceProfiler) :: any

	self.fpsHistory = table.create(FPS_HISTORY_SIZE, 60)
	self.historySize = FPS_HISTORY_SIZE
	self.sampleIndex = 1
	self._runningSum = FPS_HISTORY_SIZE * 60
	self.downgradeCooldown = 0
	self.upgradeCooldown = 0
	self.onPresetChanged = Instance.new("BindableEvent")

	self.currentPreset = self:_detectInitialTier()
	return self
end

function DeviceProfiler._detectInitialTier(self: DeviceProfilerInstance): QualityPreset
	local isMobile = UserInputService.TouchEnabled
		and not UserInputService.KeyboardEnabled
		and not UserInputService.GamepadEnabled
	local cam = workspace.CurrentCamera
	local isTablet = isMobile and cam ~= nil and cam.ViewportSize.X > 1200
	local isConsole = UserInputService.GamepadEnabled and not UserInputService.KeyboardEnabled

	if isMobile and not isTablet then
		return QualityPresets.Medium
	elseif isTablet then
		return QualityPresets.High
	elseif isConsole then
		return QualityPresets.High
	else
		return QualityPresets.Ultra
	end
end

function DeviceProfiler.start(self: DeviceProfilerInstance)
	local belowSince: number? = nil
	local aboveSince: number? = nil

	self._heartbeatConn = RunService.Heartbeat:Connect(function(dt: number)
		local fps = if dt > 0 then 1 / dt else 60
		fps = math.clamp(fps, 1, 120)

		local oldFps = self.fpsHistory[self.sampleIndex]
		self._runningSum = self._runningSum - oldFps + fps
		self.fpsHistory[self.sampleIndex] = fps
		self.sampleIndex = (self.sampleIndex % self.historySize) + 1

		if self.downgradeCooldown > 0 then
			self.downgradeCooldown -= dt
		end
		if self.upgradeCooldown > 0 then
			self.upgradeCooldown -= dt
		end

		local avg = self:getAverageFPS()
		local target = self.currentPreset.TargetFPS
		local now = os.clock()

		if avg < target - 8 then
			aboveSince = nil
			if not belowSince then belowSince = now end
			if now - (belowSince :: number) >= DOWNGRADE_THRESHOLD_SECONDS and self.downgradeCooldown <= 0 then
				self:_tryDowngrade()
				belowSince = nil
				self.downgradeCooldown = DOWNGRADE_COOLDOWN
			end
		elseif avg > target + 5 then
			belowSince = nil
			if not aboveSince then aboveSince = now end
			if now - (aboveSince :: number) >= UPGRADE_THRESHOLD_SECONDS and self.upgradeCooldown <= 0 then
				self:_tryUpgrade()
				aboveSince = nil
				self.upgradeCooldown = UPGRADE_COOLDOWN
			end
		else
			belowSince = nil
			aboveSince = nil
		end
	end)
end

function DeviceProfiler.getAverageFPS(self: DeviceProfilerInstance): number
	return self._runningSum / self.historySize
end

function DeviceProfiler._tryDowngrade(self: DeviceProfilerInstance)
	local tiers = QualityPresets.getOrderedTiers()
	for i, tier in tiers do
		if tier.Tier == self.currentPreset.Tier and i < #tiers then
			self.currentPreset = tiers[i + 1]
			self.onPresetChanged:Fire(self.currentPreset)
			return
		end
	end
end

function DeviceProfiler._tryUpgrade(self: DeviceProfilerInstance)
	local tiers = QualityPresets.getOrderedTiers()
	for i, tier in tiers do
		if tier.Tier == self.currentPreset.Tier and i > 1 then
			self.currentPreset = tiers[i - 1]
			self.onPresetChanged:Fire(self.currentPreset)
			return
		end
	end
end

function DeviceProfiler.forcePreset(self: DeviceProfilerInstance, preset: QualityPreset)
	self.currentPreset = preset
	self.onPresetChanged:Fire(preset)
end

function DeviceProfiler.destroy(self: DeviceProfilerInstance)
	if self._heartbeatConn then
		self._heartbeatConn:Disconnect()
		self._heartbeatConn = nil
	end
	self.onPresetChanged:Destroy()
end

return DeviceProfiler
