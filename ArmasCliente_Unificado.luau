--[[
	ArmasCliente  |  LocalScript em StarterPlayer > StarterPlayerScripts

	A arma na tela, a mira, o recuo, as balas voando, os furos e as cápsulas.

	PC: botão esquerdo atira | direito mira | R recarrega | 1 e 2 trocam de arma
	CELULAR: botões na tela. Dá para arrastar o botão de tiro para girar a câmera.

	Tudo que ele cria fica na pasta "ArmasEfeitos" do Workspace, só no seu aparelho.
	Com a arma guardada, a câmera e o mouse voltam a ser como eram.

	=== INTEGRADO ===
	- Buracos CSG reais (SubtractAsync) — deforma a parede de verdade
	- Recarga rápida — segurar R acelera a recarga até 2.5x
]]

local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local StarterGui = game:GetService("StarterGui")
local UserInputService = game:GetService("UserInputService")

if Players.LocalPlayer:GetAttribute("ArmasLigado") then
	warn("[Armas] Há dois ArmasCliente no jogo. Apague o antigo. Este não vai ligar.")
	return
end
Players.LocalPlayer:SetAttribute("ArmasLigado", true)

local remotes = ReplicatedStorage:WaitForChild("ArmasRemotes", 15)
if not remotes then
	error("[Armas] O ArmasServidor não ligou. Veja no Output o erro vermelho dele.", 0)
end
-- No arquivo único, tudo fica junto na pasta SistemaDeArmas
local base = script.Parent.Name == "SistemaDeArmas" and script.Parent or ReplicatedStorage
local Config = require(base:WaitForChild("ArmasConfig"))
local Balistica = require(base:WaitForChild("Balistica"))
local Modelo = require(base:WaitForChild("ArmasModelo"))
local HUD = require(base:WaitForChild("ArmasHUD"))
local Atirar = remotes:WaitForChild("Atirar")
local Acertou = remotes:WaitForChild("Acertou")
local Recarregar = remotes:WaitForChild("Recarregar")
local Efeito = remotes:WaitForChild("Efeito")
local Confirmar = remotes:WaitForChild("Confirmar")

local jogador = Players.LocalPlayer
local camera = workspace.CurrentCamera
local celular = UserInputService.TouchEnabled
local sorte = Random.new()

local pasta = Instance.new("Folder")
pasta.Name = "ArmasEfeitos"
pasta.Parent = workspace

---------------------------------------------------------------- RECARGA RÁPIDA
local segurandoR = false
local tempoSegurandoR = 0
local RECARGA_VELOCIDADE_MIN = 1.0
local RECARGA_VELOCIDADE_MAX = 2.5
local RECARGA_RAMPA = 1.5 -- segundos para chegar no máximo

local function velocidadeRecarga(): number
	if not segurandoR then
		return RECARGA_VELOCIDADE_MIN
	end
	local alpha = math.clamp(tempoSegurandoR / RECARGA_RAMPA, 0, 1)
	local eased = alpha * alpha -- ease-in
	return RECARGA_VELOCIDADE_MIN + (RECARGA_VELOCIDADE_MAX - RECARGA_VELOCIDADE_MIN) * eased
end

---------------------------------------------------------------- CSG BURACOS REAIS
local CSG_HABILITADO = not celular -- desliga CSG no celular por padrão
local CSG_RAIO = 0.3

local function tentarCSG(peca: BasePart, posicao: Vector3, normal: Vector3): boolean
	if not CSG_HABILITADO then
		return false
	end
	if not peca:IsA("Part") and not peca:IsA("MeshPart") then
		return false
	end
	if peca.Size.Magnitude < 2 then
		return false
	end
	if not peca.Anchored then
		return false
	end

	local cortador = Instance.new("Part")
	cortador.Shape = Enum.PartType.Ball
	cortador.Size = Vector3.new(CSG_RAIO * 2, CSG_RAIO * 2, CSG_RAIO * 2)
	cortador.CFrame = CFrame.new(posicao - normal * 0.15)
	cortador.Anchored = true
	cortador.CanCollide = false
	cortador.Parent = workspace

	local ok, resultado = pcall(function()
		return peca:SubtractAsync({ cortador })
	end)

	cortador:Destroy()

	if ok and resultado then
		resultado.Parent = peca.Parent
		resultado.CFrame = peca.CFrame
		resultado.Anchored = peca.Anchored
		resultado.Material = peca.Material
		resultado.Color = peca.Color
		resultado.CanCollide = peca.CanCollide
		resultado.Name = peca.Name
		resultado.Transparency = peca.Transparency
		peca:Destroy()
		Debris:AddItem(resultado, 120)
		return true
	end

	return false
end

---------------------------------------------------------------- AJUDANTES
local function novaPeca(nome, tamanho, cframe, cor, material, forma)
	local peca = Instance.new("Part")
	peca.Name = nome
	peca.Size = tamanho
	peca.CFrame = cframe
	peca.Color = cor
	peca.Material = material
	if forma then
		peca.Shape = forma
	end
	peca.Anchored = true
	peca.CanCollide = false
	peca.CanQuery = false
	peca.CanTouch = false
	peca.CastShadow = false
	return peca
end

local function tocar(nome, lugar, volume)
	local id = Config.Sons[nome]
	if not id or id == 0 then
		return
	end
	local som = Instance.new("Sound")
	som.SoundId = "rbxassetid://" .. id
	som.Volume = volume or 0.6
	som.PlaybackSpeed = sorte:NextNumber(0.96, 1.04)
	som.RollOffMaxDistance = 400
	som.Parent = lugar
	som:Play()
	Debris:AddItem(som, 4)
end

local function naSuperficie(posicao, normal)
	local cima = math.abs(normal.Y) > 0.98 and Vector3.xAxis or Vector3.yAxis
	return CFrame.lookAt(posicao, posicao + normal, cima)
end

---------------------------------------------------------------- FUROS EM 3D
local furos = {}
local QUEIMADO = Color3.fromRGB(14, 12, 11)
local MAXIMO_FUROS = celular and math.floor(Config.MAXIMO_FUROS / 2) or Config.MAXIMO_FUROS

local function apagarFuro(furo)
	furo.conexao:Disconnect()
	furo.modelo:Destroy()
end

local function criarFuro(peca, posicao, normal, material, saindo)
	-- Tenta CSG primeiro (deformação real)
	if not saindo then
		tentarCSG(peca, posicao, normal)
	end

	local dados = Config.Materiais[material.Name] or Config.MaterialPadrao
	local base = naSuperficie(posicao, normal)
	local raio = sorte:NextNumber(0.05, 0.065) * (saindo and 1.9 or 1)
	local cor = peca:IsA("Terrain") and workspace.Terrain:GetMaterialColor(material) or peca.Color
	local clara = cor:Lerp(Color3.new(1, 1, 1), 0.25)
	local modelo = Instance.new("Model")
	modelo.Name = "Furo"
	local deitado = CFrame.Angles(0, math.rad(90), 0)

	local miolo = novaPeca("Buraco", Vector3.new(0.02, raio * 2, raio * 2), base * CFrame.new(0, 0, -0.004) * deitado,
		QUEIMADO, Enum.Material.SmoothPlastic, Enum.PartType.Cylinder)
	miolo.Parent = modelo

	if dados.Vidro then
		for _ = 1, 8 do
			local comprimento = sorte:NextNumber(0.2, 0.75)
			local giro = CFrame.Angles(0, 0, sorte:NextNumber(0, math.pi * 2))
			local risco = novaPeca("Rachadura", Vector3.new(0.012, comprimento, 0.012),
				base * giro * CFrame.new(0, comprimento / 2 + raio, -0.002), Color3.new(1, 1, 1), Enum.Material.SmoothPlastic)
			risco.Transparency = 0.35
			risco.Parent = modelo
		end
	else
		if dados.Metal then
			novaPeca("Anel", Vector3.new(0.012, raio * 3.4, raio * 3.4), base * CFrame.new(0, 0, -0.002) * deitado,
				Color3.fromRGB(190, 190, 195), Enum.Material.Metal, Enum.PartType.Cylinder).Parent = modelo
		end
		local quantas = saindo and 7 or 5
		for i = 1, quantas do
			local giro = CFrame.Angles(0, 0, (i + sorte:NextNumber(-0.3, 0.3)) / quantas * math.pi * 2)
			local tamanho = raio * sorte:NextNumber(0.6, 1.2) * (saindo and 1.4 or 1)
			local lasca = novaPeca("Lasca", Vector3.new(tamanho, tamanho * 1.3, 0.015),
				base * giro * CFrame.new(0, raio * 1.15, -0.01) * CFrame.Angles(math.rad(saindo and 50 or 28), 0, 0),
				clara, dados.Metal and Enum.Material.Metal or material)
			lasca.Parent = modelo
		end
	end

	if not peca:IsA("Terrain") and not peca.Anchored then
		for _, pedaco in modelo:GetChildren() do
			local solda = Instance.new("Weld")
			solda.C0 = peca.CFrame:ToObjectSpace(pedaco.CFrame)
			solda.Part0 = peca
			solda.Part1 = pedaco
			solda.Parent = pedaco
			pedaco.Massless = true
			pedaco.Anchored = false
		end
	end
	modelo.Parent = pasta

	local furo = { modelo = modelo }
	furo.conexao = peca.AncestryChanged:Connect(function()
		if not peca:IsDescendantOf(workspace) then
			modelo:Destroy()
		end
	end)
	table.insert(furos, furo)
	if #furos > MAXIMO_FUROS then
		apagarFuro(table.remove(furos, 1))
	end
end

local function estilhacos(peca, posicao, normal, material, forca)
	local dados = Config.Materiais[material.Name] or Config.MaterialPadrao
	local cor = peca:IsA("Terrain") and workspace.Terrain:GetMaterialColor(material) or peca.Color
	for _ = 1, celular and 2 or 4 do
		local t = sorte:NextNumber(0.03, 0.08)
		local pedaco = novaPeca("Estilhaco", Vector3.new(t, t, t * 1.6), CFrame.new(posicao + normal * 0.1), cor,
			dados.Metal and Enum.Material.Neon or material)
		if dados.Metal then
			pedaco.Color = Color3.fromRGB(255, 190, 90)
		end
		pedaco.Anchored = false
		pedaco.Parent = pasta
		pedaco.AssemblyLinearVelocity = (normal + sorte:NextUnitVector() * 0.7) * sorte:NextNumber(6, 16) * forca
		Debris:AddItem(pedaco, dados.Metal and 0.25 or 0.9)
	end

	local ponto = novaPeca("Poeira", Vector3.new(0.05, 0.05, 0.05), naSuperficie(posicao, normal), cor, Enum.Material.SmoothPlastic)
	ponto.Transparency = 1
	local poeira = Instance.new("ParticleEmitter")
	poeira.Enabled = false
	poeira.Texture = "rbxasset://textures/particles/smoke_main.dds"
	poeira.Color = ColorSequence.new(cor:Lerp(Color3.fromRGB(190, 185, 175), 0.5))
	poeira.Size = NumberSequence.new(0.15, 1.1)
	poeira.Transparency = NumberSequence.new(0.55, 1)
	poeira.Lifetime = NumberRange.new(0.3, 0.7)
	poeira.Speed = NumberRange.new(2, 6)
	poeira.SpreadAngle = Vector2.new(25, 25)
	poeira.Drag = 4
	poeira.EmissionDirection = Enum.NormalId.Front
	poeira.Parent = ponto
	ponto.Parent = pasta
	poeira:Emit(celular and 3 or 6)
	Debris:AddItem(ponto, 1)
end

---------------------------------------------------------------- CÁPSULAS
local capsulas = {}
local proximaCapsula = 0
local LATAO = Color3.fromRGB(196, 154, 72)

local function ejetar(arma, cframe, velocidadeDono)
	proximaCapsula = proximaCapsula % Config.MAXIMO_CAPSULAS + 1
	local capsula = capsulas[proximaCapsula]
	if not capsula or not capsula.Parent then
		capsula = novaPeca("Capsula", Vector3.one, CFrame.identity, LATAO, Enum.Material.Metal, Enum.PartType.Cylinder)
		capsula.CanCollide = true
		capsula.CustomPhysicalProperties = PhysicalProperties.new(2, 0.5, 0.45)
		capsula.Parent = pasta
		capsulas[proximaCapsula] = capsula
	end
	capsula.Size = arma.Capsula * Config.TAMANHO_CAPSULA
	capsula.CFrame = cframe * CFrame.Angles(0, math.rad(90), 0)
	capsula.Anchored = false
	capsula.AssemblyLinearVelocity = velocidadeDono
		+ cframe.RightVector * sorte:NextNumber(6, 10)
		+ cframe.UpVector * sorte:NextNumber(5, 9)
		- cframe.LookVector * sorte:NextNumber(0, 3)
	capsula.AssemblyAngularVelocity = sorte:NextUnitVector() * sorte:NextNumber(15, 40)
	local vez = capsula
	task.delay(0.55, function()
		if vez.Parent then
			tocar("Capsula", vez, 0.25)
		end
	end)
end

---------------------------------------------------------------- CLARÃO
local function clarao(cframe)
	local centro = novaPeca("Clarao", Vector3.new(0.16, 0.16, 0.42), cframe * CFrame.new(0, 0, -0.2)
		* CFrame.Angles(0, 0, sorte:NextNumber(0, 6)), Color3.fromRGB(255, 214, 140), Enum.Material.Neon)
	centro.Transparency = 0.2
	local lados = centro:Clone()
	lados.Size = Vector3.new(0.46, 0.07, 0.12)
	lados.Parent = centro
	local luz = Instance.new("PointLight")
	luz.Color = Color3.fromRGB(255, 196, 120)
	luz.Range = 14
	luz.Brightness = 3
	luz.Parent = centro
	centro.Parent = pasta
	Debris:AddItem(centro, 0.045)
end

---------------------------------------------------------------- BALAS VOANDO
local balas = {}

local function soltarBala(arma, id, origem, direcao, corpoDoDono, boca, minha)
	local risco = novaPeca("Bala", Vector3.new(0.035, 0.035, 5), CFrame.new(origem), Color3.fromRGB(255, 205, 130), Enum.Material.Neon)
	risco.Transparency = 1
	risco.Parent = pasta

	local dados = {
		risco = risco,
		sobra = 0,
		desvio = boca - origem,
	}
	dados.bala = Balistica.nova(arma, origem, direcao, id, {
		ignorar = { corpoDoDono, pasta },
		aoAcertar = function(tipo, batida)
			local peca, posicao, normal, material = batida.peca, batida.posicao, batida.normal, batida.material
			if tipo == "corpo" then
				if minha then
					Acertou:FireServer(id, peca, posicao)
				end
			elseif tipo == "entrada" then
				criarFuro(peca, posicao, normal, material, false)
				estilhacos(peca, posicao, normal, material, 1)
			elseif tipo == "saida" then
				criarFuro(peca, posicao, normal, material, true)
				estilhacos(peca, posicao, normal, material, 1.5)
			elseif tipo == "ricochete" then
				estilhacos(peca, posicao, normal, material, 1.6)
			end
		end,
	})
	table.insert(balas, dados)
end

RunService.Heartbeat:Connect(function(dt)
	-- Atualiza tempo segurando R (recarga rápida)
	if segurandoR then
		tempoSegurandoR += dt
	end

	for i = #balas, 1, -1 do
		local dados = balas[i]
		local bala = dados.bala
		dados.sobra = math.min(dados.sobra + dt, 0.25)
		while dados.sobra >= Balistica.PASSO and bala.viva do
			dados.sobra -= Balistica.PASSO
			Balistica.passo(bala)
		end
		if bala.viva then
			local juntar = math.clamp(1 - bala.percorrido / 80, 0, 1)
			local lugar = bala.posicao + dados.desvio * juntar
			dados.risco.CFrame = CFrame.lookAt(lugar, lugar + bala.velocidade) * CFrame.new(0, 0, 2.5)
			dados.risco.Transparency = 0.45
		else
			dados.risco:Destroy()
			balas[i] = balas[#balas]
			balas[#balas] = nil
		end
	end
end)

---------------------------------------------------------------- ESTADO DA ARMA
local atual = nil
local atirando = false
local mirando = false
local proximoId = 0
local enviados = {}
local hud = nil

local function municao(ferramenta)
	local contado = ferramenta:GetAttribute("UltimoTiro") or 0
	local lista = enviados[ferramenta]
	local pendentes = 0
	if lista then
		for id in lista do
			if id <= contado then
				lista[id] = nil
			else
				pendentes += 1
			end
		end
	end
	return math.max(0, (ferramenta:GetAttribute("Municao") or 0) - pendentes)
end

local function atualizarHUD()
	if not hud then
		return
	end
	for _, lugar in { jogador:FindFirstChildOfClass("Backpack"), jogador.Character } do
		for _, item in lugar:GetChildren() do
			local arma = item:IsA("Tool") and Config.Armas[item:GetAttribute("ArmaId")]
			if arma then
				local naMao = atual ~= nil and atual.ferramenta == item
				hud.atualizarCartao(item, municao(item), item:GetAttribute("Reserva") or 0, naMao, arma.Pente)
			end
		end
	end
end

local function pedirRecarga()
	if not atual then
		return
	end
	local ferramenta = atual.ferramenta
	local podeMais = municao(ferramenta) < atual.arma.Pente and (ferramenta:GetAttribute("Reserva") or 0) > 0
	if podeMais and not ferramenta:GetAttribute("Recarregando") then
		mirando = false
		Recarregar:FireServer()
	end
end

---------------------------------------------------------------- ARMA NA TELA
local function corDaPele()
	local corpo = jogador.Character
	local mao = corpo and (corpo:FindFirstChild("RightHand") or corpo:FindFirstChild("Right Arm"))
	return mao and mao.Color or Color3.fromRGB(204, 142, 105)
end

local function criarVisual(id)
	local modelo = Modelo.construir(id)
	local cabo = modelo.PrimaryPart
	local visual = { modelo = modelo, pecas = {}, posicoes = {}, nomes = {} }
	local pele, manga = corDaPele(), Color3.fromRGB(62, 66, 52)

	local frente = id == "Pistola" and CFrame.new(-0.09, -0.2, 0.02) or CFrame.new(-0.02, 0.06, -1.2)
	local bracos = {
		{ "MaoD", Vector3.new(0.24, 0.26, 0.28), CFrame.new(0.02, -0.2, 0.1), pele },
		{ "BracoD", Vector3.new(0.3, 0.3, 1.5), CFrame.new(0.16, -0.42, 0.86) * CFrame.Angles(math.rad(-16), math.rad(12), 0), manga },
		{ "MaoE", Vector3.new(0.28, 0.2, 0.34), frente, pele },
		{ "BracoE", Vector3.new(0.3, 0.3, 1.7), frente * CFrame.new(-0.26, -0.34, 0.92)
			* CFrame.Angles(math.rad(-18), math.rad(-17), 0), manga },
	}
	for _, b in bracos do
		novaPeca(b[1], b[2], cabo.CFrame * b[3], b[4], Enum.Material.SmoothPlastic).Parent = modelo
	end

	for _, peca in modelo:GetDescendants() do
		if peca:IsA("BasePart") then
			peca.Anchored = true
			table.insert(visual.pecas, peca)
			table.insert(visual.posicoes, cabo.CFrame:ToObjectSpace(peca.CFrame))
			table.insert(visual.nomes, peca.Name)
		end
	end
	visual.boca = cabo.Boca.CFrame
	visual.ejetor = cabo.Ejetor.CFrame
	visual.mira = cabo.Mira.Position
	modelo.Name = "ArmaNaTela"
	modelo.Parent = camera
	return visual
end

local paramsParede = RaycastParams.new()
paramsParede.FilterType = Enum.RaycastFilterType.Exclude
paramsParede.RespectCanCollide = true

local recuo = { sobe = 0, lado = 0, volta = 0, arma = 0, calor = 0, ferrolho = 0 }
local giroDedo = Vector2.zero
local alfaMira = 0
local alfaParede = 0
local tempoAndar = 0
local balanco = Vector2.zero
local ultimoOlhar = nil
local proximoTiro = 0
local guardado = {}
local inicioRecarga = nil
local tempoRecargaAcumulado = 0

local function largar()
	if not atual then
		return
	end
	for _, conexao in atual.conexoes do
		conexao:Disconnect()
	end
	atual.visual.modelo:Destroy()
	for _, item in atual.ferramenta:GetDescendants() do
		if item:IsA("BasePart") then
			item.LocalTransparencyModifier = 0
		end
	end
	atual = nil
	atirando, mirando = false, false
	jogador.CameraMode = guardado.modo
	if Config.PRIMEIRA_PESSOA and guardado.distancia > 1 then
		local minimo = guardado.zoomMinimo
		jogador.CameraMinZoomDistance = math.min(guardado.distancia, jogador.CameraMaxZoomDistance)
		task.delay(0.1, function()
			jogador.CameraMinZoomDistance = minimo
		end)
	end
	camera.FieldOfView = guardado.fov
	UserInputService.MouseIconEnabled = guardado.mouse
	UserInputService.MouseDeltaSensitivity = guardado.sensibilidade
	hud.armado(false)
	hud.aviso("")
	atualizarHUD()
end

local function pegar(ferramenta)
	largar()
	local id = ferramenta:GetAttribute("ArmaId")
	local arma = Config.Armas[id]
	guardado = {
		modo = jogador.CameraMode,
		distancia = (camera.CFrame.Position - camera.Focus.Position).Magnitude,
		zoomMinimo = guardado.zoomMinimo or jogador.CameraMinZoomDistance,
		fov = camera.FieldOfView,
		mouse = UserInputService.MouseIconEnabled,
		sensibilidade = UserInputService.MouseDeltaSensitivity,
	}
	if Config.PRIMEIRA_PESSOA then
		jogador.CameraMode = Enum.CameraMode.LockFirstPerson
	end
	UserInputService.MouseIconEnabled = false

	atual = { ferramenta = ferramenta, id = id, arma = arma, visual = criarVisual(id), conexoes = {}, pecasDaMao = {} }
	paramsParede.FilterDescendantsInstances = { jogador.Character or pasta, pasta }
	local pecasDaMao = atual.pecasDaMao
	local function anotarPeca(item)
		if item:IsA("BasePart") then
			table.insert(pecasDaMao, item)
		end
	end
	for _, item in ferramenta:GetDescendants() do
		anotarPeca(item)
	end
	table.insert(atual.conexoes, ferramenta.DescendantAdded:Connect(anotarPeca))
	enviados[ferramenta] = enviados[ferramenta] or {}
	recuo.sobe, recuo.lado, recuo.volta, recuo.arma, recuo.calor = 0, 0, 0, 0, 0
	alfaMira, inicioRecarga, ultimoOlhar = 0, nil, nil
	tempoRecargaAcumulado = 0
	proximoTiro = os.clock() + 0.35

	table.insert(atual.conexoes, ferramenta:GetAttributeChangedSignal("Recarregando"):Connect(function()
		local ligado = ferramenta:GetAttribute("Recarregando")
		if ligado then
			inicioRecarga = os.clock()
			tempoRecargaAcumulado = 0
		else
			inicioRecarga = nil
			tempoRecargaAcumulado = 0
		end
		hud.aviso(ligado and "RECARREGANDO" or "")
		if ligado then
			tocar("Recarregar", camera, 0.5)
		end
	end))
	hud.armado(true)
	atualizarHUD()
end

---------------------------------------------------------------- ATIRAR
local function velocidadeDoCorpo()
	local raiz = jogador.Character and jogador.Character:FindFirstChild("HumanoidRootPart")
	return raiz and raiz.AssemblyLinearVelocity or Vector3.zero
end

local function espalhamento()
	local arma = atual.arma
	local base = arma.EspalhaSemMira + (arma.EspalhaMirando - arma.EspalhaSemMira) * alfaMira
	local v = velocidadeDoCorpo()
	local andando = math.clamp(Vector3.new(v.X, v.Y * 0.5, v.Z).Magnitude / 16, 0, 1.5)
	local firmeza = 1 - alfaMira * 0.7
	return base + (andando * arma.EspalhaAndando + recuo.calor) * firmeza
end

local function disparar()
	local ferramenta, arma, visual = atual.ferramenta, atual.arma, atual.visual
	proximoId += 1
	local id = proximoId
	enviados[ferramenta][id] = true

	local giro = sorte:NextNumber(0, math.pi * 2)
	local abertura = math.rad(espalhamento()) * math.sqrt(sorte:NextNumber())
	local origem = camera.CFrame.Position
	local direcao = (camera.CFrame * CFrame.Angles(0, 0, giro) * CFrame.Angles(abertura, 0, 0)).LookVector
	Atirar:FireServer(id, origem, direcao)

	local cabo = visual.modelo.PrimaryPart.CFrame
	soltarBala(arma, id, origem, direcao, jogador.Character, (cabo * visual.boca).Position, true)
	clarao(cabo * visual.boca)
	ejetar(arma, cabo * visual.ejetor, velocidadeDoCorpo())
	tocar(atual.id, camera, 0.7)

	local firme = 1 - alfaMira * 0.25
	recuo.sobe += math.rad(arma.RecuoSobe * sorte:NextNumber(0.85, 1.15)) * firme
	recuo.lado += math.rad(arma.RecuoLado * sorte:NextNumber(-1, 1)) * firme
	recuo.arma = math.min(recuo.arma + arma.RecuoArma, arma.RecuoArma * 1.8)
	recuo.calor = math.min(recuo.calor + arma.EspalhaPorTiro, arma.EspalhaPorTiro * 8)
	recuo.ferrolho = 1
	recuo.ultimoTiro = os.clock()
	atualizarHUD()
end

local function tentarAtirar()
	local agora = os.clock()
	if agora < proximoTiro or atual.ferramenta:GetAttribute("Recarregando") then
		return
	end
	if municao(atual.ferramenta) <= 0 then
		atirando = false
		proximoTiro = agora + 0.3
		tocar("SemBala", camera, 0.4)
		if (atual.ferramenta:GetAttribute("Reserva") or 0) > 0 then
			pedirRecarga()
		else
			hud.aviso("SEM MUNIÇÃO")
		end
		return
	end
	local intervalo = 60 / atual.arma.TirosPorMinuto
	proximoTiro = math.max(proximoTiro + intervalo, agora + intervalo * 0.5)
	disparar()
	if not atual.arma.Automatica then
		atirando = false
	end
end

---------------------------------------------------------------- A CADA QUADRO
local function suavizar(velocidade, dt)
	return 1 - math.exp(-velocidade * dt)
end

local function girarCamera(cima, lado)
	local cf = camera.CFrame
	local angulo = math.asin(math.clamp(cf.LookVector.Y, -1, 1))
	cima = math.clamp(angulo + cima, -1.35, 1.35) - angulo
	camera.CFrame = CFrame.new(cf.Position) * CFrame.Angles(0, lado, 0) * cf.Rotation * CFrame.Angles(cima, 0, 0)
	return cima
end

local function quadroDaArma(dt)
	camera = workspace.CurrentCamera
	if not atual then
		return
	end
	local arma, visual = atual.arma, atual.visual
	local agora = os.clock()

	------------------------------------------------ recuo da câmera
	local olhar = math.asin(math.clamp(camera.CFrame.LookVector.Y, -1, 1))
	if ultimoOlhar and olhar < ultimoOlhar then
		recuo.volta = math.max(0, recuo.volta - (ultimoOlhar - olhar))
	end
	local parte = suavizar(28, dt)
	local sobe, lado = recuo.sobe * parte, recuo.lado * parte
	recuo.sobe -= sobe
	recuo.lado -= lado
	local subiu = girarCamera(sobe - giroDedo.Y, lado - giroDedo.X)
	giroDedo = Vector2.zero
	recuo.volta += math.max(0, math.min(sobe, subiu)) * 0.65
	if agora - (recuo.ultimoTiro or 0) > 0.13 and recuo.volta > 0 then
		local desce = recuo.volta * suavizar(7, dt)
		recuo.volta -= desce
		girarCamera(-desce, 0)
	end
	ultimoOlhar = math.asin(math.clamp(camera.CFrame.LookVector.Y, -1, 1))
	recuo.calor *= 1 - suavizar(4, dt)
	recuo.arma *= 1 - suavizar(14, dt)
	recuo.ferrolho *= 1 - suavizar(30, dt)

	------------------------------------------------ mira
	local recarregando = atual.ferramenta:GetAttribute("Recarregando")
	local querMirar = mirando and not recarregando
	alfaMira = math.clamp(alfaMira + (querMirar and dt or -dt) / arma.TempoMira, 0, 1)
	local mira = alfaMira * alfaMira * (3 - 2 * alfaMira)
	camera.FieldOfView = guardado.fov + (arma.ZoomMira - guardado.fov) * mira
	UserInputService.MouseDeltaSensitivity = guardado.sensibilidade * (1 - 0.4 * mira)

	------------------------------------------------ posição da arma
	local v = velocidadeDoCorpo()
	local passo = math.clamp(Vector3.new(v.X, 0, v.Z).Magnitude / 16, 0, 1.5)
	tempoAndar += dt * (1.6 + passo * 8)
	local solto = 1 - mira * 0.88
	local andar = CFrame.new(
		math.sin(tempoAndar) * 0.03 * passo * solto,
		(-math.abs(math.cos(tempoAndar)) * 0.035 * passo + math.sin(tempoAndar * 0.6) * 0.006) * solto,
		0
	)
	local mouse = UserInputService:GetMouseDelta()
	balanco = balanco:Lerp(Vector2.new(math.clamp(mouse.X, -30, 30), math.clamp(mouse.Y, -30, 30)), suavizar(10, dt))
	local atraso = CFrame.Angles(-balanco.Y * 0.0022 * solto, -balanco.X * 0.0022 * solto, 0)

	local frente = camera.CFrame.LookVector * 3
	local parede = workspace:Raycast(camera.CFrame.Position, frente, paramsParede)
	local perto = parede and not Balistica.acharHumanoide(parede.Instance) and math.clamp((2.6 - parede.Distance) / 1.6, 0, 1) or 0
	alfaParede += (perto - alfaParede) * suavizar(12, dt)

	local quadril = CFrame.new(0.5, -0.62, -0.95)
	local olho = CFrame.new(Vector3.new(0, 0, -1.25) - visual.mira)
	local base = camera.CFrame
		* andar
		* atraso
		* quadril:Lerp(olho, mira)
		* CFrame.new(0, -alfaParede * 0.25, alfaParede * 0.5 + recuo.arma)
		* CFrame.Angles(alfaParede * 0.7 + recuo.arma * 0.25 * solto, 0, 0)

	------------------------------------------------ recarga (COM VELOCIDADE RÁPIDA)
	local pente, maoE = CFrame.identity, CFrame.identity
	if recarregando and inicioRecarga then
		-- Acumula tempo com multiplicador de velocidade
		tempoRecargaAcumulado += dt * velocidadeRecarga()
		local t = math.clamp(tempoRecargaAcumulado / arma.TempoRecarga, 0, 1)
		local inclina = math.sin(t * math.pi) ^ 0.5
		base *= CFrame.new(-0.12 * inclina, 0.05 * inclina, 0)
			* CFrame.Angles(math.rad(10) * inclina, math.rad(12) * inclina, math.rad(-22) * inclina)
		local fora = t < 0.4 and math.clamp((t - 0.12) / 0.28, 0, 1) or 1 - math.clamp((t - 0.45) / 0.35, 0, 1)
		pente = CFrame.new(0, -1.3 * fora, 0.15 * fora)
		maoE = CFrame.new(0, -1.1 * fora - 0.2 * inclina, 0.5 * inclina)
		if t > 0.86 and t < 0.94 then
			recuo.ferrolho = 1
		end
	end

	local lugares = table.create(#visual.pecas)
	for i, posicao in visual.posicoes do
		local nome = visual.nomes[i]
		local cf = base * posicao
		if nome == "Carregador" then
			cf = base * pente * posicao
		elseif nome == "MaoE" or nome == "BracoE" then
			cf = base * maoE * posicao
		elseif nome == "Ferrolho" then
			cf = base * CFrame.new(0, 0, 0.18 * recuo.ferrolho) * posicao
		end
		lugares[i] = cf
	end
	workspace:BulkMoveTo(visual.pecas, lugares, Enum.BulkMoveMode.FireCFrameChanged)

	for _, peca in atual.pecasDaMao do
		peca.LocalTransparencyModifier = 1
	end

	------------------------------------------------ retículo e gatilho
	local altura = camera.ViewportSize.Y / 2 / math.tan(math.rad(camera.FieldOfView / 2))
	hud.reticulo(math.tan(math.rad(espalhamento())) * altura, mira < 0.6 and not recarregando)
	if atirando then
		tentarAtirar()
	end
end
RunService:BindToRenderStep("ArmasRender", Enum.RenderPriority.Camera.Value + 1, quadroDaArma)

---------------------------------------------------------------- CONTROLES
local function escolher(ferramenta)
	local corpo = jogador.Character
	local humanoide = corpo and corpo:FindFirstChildOfClass("Humanoid")
	if not humanoide or humanoide.Health <= 0 then
		return
	end
	if ferramenta.Parent == corpo then
		humanoide:UnequipTools()
	else
		humanoide:EquipTool(ferramenta)
	end
end

hud = HUD.criar({
	atirar = function(ligado)
		atirando = ligado and atual ~= nil
	end,
	mirar = function()
		mirando = atual ~= nil and not mirando
	end,
	recarregar = pedirRecarga,
	escolher = escolher,
	olhar = function(delta)
		giroDedo += Vector2.new(delta.X, delta.Y) * 0.006 * (1 - 0.4 * alfaMira)
	end,
}, Modelo.construir)
hud.armado(false)

local naBarra = {}
local escondemosMochila = false

UserInputService.InputBegan:Connect(function(entrada, jaUsada)
	if jaUsada then
		return
	end
	if entrada.UserInputType == Enum.UserInputType.MouseButton1 then
		atirando = atual ~= nil
	elseif entrada.UserInputType == Enum.UserInputType.MouseButton2 then
		mirando = atual ~= nil
	elseif entrada.KeyCode == Enum.KeyCode.R then
		segurandoR = true
		tempoSegurandoR = 0
		pedirRecarga()
	elseif escondemosMochila or not StarterGui:GetCoreGuiEnabled(Enum.CoreGuiType.Backpack) then
		local numero = entrada.KeyCode.Value - Enum.KeyCode.One.Value + 1
		if naBarra[numero] and numero <= 4 then
			escolher(naBarra[numero])
		end
	end
end)
UserInputService.InputEnded:Connect(function(entrada)
	if entrada.UserInputType == Enum.UserInputType.MouseButton1 then
		atirando = false
	elseif entrada.UserInputType == Enum.UserInputType.MouseButton2 then
		mirando = false
	elseif entrada.KeyCode == Enum.KeyCode.R then
		segurandoR = false
		tempoSegurandoR = 0
	end
end)
UserInputService.WindowFocusReleased:Connect(function()
	atirando, mirando = false, false
	segurandoR = false
	tempoSegurandoR = 0
end)

---------------------------------------------------------------- MOCHILA
local function atualizarMochila()
	local lista, outras = {}, 0
	local mochila = jogador:FindFirstChildOfClass("Backpack")
	for _, lugar in { mochila or false, jogador.Character or false } do
		if lugar then
			for _, item in lugar:GetChildren() do
				if item:IsA("Tool") then
					if Config.Armas[item:GetAttribute("ArmaId")] then
						table.insert(lista, item)
					else
						outras += 1
					end
				end
			end
		end
	end
	table.sort(lista, function(a, b)
		return Config.Armas[a:GetAttribute("ArmaId")].Ordem < Config.Armas[b:GetAttribute("ArmaId")].Ordem
	end)

	local esconder = #lista > 0 and outras == 0
	if esconder and not escondemosMochila and StarterGui:GetCoreGuiEnabled(Enum.CoreGuiType.Backpack) then
		StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, false)
		escondemosMochila = true
	elseif not esconder and escondemosMochila then
		StarterGui:SetCoreGuiEnabled(Enum.CoreGuiType.Backpack, true)
		escondemosMochila = false
	end
	hud.levantar(outras > 0 and 66 or 0)

	local mudou = #lista ~= #naBarra
	for i, item in lista do
		mudou = mudou or naBarra[i] ~= item
	end
	if mudou then
		naBarra = lista
		hud.montarBarra(lista, Config.Armas)
		for antiga in enviados do
			if not table.find(lista, antiga) then
				enviados[antiga] = nil
			end
		end
	end
	hud.mostrar(#lista > 0)
	if mochila and jogador.Character then
		atualizarHUD()
	end
end

local observadas = {}
local function observarTool(item)
	if not item:IsA("Tool") or not Config.Armas[item:GetAttribute("ArmaId")] or observadas[item] then
		return
	end
	observadas[item] = item.AttributeChanged:Connect(atualizarHUD)
	item.Destroying:Connect(function()
		observadas[item] = nil
	end)
end

local marcado = false
local function mudouMochila()
	if not marcado then
		marcado = true
		task.defer(function()
			marcado = false
			atualizarMochila()
		end)
	end
end

local function observarMochila(mochila)
	if not mochila:IsA("Backpack") then
		return
	end
	mochila.ChildAdded:Connect(function(item)
		observarTool(item)
		mudouMochila()
	end)
	mochila.ChildRemoved:Connect(mudouMochila)
	for _, item in mochila:GetChildren() do
		observarTool(item)
	end
	mudouMochila()
end
jogador.ChildAdded:Connect(observarMochila)
for _, item in jogador:GetChildren() do
	observarMochila(item)
end

local function aoNascer(corpo)
	largar()
	corpo.ChildAdded:Connect(function(item)
		if item:IsA("Tool") then
			observarTool(item)
			if Config.Armas[item:GetAttribute("ArmaId")] then
				pegar(item)
			end
			mudouMochila()
		end
	end)
	corpo.ChildRemoved:Connect(function(item)
		if atual and item == atual.ferramenta then
			largar()
		end
		mudouMochila()
	end)
	local humanoide = corpo:WaitForChild("Humanoid")
	humanoide.HealthChanged:Connect(function(vida)
		hud.vida(vida, humanoide.MaxHealth)
	end)
	humanoide.Died:Connect(largar)
	hud.vida(humanoide.Health, humanoide.MaxHealth)
	local jaNaMao = corpo:FindFirstChildOfClass("Tool")
	if jaNaMao and Config.Armas[jaNaMao:GetAttribute("ArmaId")] and not atual then
		observarTool(jaNaMao)
		pegar(jaNaMao)
	end
	mudouMochila()
end
jogador.CharacterAdded:Connect(aoNascer)
if jogador.Character then
	aoNascer(jogador.Character)
end

---------------------------------------------------------------- VINDO DO SERVIDOR
Confirmar.OnClientEvent:Connect(function(cabeca, matou)
	hud.acertou(cabeca, matou)
	tocar("Acerto", camera, 0.5)
end)

Efeito.OnClientEvent:Connect(function(outro, idArma, id, origem, direcao)
	local arma = Config.Armas[idArma]
	local corpo = outro.Character
	if not arma or not corpo then
		return
	end
	local boca = origem
	local ferramenta = corpo:FindFirstChildOfClass("Tool")
	local cabo = ferramenta and ferramenta:FindFirstChild("Handle")
	if cabo and cabo:FindFirstChild("Boca") and cabo:FindFirstChild("Ejetor") then
		boca = cabo.Boca.WorldPosition
		clarao(cabo.Boca.WorldCFrame)
		if (camera.CFrame.Position - boca).Magnitude < 80 then
			ejetar(arma, cabo.Ejetor.WorldCFrame, Vector3.zero)
		end
		tocar(idArma, cabo, 0.7)
	end
	soltarBala(arma, id, origem, direcao, corpo, boca, false)
end)

print("[Armas] Cliente ligado. CSG=" .. tostring(CSG_HABILITADO) .. " RecargaRapida=ON")
