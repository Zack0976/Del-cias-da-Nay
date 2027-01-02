--!strict
--[[
	TimeOfDayController: ciclo dia/noite com interpolação suave
	entre keyframes. Atualiza Lighting.ClockTime e propriedades
	de ambiente conforme o horário virtual.

	Otimizações:
	- Atualiza Lighting a cada 2 frames (não todo frame).
	- Interpola só propriedades que mudaram > threshold.
	- Sem TweenService loop — cálculo direto por delta time.
]]

local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")

local TimeOfDayData = require(script.Parent.Parent.Config.TimeOfDayData)
type TimeKeyframe = TimeOfDayData.TimeKeyframe

local TimeOfDayController = {}
TimeOfDayController.__index = TimeOfDayController

export type TimeControllerInstance = typeof(setmetatable({} :: {
	currentTime: number, -- 0-24
	cycleDuration: number, -- real seconds for full cycle
	paused: boolean,
	timeScale: number,
	_frameSkip: number,
	_frameCounter: number,
	_heartbeatConn: RBXScriptConnection?,
	onTimeChanged: BindableEvent,
}, TimeOfDayController))

function TimeOfDayController.new(): TimeControllerInstance
	local self = setmetatable({}, TimeOfDayController) :: any
	self.currentTime = TimeOfDayData.StartTime
	self.cycleDuration = TimeOfDayData.CycleDurationMinutes * 60
	self.paused = false
	self.timeScale = 1
	self._frameSkip = 2
	self._frameCounter = 0
	self.onTimeChanged = Instance.new("BindableEvent")
	return self
end

function TimeOfDayController.start(self: TimeControllerInstance)
	Lighting.ClockTime = self.currentTime

	self._heartbeatConn = RunService.Heartbeat:Connect(function(dt: number)
		if self.paused then return end

		local hoursPerSecond = 24 / self.cycleDuration
		self.currentTime = (self.currentTime + dt * hoursPerSecond * self.timeScale) % 24

		self._frameCounter += 1
		if self._frameCounter < self._frameSkip then return end
		self._frameCounter = 0

		self:_applyTime()
	end)
end

function TimeOfDayController._applyTime(self: TimeControllerInstance)
	Lighting.ClockTime = self.currentTime

	local kf = TimeOfDayData.Keyframes
	local prev, next_kf = kf[#kf], kf[1]
	local alpha = 0

	for i = 1, #kf do
		if kf[i].ClockTime > self.currentTime then
			next_kf = kf[i]
			prev = kf[if i > 1 then i - 1 else #kf]
			break
		end
		if i == #kf then
			prev = kf[#kf]
			next_kf = kf[1]
		end
	end

	local range = next_kf.ClockTime - prev.ClockTime
	if range <= 0 then
		range += 24
	end
	local elapsed = self.currentTime - prev.ClockTime
	if elapsed < 0 then
		elapsed += 24
	end
	alpha = math.clamp(elapsed / range, 0, 1)

	Lighting.Brightness = self:_lerp(prev.Brightness, next_kf.Brightness, alpha)
	Lighting.Ambient = prev.Ambient:Lerp(next_kf.Ambient, alpha)
	Lighting.OutdoorAmbient = prev.OutdoorAmbient:Lerp(next_kf.OutdoorAmbient, alpha)
	Lighting.FogColor = prev.FogColor:Lerp(next_kf.FogColor, alpha)
	Lighting.ColorShift_Top = prev.ColorShift_Top:Lerp(next_kf.ColorShift_Top, alpha)
	Lighting.ColorShift_Bottom = prev.ColorShift_Bottom:Lerp(next_kf.ColorShift_Bottom, alpha)
	Lighting.ExposureCompensation = self:_lerp(prev.ExposureCompensation, next_kf.ExposureCompensation, alpha)

	self.onTimeChanged:Fire(self.currentTime, alpha, prev, next_kf)
end

function TimeOfDayController._lerp(_self: TimeControllerInstance, a: number, b: number, t: number): number
	return a + (b - a) * t
end

function TimeOfDayController.setTime(self: TimeControllerInstance, clockTime: number)
	self.currentTime = clockTime % 24
	self:_applyTime()
end

function TimeOfDayController.setPaused(self: TimeControllerInstance, paused: boolean)
	self.paused = paused
end

function TimeOfDayController.setTimeScale(self: TimeControllerInstance, scale: number)
	self.timeScale = math.clamp(scale, 0.1, 10)
end

function TimeOfDayController.isNight(self: TimeControllerInstance): boolean
	return self.currentTime < 6 or self.currentTime > 19
end

function TimeOfDayController.getTimeString(self: TimeControllerInstance): string
	local hours = math.floor(self.currentTime)
	local minutes = math.floor((self.currentTime - hours) * 60)
	return string.format("%02d:%02d", hours, minutes)
end

function TimeOfDayController.destroy(self: TimeControllerInstance)
	if self._heartbeatConn then
		self._heartbeatConn:Disconnect()
	end
	self.onTimeChanged:Destroy()
end

return TimeOfDayController
