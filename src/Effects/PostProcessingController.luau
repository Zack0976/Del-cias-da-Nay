--!strict
--[[
	PostProcessingController: gerencia todos os efeitos de pós-processamento.
	Cria/remove instâncias sob Lighting conforme o tier permite.
	Transições suaves via TweenService para evitar pop-in visual.
]]

local Lighting = game:GetService("Lighting")
local TweenService = game:GetService("TweenService")

local QualityPresets = require(script.Parent.Parent.Config.QualityPresets)
type QualityPreset = QualityPresets.QualityPreset

local TWEEN_INFO = TweenInfo.new(1.5, Enum.EasingStyle.Quad, Enum.EasingDirection.InOut)
local FAST_TWEEN = TweenInfo.new(0.5, Enum.EasingStyle.Linear)

local PostProcessingController = {}
PostProcessingController.__index = PostProcessingController

export type PPInstance = typeof(setmetatable({} :: {
	bloom: BloomEffect?,
	colorCorrection: ColorCorrectionEffect?,
	sunRays: SunRaysEffect?,
	depthOfField: DepthOfFieldEffect?,
	_bloomTween: Tween?,
	_sunRaysTween: Tween?,
	_colorGradingTween: Tween?,
	_bloomDisableVersion: number,
}, PostProcessingController))

function PostProcessingController.new(): PPInstance
	local self = setmetatable({}, PostProcessingController) :: any
	self._bloomDisableVersion = 0
	self:_ensureInstances()
	return self
end

function PostProcessingController._ensureInstances(self: PPInstance)
	self.bloom = Lighting:FindFirstChild("ECC_Bloom") :: BloomEffect?
	if not self.bloom then
		local b = Instance.new("BloomEffect")
		b.Name = "ECC_Bloom"
		b.Enabled = false
		b.Parent = Lighting
		self.bloom = b
	end

	self.colorCorrection = Lighting:FindFirstChild("ECC_ColorCorrection") :: ColorCorrectionEffect?
	if not self.colorCorrection then
		local cc = Instance.new("ColorCorrectionEffect")
		cc.Name = "ECC_ColorCorrection"
		cc.Enabled = false
		cc.Parent = Lighting
		self.colorCorrection = cc
	end

	self.sunRays = Lighting:FindFirstChild("ECC_SunRays") :: SunRaysEffect?
	if not self.sunRays then
		local sr = Instance.new("SunRaysEffect")
		sr.Name = "ECC_SunRays"
		sr.Enabled = false
		sr.Parent = Lighting
		self.sunRays = sr
	end

	self.depthOfField = Lighting:FindFirstChild("ECC_DepthOfField") :: DepthOfFieldEffect?
	if not self.depthOfField then
		local dof = Instance.new("DepthOfFieldEffect")
		dof.Name = "ECC_DepthOfField"
		dof.Enabled = false
		dof.Parent = Lighting
		self.depthOfField = dof
	end
end

function PostProcessingController._cancelTween(self: PPInstance, field: string)
	local tw = (self :: any)[field] :: Tween?
	if tw then
		tw:Cancel()
		;(self :: any)[field] = nil
	end
end

function PostProcessingController._tweenEffect(self: PPInstance, field: string, instance: Instance, props: { [string]: any }, info: TweenInfo?)
	self:_cancelTween(field)
	local tw = TweenService:Create(instance, info or TWEEN_INFO, props)
	;(self :: any)[field] = tw
	tw:Play()
end

function PostProcessingController.applyPreset(self: PPInstance, preset: QualityPreset)
	if self.bloom then
		if preset.BloomEnabled then
			self._bloomDisableVersion += 1
			self.bloom.Enabled = true
			self:_tweenEffect("_bloomTween", self.bloom, {
				Intensity = preset.BloomIntensity,
				Size = preset.BloomSize,
				Threshold = preset.BloomThreshold,
			})
		else
			self._bloomDisableVersion += 1
			local version = self._bloomDisableVersion
			self:_tweenEffect("_bloomTween", self.bloom, { Intensity = 0 }, FAST_TWEEN)
			task.delay(0.6, function()
				if self.bloom and self._bloomDisableVersion == version then
					self.bloom.Enabled = false
				end
			end)
		end
	end

	if self.colorCorrection then
		self.colorCorrection.Enabled = preset.ColorCorrectionEnabled
	end

	if self.sunRays then
		if preset.SunRaysEnabled then
			self.sunRays.Enabled = true
			self:_tweenEffect("_sunRaysTween", self.sunRays, {
				Intensity = preset.SunRaysIntensity,
				Spread = 0.8,
			})
		else
			self:_cancelTween("_sunRaysTween")
			self.sunRays.Enabled = false
		end
	end

	if self.depthOfField then
		self.depthOfField.Enabled = preset.DepthOfFieldEnabled
		if preset.DepthOfFieldEnabled then
			self.depthOfField.FarIntensity = 0.15
			self.depthOfField.FocusDistance = 50
			self.depthOfField.InFocusRadius = 30
			self.depthOfField.NearIntensity = 0
		end
	end
end

function PostProcessingController.applyColorGrading(self: PPInstance, saturation: number, contrast: number, tintColor: Color3)
	if self.colorCorrection and self.colorCorrection.Enabled then
		self:_tweenEffect("_colorGradingTween", self.colorCorrection, {
			Saturation = saturation,
			Contrast = contrast,
			TintColor = tintColor,
		})
	end
end

function PostProcessingController.setColorGradingDirect(self: PPInstance, saturation: number, contrast: number, tintColor: Color3)
	if self.colorCorrection and self.colorCorrection.Enabled then
		self.colorCorrection.Saturation = saturation
		self.colorCorrection.Contrast = contrast
		self.colorCorrection.TintColor = tintColor
	end
end

function PostProcessingController.destroy(self: PPInstance)
	self:_cancelTween("_bloomTween")
	self:_cancelTween("_sunRaysTween")
	self:_cancelTween("_colorGradingTween")
end

return PostProcessingController
