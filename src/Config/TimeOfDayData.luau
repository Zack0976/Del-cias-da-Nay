--!strict
-- Keyframes do ciclo dia/noite. ClockTime 0-24.
-- Interpola linearmente entre keyframes adjacentes.

export type TimeKeyframe = {
	ClockTime: number,
	Brightness: number,
	Ambient: Color3,
	OutdoorAmbient: Color3,
	FogColor: Color3,
	ColorShift_Top: Color3,
	ColorShift_Bottom: Color3,
	-- Color grading overlay
	ExposureCompensation: number,
	Saturation: number,
	Contrast: number,
	TintColor: Color3,
}

local TimeOfDayData = {}

TimeOfDayData.Keyframes: { TimeKeyframe } = {
	-- Meia-noite
	{
		ClockTime = 0,
		Brightness = 0,
		Ambient = Color3.fromRGB(15, 12, 20),
		OutdoorAmbient = Color3.fromRGB(10, 8, 15),
		FogColor = Color3.fromRGB(12, 10, 18),
		ColorShift_Top = Color3.fromRGB(20, 15, 30),
		ColorShift_Bottom = Color3.fromRGB(8, 6, 12),
		ExposureCompensation = -0.5,
		Saturation = -0.3,
		Contrast = 0.15,
		TintColor = Color3.fromRGB(180, 170, 200),
	},
	-- Pré-amanhecer
	{
		ClockTime = 5,
		Brightness = 0.2,
		Ambient = Color3.fromRGB(30, 25, 35),
		OutdoorAmbient = Color3.fromRGB(25, 20, 30),
		FogColor = Color3.fromRGB(40, 30, 45),
		ColorShift_Top = Color3.fromRGB(50, 35, 55),
		ColorShift_Bottom = Color3.fromRGB(20, 15, 25),
		ExposureCompensation = -0.3,
		Saturation = -0.2,
		Contrast = 0.1,
		TintColor = Color3.fromRGB(190, 175, 200),
	},
	-- Amanhecer
	{
		ClockTime = 6.5,
		Brightness = 1.0,
		Ambient = Color3.fromRGB(100, 70, 50),
		OutdoorAmbient = Color3.fromRGB(90, 65, 45),
		FogColor = Color3.fromRGB(180, 120, 80),
		ColorShift_Top = Color3.fromRGB(200, 130, 70),
		ColorShift_Bottom = Color3.fromRGB(80, 50, 35),
		ExposureCompensation = 0.1,
		Saturation = -0.05,
		Contrast = 0.15,
		TintColor = Color3.fromRGB(255, 200, 160),
	},
	-- Manhã
	{
		ClockTime = 9,
		Brightness = 2.0,
		Ambient = Color3.fromRGB(140, 130, 115),
		OutdoorAmbient = Color3.fromRGB(130, 120, 105),
		FogColor = Color3.fromRGB(170, 160, 145),
		ColorShift_Top = Color3.fromRGB(180, 170, 150),
		ColorShift_Bottom = Color3.fromRGB(100, 90, 80),
		ExposureCompensation = 0.0,
		Saturation = -0.1,
		Contrast = 0.08,
		TintColor = Color3.fromRGB(245, 235, 220),
	},
	-- Meio-dia (sol forte, mundo desolado)
	{
		ClockTime = 12,
		Brightness = 2.5,
		Ambient = Color3.fromRGB(160, 155, 140),
		OutdoorAmbient = Color3.fromRGB(150, 145, 130),
		FogColor = Color3.fromRGB(185, 175, 160),
		ColorShift_Top = Color3.fromRGB(200, 195, 175),
		ColorShift_Bottom = Color3.fromRGB(120, 115, 100),
		ExposureCompensation = 0.15,
		Saturation = -0.15,
		Contrast = 0.12,
		TintColor = Color3.fromRGB(250, 240, 220),
	},
	-- Tarde
	{
		ClockTime = 16,
		Brightness = 2.0,
		Ambient = Color3.fromRGB(150, 135, 110),
		OutdoorAmbient = Color3.fromRGB(140, 125, 100),
		FogColor = Color3.fromRGB(175, 155, 130),
		ColorShift_Top = Color3.fromRGB(190, 165, 130),
		ColorShift_Bottom = Color3.fromRGB(100, 85, 65),
		ExposureCompensation = 0.05,
		Saturation = -0.1,
		Contrast = 0.1,
		TintColor = Color3.fromRGB(250, 230, 200),
	},
	-- Pôr do sol
	{
		ClockTime = 18,
		Brightness = 1.0,
		Ambient = Color3.fromRGB(110, 65, 40),
		OutdoorAmbient = Color3.fromRGB(100, 60, 35),
		FogColor = Color3.fromRGB(170, 100, 60),
		ColorShift_Top = Color3.fromRGB(210, 110, 50),
		ColorShift_Bottom = Color3.fromRGB(90, 45, 30),
		ExposureCompensation = 0.1,
		Saturation = 0.0,
		Contrast = 0.18,
		TintColor = Color3.fromRGB(255, 180, 120),
	},
	-- Crepúsculo
	{
		ClockTime = 19.5,
		Brightness = 0.4,
		Ambient = Color3.fromRGB(50, 35, 55),
		OutdoorAmbient = Color3.fromRGB(40, 30, 50),
		FogColor = Color3.fromRGB(60, 40, 65),
		ColorShift_Top = Color3.fromRGB(80, 50, 75),
		ColorShift_Bottom = Color3.fromRGB(30, 20, 35),
		ExposureCompensation = -0.2,
		Saturation = -0.2,
		Contrast = 0.12,
		TintColor = Color3.fromRGB(200, 180, 210),
	},
	-- Noite
	{
		ClockTime = 21,
		Brightness = 0,
		Ambient = Color3.fromRGB(20, 15, 25),
		OutdoorAmbient = Color3.fromRGB(12, 10, 18),
		FogColor = Color3.fromRGB(15, 12, 20),
		ColorShift_Top = Color3.fromRGB(25, 18, 35),
		ColorShift_Bottom = Color3.fromRGB(10, 8, 14),
		ExposureCompensation = -0.4,
		Saturation = -0.3,
		Contrast = 0.15,
		TintColor = Color3.fromRGB(180, 170, 200),
	},
}

TimeOfDayData.CycleDurationMinutes = 30
TimeOfDayData.StartTime = 9

return TimeOfDayData
