--!strict
--[[
	Ponto de entrada do sistema de shaders Delícias da Nay.
	Coloque esta pasta em StarterPlayerScripts.

	Inclui:
	- Shader/Clima/Atmosfera/Neblina/Reflexos
	- Otimização AAA (LOD, Frustum, Occlusion, Streaming)
	- HeadBob (câmera balança ao andar como soldado)
	- WeaponSway (arma balança com inércia)
	- BulletHoleSystem (buracos reais com CSG)
	- FastReload (segurar R = recarga mais rápida)
	- DebugHUD (F8 para toggle)
]]

local ShaderOrchestrator = require(script.Core.ShaderOrchestrator)
local DebugHUD = require(script.Core.DebugHUD)
local HeadBob = require(script.Camera.HeadBob)
local WeaponSway = require(script.Camera.WeaponSway)
local BulletHoleSystem = require(script.Effects.BulletHoleSystem)
local FastReload = require(script.Weapons.FastReload)

-- Sistema de shaders e clima
local system = ShaderOrchestrator.new()
system:initialize()

-- Câmera realista (balanço ao andar + inércia da arma)
local headBob = HeadBob.new()
headBob:start()

local weaponSway = WeaponSway.new()
weaponSway:start()

-- Buracos de bala reais
local bulletHoles = BulletHoleSystem.new()

-- Recarga rápida (segurar R acelera)
local fastReload = FastReload.new()
fastReload:start()

fastReload:onSpeedUpdate(function(speed: number)
	-- Acelera a animação de recarga da arma que estiver equipada
	-- Isso é atualizado a cada frame enquanto segura R
	local player = game:GetService("Players").LocalPlayer
	if not player or not player.Character then return end

	local humanoid = player.Character:FindFirstChildOfClass("Humanoid")
	if not humanoid then return end

	local animator = humanoid:FindFirstChildOfClass("Animator")
	if not animator then return end

	for _, track in animator:GetPlayingAnimationTracks() do
		if track.Name == "Reload" or track.Name == "reload"
			or string.find(string.lower(track.Name), "reload")
			or string.find(string.lower(track.Name), "recarga") then
			track:AdjustSpeed(speed)
		end
	end
end)

-- Debug HUD (F8)
local hud = DebugHUD.new(function()
	local base = system:getDebugInfo()
	local reloadInfo = fastReload:getDebugInfo()
	local holeInfo = bulletHoles:getDebugInfo()
	return base .. " | " .. reloadInfo .. " | " .. holeInfo
end)
hud:start()

-- Propaga mudanças de qualidade para todos os subsistemas
local profiler = system.profiler
if profiler and profiler.onPresetChanged then
	profiler.onPresetChanged.Event:Connect(function(newPreset)
		headBob:onQualityChanged(newPreset.Tier)
		weaponSway:onQualityChanged(newPreset.Tier)
		bulletHoles:onQualityChanged(newPreset.Tier)
	end)
end

-- Exporta para outros scripts usarem
local api = {
	system = system,
	headBob = headBob,
	weaponSway = weaponSway,
	bulletHoles = bulletHoles,
	fastReload = fastReload,
}

return api
