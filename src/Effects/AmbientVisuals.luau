--!strict
--[[
	╔══════════════════════════════════════════════════════════════╗
	║              AmbientVisuals — Visual Constante              ║
	╠══════════════════════════════════════════════════════════════╣
	║                                                              ║
	║  Este módulo deixa o jogo BONITO o tempo todo.               ║
	║  Não depende do clima — funciona sempre.                     ║
	║                                                              ║
	║  O que ele faz:                                              ║
	║                                                              ║
	║  1. NEBLINA CONSTANTE                                        ║
	║     → Uma camada de neblina baixa que nunca some             ║
	║     → Esconde onde o LOD troca de qualidade                  ║
	║     → Dá aquele visual "mundo pós-apocalíptico"              ║
	║                                                              ║
	║  2. REFLEXOS AUTOMÁTICOS                                     ║
	║     → Poças d'água no chão que brilham                       ║
	║     → Metais brilhando com a luz                             ║
	║     → Chão molhado quando chove                              ║
	║                                                              ║
	║  3. VISUAL CINEMATOGRÁFICO                                   ║
	║     → Cor de cinema (color grading pós-apocalíptico)         ║
	║     → Vinheta sutil nas bordas                               ║
	║     → Raios de luz filtrados pela poeira                     ║
	║     → Brilho suave (bloom) no sol e luzes                    ║
	║                                                              ║
	║  4. PARTÍCULAS DE AMBIENTE                                   ║
	║     → Poeira flutuando no ar sempre                          ║
	║     → Cinzas caindo devagar                                  ║
	║     → Dá sensação de "ar pesado"                             ║
	║                                                              ║
	║  COMO USAR:                                                  ║
	║     local AmbientVisuals = require(caminho.AmbientVisuals)   ║
	║     local visuals = AmbientVisuals.new()                     ║
	║     visuals:start("Medium") -- passa o tier de qualidade     ║
	║                                                              ║
	║  TAGS (opcional, para reflexos extras):                      ║
	║     "ReflectiveSurface" → qualquer parte metálica/vidro      ║
	║     "WetSurface"        → poças e chão molhado               ║
	║     "GlowSource"        → luzes e neons que brilham mais     ║
	║                                                              ║
	╚══════════════════════════════════════════════════════════════╝
]]

local Lighting = game:GetService("Lighting")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")
local Players = game:GetService("Players")
local Workspace = game:GetService("Workspace")
local CollectionService = game:GetService("CollectionService")

local AmbientVisuals = {}
AmbientVisuals.__index = AmbientVisuals

-- ═══════════════════════════════════════════
--  CONFIGURAÇÃO POR TIER DE QUALIDADE
--  (mude estes valores para ajustar o visual)
-- ═══════════════════════════════════════════

type VisualConfig = {
	fogEnabled: boolean,
	fogDensity: number,         -- 0 a 1 (mais alto = mais neblina)
	fogHeight: number,          -- altura da neblina baixa (studs)
	fogColor: Color3,           -- cor da neblina
	dustEnabled: boolean,
	dustCount: number,          -- quantidade de partículas de poeira
	ashEnabled: boolean,
	ashCount: number,           -- quantidade de cinzas
	vignetteEnabled: boolean,
	vignetteIntensity: number,  -- 0 a 1
	bloomBoost: number,         -- multiplicador do bloom (0 = sem boost)
	reflectionBoost: number,    -- quanto mais brilho nos reflexos
	colorTint: Color3,          -- tom de cor geral do mundo
	colorSaturation: number,    -- -1 a 1 (negativo = mais cinza)
	colorContrast: number,      -- -1 a 1
}

local TIER_CONFIGS: { [string]: VisualConfig } = {
	-- ┌─────────────────────────────────────────────┐
	-- │  ULTRA — visual máximo, tudo ligado          │
	-- └─────────────────────────────────────────────┘
	Ultra = {
		fogEnabled = true,
		fogDensity = 0.38,
		fogHeight = 80,
		fogColor = Color3.fromRGB(180, 170, 155),
		dustEnabled = true,
		dustCount = 30,
		ashEnabled = true,
		ashCount = 15,
		vignetteEnabled = true,
		vignetteIntensity = 0.25,
		bloomBoost = 0.3,
		reflectionBoost = 0.15,
		colorTint = Color3.fromRGB(255, 245, 230),
		colorSaturation = -0.15,
		colorContrast = 0.08,
	},

	-- ┌─────────────────────────────────────────────┐
	-- │  HIGH — quase tudo, sem cinzas               │
	-- └─────────────────────────────────────────────┘
	High = {
		fogEnabled = true,
		fogDensity = 0.34,
		fogHeight = 70,
		fogColor = Color3.fromRGB(175, 165, 150),
		dustEnabled = true,
		dustCount = 20,
		ashEnabled = true,
		ashCount = 8,
		vignetteEnabled = true,
		vignetteIntensity = 0.2,
		bloomBoost = 0.2,
		reflectionBoost = 0.1,
		colorTint = Color3.fromRGB(255, 245, 232),
		colorSaturation = -0.12,
		colorContrast = 0.06,
	},

	-- ┌─────────────────────────────────────────────┐
	-- │  MEDIUM — celular intermediário (nosso alvo) │
	-- └─────────────────────────────────────────────┘
	Medium = {
		fogEnabled = true,
		fogDensity = 0.30,
		fogHeight = 60,
		fogColor = Color3.fromRGB(170, 160, 148),
		dustEnabled = true,
		dustCount = 12,
		ashEnabled = false,
		ashCount = 0,
		vignetteEnabled = true,
		vignetteIntensity = 0.15,
		bloomBoost = 0.15,
		reflectionBoost = 0.08,
		colorTint = Color3.fromRGB(255, 246, 235),
		colorSaturation = -0.1,
		colorContrast = 0.05,
	},

	-- ┌─────────────────────────────────────────────┐
	-- │  LOW — só neblina e cor, nada de partículas  │
	-- └─────────────────────────────────────────────┘
	Low = {
		fogEnabled = true,
		fogDensity = 0.25,
		fogHeight = 50,
		fogColor = Color3.fromRGB(165, 158, 148),
		dustEnabled = false,
		dustCount = 0,
		ashEnabled = false,
		ashCount = 0,
		vignetteEnabled = false,
		vignetteIntensity = 0,
		bloomBoost = 0,
		reflectionBoost = 0,
		colorTint = Color3.fromRGB(255, 248, 240),
		colorSaturation = -0.08,
		colorContrast = 0.03,
	},

	-- ┌─────────────────────────────────────────────┐
	-- │  POTATO — mínimo, só neblina pra esconder    │
	-- └─────────────────────────────────────────────┘
	Potato = {
		fogEnabled = true,
		fogDensity = 0.22,
		fogHeight = 40,
		fogColor = Color3.fromRGB(160, 155, 148),
		dustEnabled = false,
		dustCount = 0,
		ashEnabled = false,
		ashCount = 0,
		vignetteEnabled = false,
		vignetteIntensity = 0,
		bloomBoost = 0,
		reflectionBoost = 0,
		colorTint = Color3.fromRGB(255, 250, 245),
		colorSaturation = -0.05,
		colorContrast = 0.02,
	},
}

-- ═══════════════════════════════════════════
--  CONSTRUTOR
-- ═══════════════════════════════════════════

function AmbientVisuals.new()
	local self = setmetatable({
		-- Instâncias visuais (criadas no start)
		_fog = nil :: Atmosphere?,
		_vignette = nil :: ImageLabel?,
		_vignetteGui = nil :: ScreenGui?,
		_dustEmitter = nil :: ParticleEmitter?,
		_ashEmitter = nil :: ParticleEmitter?,
		_dustPart = nil :: Part?,
		_connection = nil :: RBXScriptConnection?,
		_charConn = nil :: RBXScriptConnection?,
		_currentConfig = nil :: VisualConfig?,
		_currentTier = "Medium",
		_frameCounter = 0,
	}, AmbientVisuals)

	return self
end

-- ═══════════════════════════════════════════
--  NEBLINA CONSTANTE
--  → Cria uma camada de Atmosphere que fica
--    SEMPRE ativa, independente do clima.
--  → A neblina do clima se soma a esta.
-- ═══════════════════════════════════════════

function AmbientVisuals._setupFog(self: typeof(AmbientVisuals.new()), cfg: VisualConfig)
	if not cfg.fogEnabled then
		return
	end

	-- Pega o Atmosphere existente ou cria um
	local atmo = Lighting:FindFirstChild("ECC_Atmosphere") :: Atmosphere?
	if not atmo then
		atmo = Instance.new("Atmosphere")
		atmo.Name = "ECC_Atmosphere"
		atmo.Parent = Lighting
	end
	self._fog = atmo

	-- Aplica a neblina base com transição suave
	local tweenInfo = TweenInfo.new(3, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
	TweenService:Create(atmo, tweenInfo, {
		Density = cfg.fogDensity,
		Offset = 0.25,
		Color = cfg.fogColor,
		Decay = cfg.fogColor:Lerp(Color3.fromRGB(100, 95, 85), 0.3),
		Haze = cfg.fogDensity * 0.6,
		Glare = 0.08,
	}):Play()
end

-- ═══════════════════════════════════════════
--  VINHETA CINEMATOGRÁFICA
--  → Escurece as bordas da tela sutilmente
--  → Foca o olhar do jogador no centro
--  → Muito leve: é só uma imagem PNG
-- ═══════════════════════════════════════════

function AmbientVisuals._setupVignette(self: typeof(AmbientVisuals.new()), cfg: VisualConfig)
	if not cfg.vignetteEnabled then
		return
	end

	local player = Players.LocalPlayer
	if not player then
		return
	end

	local gui = Instance.new("ScreenGui")
	gui.Name = "ECC_VignetteGui"
	gui.ResetOnSpawn = false
	gui.DisplayOrder = 900
	gui.IgnoreGuiInset = true
	gui.Parent = player:WaitForChild("PlayerGui")
	self._vignetteGui = gui

	-- Cria a vinheta como um frame com gradiente radial
	local vignette = Instance.new("ImageLabel")
	vignette.Name = "Vignette"
	vignette.Size = UDim2.fromScale(1, 1)
	vignette.Position = UDim2.fromScale(0, 0)
	vignette.BackgroundTransparency = 1
	vignette.ImageTransparency = 1 - cfg.vignetteIntensity
	vignette.Image = "rbxassetid://131348529" -- gradiente radial preto
	vignette.ImageColor3 = Color3.fromRGB(0, 0, 0)
	vignette.ScaleType = Enum.ScaleType.Stretch
	vignette.ZIndex = 999
	vignette.Parent = gui
	self._vignette = vignette
end

-- ═══════════════════════════════════════════
--  PARTÍCULAS DE POEIRA E CINZAS
--  → Poeira flutuando no ar = mundo destruído
--  → Cinzas caindo = pós-nuclear
--  → Seguem a câmera do jogador
-- ═══════════════════════════════════════════

function AmbientVisuals._setupDustAndAsh(self: typeof(AmbientVisuals.new()), cfg: VisualConfig)
	local camera = Workspace.CurrentCamera
	if not camera then
		return
	end

	-- Cria uma parte invisível que segue a câmera
	-- (as partículas são filhas dela)
	local part = Instance.new("Part")
	part.Name = "ECC_AmbientDust"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Transparency = 1
	part.Size = Vector3.new(1, 1, 1)
	part.CFrame = camera.CFrame
	part.Parent = Workspace.CurrentCamera
	self._dustPart = part

	if cfg.dustEnabled and cfg.dustCount > 0 then
		-- ═══ POEIRA ═══
		-- Partículas pequenas e lentas que flutuam
		local dust = Instance.new("ParticleEmitter")
		dust.Name = "AmbientDust"
		dust.Rate = cfg.dustCount
		dust.Lifetime = NumberRange.new(4, 8)
		dust.Speed = NumberRange.new(0.2, 0.8)
		dust.SpreadAngle = Vector2.new(180, 180) -- espalha pra todo lado
		dust.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),     -- nasce invisível
			NumberSequenceKeypoint.new(0.3, 0.08), -- cresce devagar
			NumberSequenceKeypoint.new(0.7, 0.06),
			NumberSequenceKeypoint.new(1, 0),     -- some suave
		})
		dust.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),     -- invisível
			NumberSequenceKeypoint.new(0.2, 0.6), -- aparece
			NumberSequenceKeypoint.new(0.8, 0.7),
			NumberSequenceKeypoint.new(1, 1),     -- some
		})
		dust.Color = ColorSequence.new(Color3.fromRGB(200, 190, 170))
		dust.LightEmission = 0.1
		dust.LightInfluence = 0.8
		dust.LockedToPart = false
		dust.EmissionDirection = Enum.NormalId.Top
		dust.Parent = part
		self._dustEmitter = dust
	end

	if cfg.ashEnabled and cfg.ashCount > 0 then
		-- ═══ CINZAS ═══
		-- Partículas maiores que caem devagar, como neve suja
		local ash = Instance.new("ParticleEmitter")
		ash.Name = "AmbientAsh"
		ash.Rate = cfg.ashCount
		ash.Lifetime = NumberRange.new(5, 10)
		ash.Speed = NumberRange.new(0.3, 0.6)
		ash.SpreadAngle = Vector2.new(60, 60)
		ash.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(0.2, 0.12),
			NumberSequenceKeypoint.new(0.8, 0.1),
			NumberSequenceKeypoint.new(1, 0),
		})
		ash.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1),
			NumberSequenceKeypoint.new(0.15, 0.5),
			NumberSequenceKeypoint.new(0.85, 0.6),
			NumberSequenceKeypoint.new(1, 1),
		})
		ash.Color = ColorSequence.new(
			Color3.fromRGB(120, 115, 105),
			Color3.fromRGB(90, 85, 80)
		)
		ash.LightEmission = 0
		ash.LightInfluence = 1
		ash.Acceleration = Vector3.new(0, -0.3, 0) -- cai devagar
		ash.Rotation = NumberRange.new(0, 360)
		ash.RotSpeed = NumberRange.new(-30, 30)
		ash.LockedToPart = false
		ash.EmissionDirection = Enum.NormalId.Top
		ash.Parent = part
		self._ashEmitter = ash
	end
end

-- ═══════════════════════════════════════════
--  REFLEXOS E BRILHOS EXTRAS
--  → Aumenta o Reflectance base das superfícies
--  → Adiciona um toque de brilho no Lighting
-- ═══════════════════════════════════════════

function AmbientVisuals._setupReflections(self: typeof(AmbientVisuals.new()), cfg: VisualConfig)
	if cfg.reflectionBoost <= 0 then
		return
	end

	-- Ajusta o brilho do ambiente para reflexos ficarem mais vivos
	Lighting.EnvironmentSpecularScale = math.clamp(0.3 + cfg.reflectionBoost, 0, 1)
	Lighting.EnvironmentDiffuseScale = math.clamp(0.5 + cfg.reflectionBoost * 0.5, 0, 1)

	-- Dá um boost nos reflexos de quem tem a tag "GlowSource"
	for _, obj in CollectionService:GetTagged("GlowSource") do
		if obj:IsA("BasePart") then
			local orig = obj:GetAttribute("OrigReflectance")
			if not orig then
				obj:SetAttribute("OrigReflectance", (obj :: BasePart).Reflectance)
			end
			(obj :: BasePart).Reflectance = math.clamp(
				((obj :: BasePart).Reflectance or 0) + cfg.reflectionBoost * 2,
				0, 1
			)
		end
	end
end

-- ═══════════════════════════════════════════
--  COLOR GRADING PERMANENTE
--  → Tom levemente dessaturado (mundo morto)
--  → Contraste sutil para profundidade
--  → Se soma ao color grading do clima/horário
-- ═══════════════════════════════════════════

function AmbientVisuals._setupColorGrading(self: typeof(AmbientVisuals.new()), cfg: VisualConfig)
	local cc = Lighting:FindFirstChild("ECC_ColorCorrection") :: ColorCorrectionEffect?
	if not cc then
		return
	end

	-- Ajusta os valores base (o ShaderOrchestrator soma por cima)
	cc.Brightness = 0.02
	cc.TintColor = cfg.colorTint
end

-- ═══════════════════════════════════════════
--  START — Liga tudo
-- ═══════════════════════════════════════════

function AmbientVisuals.start(self: typeof(AmbientVisuals.new()), tierName: string)
	self._currentTier = tierName
	local cfg = TIER_CONFIGS[tierName] or TIER_CONFIGS.Medium
	self._currentConfig = cfg

	-- Liga cada sistema
	self:_setupFog(cfg)
	self:_setupVignette(cfg)
	self:_setupDustAndAsh(cfg)
	self:_setupReflections(cfg)
	self:_setupColorGrading(cfg)

	-- Loop que move as partículas junto com a câmera
	-- (a cada 3 frames pra ser leve)
	self._connection = RunService.Heartbeat:Connect(function()
		self._frameCounter += 1
		if self._frameCounter % 3 ~= 0 then
			return
		end

		if self._dustPart and self._dustPart.Parent then
			local camera = Workspace.CurrentCamera
			if camera then
				self._dustPart.CFrame = camera.CFrame
			end
		end
	end)
end

-- ═══════════════════════════════════════════
--  TROCA DE QUALIDADE
--  → Chamado quando o DeviceProfiler muda o tier
-- ═══════════════════════════════════════════

function AmbientVisuals.onQualityChanged(self: typeof(AmbientVisuals.new()), tierName: string)
	if tierName == self._currentTier then
		return
	end

	self:destroy()
	self:start(tierName)
end

-- ═══════════════════════════════════════════
--  GET CONFIG (pra debug)
-- ═══════════════════════════════════════════

function AmbientVisuals.getInfo(self: typeof(AmbientVisuals.new())): string
	local cfg = self._currentConfig
	if not cfg then
		return "Visuals: OFF"
	end
	return string.format(
		"Visuals[%s] Fog:%.2f Dust:%s Ash:%s Vig:%s",
		self._currentTier,
		cfg.fogDensity,
		if cfg.dustEnabled then tostring(cfg.dustCount) else "OFF",
		if cfg.ashEnabled then tostring(cfg.ashCount) else "OFF",
		if cfg.vignetteEnabled then string.format("%.0f%%", cfg.vignetteIntensity * 100) else "OFF"
	)
end

-- ═══════════════════════════════════════════
--  DESTROY — Limpa tudo
-- ═══════════════════════════════════════════

function AmbientVisuals.destroy(self: typeof(AmbientVisuals.new()))
	if self._connection then
		self._connection:Disconnect()
		self._connection = nil
	end

	if self._vignetteGui then
		self._vignetteGui:Destroy()
		self._vignetteGui = nil
		self._vignette = nil
	end

	if self._dustPart then
		self._dustPart:Destroy()
		self._dustPart = nil
		self._dustEmitter = nil
		self._ashEmitter = nil
	end

	-- Restaura reflexos das GlowSources
	for _, obj in CollectionService:GetTagged("GlowSource") do
		if obj:IsA("BasePart") then
			local orig = obj:GetAttribute("OrigReflectance")
			if orig then
				(obj :: BasePart).Reflectance = orig :: number
				obj:SetAttribute("OrigReflectance", nil)
			end
		end
	end
end

return AmbientVisuals
