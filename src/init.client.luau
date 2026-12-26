--!strict
--[[
	Ponto de entrada do sistema de shaders Delícias da Nay.
	Coloque esta pasta em StarterPlayerScripts.

	Uso:
		O sistema inicializa automaticamente no join do jogador.
		Para controle manual via outros scripts:

		local ShaderSystem = require(path.to.this.module)
		ShaderSystem:setWeather("AcidRain")
		ShaderSystem:setTime(18)       -- pôr do sol
		ShaderSystem:pauseTime(true)   -- congela horário
		ShaderSystem:setAutoWeather(false) -- desliga clima automático

		-- Debug (F8 para toggle)
		print(ShaderSystem:getDebugInfo())
]]

local ShaderOrchestrator = require(script.Core.ShaderOrchestrator)
local DebugHUD = require(script.Core.DebugHUD)

local system = ShaderOrchestrator.new()
system:initialize()

local hud = DebugHUD.new(function()
	return system:getDebugInfo()
end)
hud:start()

return system
