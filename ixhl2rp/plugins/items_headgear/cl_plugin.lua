local PLUGIN = PLUGIN

ix.option.Add("gasmaskVolume", ix.type.number, 60, {
	category = "optcat.headgear", min = 0, max = 100, decimals = 0
})

--[[---------------------------------------------------------------------------
	Анимация рук от первого лица
---------------------------------------------------------------------------]]--

local VIEWMODEL_FOV = 62

local function RemoveAnim()
	local current = PLUGIN.current

	if !current then return end

	if IsValid(current.hands) then current.hands:Remove() end
	if IsValid(current.model) then current.model:Remove() end

	PLUGIN.current = nil
end

-- Копия рук персонажа, привязанная к костям анимации
local function CreateHands(parent)
	local source = LocalPlayer():GetHands()

	if !IsValid(source) or !source:GetModel() then return end

	local hands = ClientsideModel(source:GetModel(), RENDERGROUP_VIEWMODEL)

	if !IsValid(hands) then return end

	hands:SetNoDraw(true)
	hands:SetSkin(source:GetSkin() or 0)
	hands.ProxyOwner = LocalPlayer() -- цвет кожи персонажа

	for _, group in ipairs(source:GetBodyGroups()) do
		hands:SetBodygroup(group.id, source:GetBodygroup(group.id))
	end

	for i = 1, #source:GetMaterials() do
		hands:SetSubMaterial(i - 1, source:GetSubMaterial(i - 1))
	end

	if parent then
		hands:SetParent(parent)
		hands:AddEffects(EF_BONEMERGE)
	end

	return hands
end

net.Receive("ixHeadgearAnim", function()
	local client, itemID, bOn = net.ReadEntity(), net.ReadString(), net.ReadBool()
	local item = PLUGIN.masks[itemID] or PLUGIN.headItems[itemID]

	if !item or !IsValid(client) then return end

	PLUGIN:StartWorldAnim(client, itemID, bOn) -- вид со стороны

	if client == LocalPlayer() then
		PLUGIN:StartViewAnim(itemID, bOn)
	end
end)

function PLUGIN:StartViewAnim(itemID, bOn)
	local item = self.masks[itemID] or self.headItems[itemID]
	local name = item.anim
	local info = PLUGIN.anims[name]

	RemoveAnim()

	local data = bOn and info.on or info.off
	local length = PLUGIN:GetAnimLength(name, bOn)
	local model = info.model and ClientsideModel(info.model, RENDERGROUP_VIEWMODEL)

	if IsValid(model) then
		model:SetNoDraw(true)
	end

	LocalPlayer().hgBusyUntil = CurTime() + length

	PLUGIN.current = {
		name = name, itemID = itemID, info = info, data = data, bOn = bOn,
		start = CurTime(), length = length,
		model = model, hands = CreateHands(IsValid(model) and model or nil),
	}

	if name == "mask" then
		-- вдох, когда маска села; выдох, когда сняли
		timer.Simple(data.peak + 0.1, function()
			local volume = (ix.option.Get("gasmaskVolume", 60) or 0) / 100

			if volume > 0 and IsValid(LocalPlayer()) then
				LocalPlayer():EmitSound(bOn and "gmod4phun/gasmask/focus_inhale_01.wav" or "gmod4phun/gasmask/focus_exhale_01.wav", 50, 100, volume)
			end
		end)
	end
end

local function DrawAnim()
	local current = PLUGIN.current
	local client = LocalPlayer()

	if !current.info.model and !client:ShouldDrawLocalPlayer() then
		local x = math.Clamp((CurTime() - current.start) / current.length, 0, 1)

		cam.Start3D(EyePos(), EyeAngles(), VIEWMODEL_FOV, nil, nil, nil, nil, 1, 512)
			render.DepthRange(0, 0.05)
			PLUGIN:DrawViewArms(current.hands, current.itemID, current.bOn and x or 1 - x)
			render.DepthRange(0, 1)
		cam.End3D()

		return
	end

	local model = current.model

	if !IsValid(model) or client:ShouldDrawLocalPlayer() then return end

	local time = CurTime() - current.start
	local step, cycle

	for _, v in ipairs(current.data.steps) do
		step = v

		if time <= v[2] then
			cycle = time / v[2]
			break
		end

		time = time - v[2]
	end

	local sequence = model:LookupSequence(step[1])

	if !sequence or sequence < 0 then return end

	if model:GetSequence() != sequence then
		model:ResetSequence(sequence)
	end

	model:SetCycle(math.Clamp(cycle or 1, 0, 0.999))

	local pos, ang = EyePos(), EyeAngles()

	cam.Start3D(pos, ang, VIEWMODEL_FOV, nil, nil, nil, nil, 1, 512)
		-- поверх мира, чтобы руки не уходили в стены
		render.DepthRange(0, 0.05)

		model:SetPos(pos)
		model:SetAngles(ang)
		model:InvalidateBoneCache()
		model:SetupBones()

		model:DrawModel()

		if IsValid(current.hands) then
			current.hands:SetPos(pos)
			current.hands:SetAngles(ang)
			current.hands:InvalidateBoneCache()
			current.hands:SetupBones()
			current.hands:DrawModel()
		end

		render.DepthRange(0, 1)
	cam.End3D()
end

-- оружие на это время прячем
hook.Add("PreDrawViewModel", "ixHeadgear", function()
	if PLUGIN.current then
		return true
	end
end)

--[[---------------------------------------------------------------------------
	Оверлей маски
---------------------------------------------------------------------------]]--

local function GetOverlay()
	local current = PLUGIN.current
	local client = LocalPlayer()
	local info = PLUGIN.masks[client:GetNetVar("hgMask", "")]
	local path = info and info.overlay

	-- во время анимации оверлей меняется в самый тёмный момент
	if current and current.name == "mask" then
		local bBefore = CurTime() - current.start < current.data.peak

		if current.bOn then
			return !bBefore and path or nil
		end

		return bBefore and (path or PLUGIN.lastOverlay) or nil
	end

	PLUGIN.lastOverlay = path

	return path
end

local materials = {}

local function DrawOverlay(path)
	materials[path] = materials[path] or Material(path)

	local material = materials[path]

	if material:IsError() then return end

	render.UpdateScreenEffectTexture()
	render.SetMaterial(material)

	-- стекло чуть заметно ходит в такт дыханию
	local grow = 1 + 0.02 * (PLUGIN.lungs or 0)
	local w, h = ScrW() * grow, ScrH() * grow

	render.DrawScreenQuadEx((ScrW() - w) * 0.5, (ScrH() - h) * 0.5, w, h)
end

-- Надетый противогаз изнутри: видно носовую часть и края, пока маска на лице
local function DrawWornMask()
	if !IsValid(PLUGIN.wornModel) then
		local model = ClientsideModel(PLUGIN.anims.mask.model, RENDERGROUP_VIEWMODEL)

		if !IsValid(model) then return end

		model:SetNoDraw(true)
		model:ResetSequence(model:LookupSequence("put_on"))
		PLUGIN.wornModel = model
	end

	local model = PLUGIN.wornModel
	local pos, ang = EyePos(), EyeAngles()

	-- чуть ходит в такт дыханию
	pos = pos - ang:Up() * 0.06 * (PLUGIN.lungs or 0)

	cam.Start3D(EyePos(), ang, VIEWMODEL_FOV, nil, nil, nil, nil, 1, 512)
		render.DepthRange(0, 0.05)

		model:SetCycle(0.999)
		model:SetPos(pos)
		model:SetAngles(ang)
		model:InvalidateBoneCache()
		model:SetupBones()
		model:DrawModel()

		render.DepthRange(0, 1)
	cam.End3D()
end

hook.Add("RenderScreenspaceEffects", "ixHeadgear", function()
	local client = LocalPlayer()

	if !IsValid(client) or !client:GetCharacter() or !client:Alive() then
		RemoveAnim()
		return
	end

	local current = PLUGIN.current

	if current and CurTime() - current.start >= current.length then
		RemoveAnim()
		current = nil
	end

	if current then
		DrawAnim()
	end

	-- порядок важен: сначала картинка прибора, поверх неё стекло маски
	PLUGIN:DrawNVG()

	if !client:ShouldDrawLocalPlayer() then
		local path = GetOverlay()

		if path then
			-- во время своей анимации маска рисуется там
			if !current or current.name != "mask" then
				DrawWornMask()
			end

			-- запотевание на внутренней стороне стекла, под грязью и бликами
			PLUGIN:DrawFog()
			DrawOverlay(path)
		end
	end

	if current then
		local distance = math.abs(CurTime() - current.start - current.data.peak)
		local alpha = math.Clamp(1.25 - distance / 0.3, 0, 1) * current.info.fade * 255

		if alpha > 0 then
			cam.Start2D()
				surface.SetDrawColor(0, 0, 0, alpha)
				surface.DrawRect(0, 0, ScrW(), ScrH())
			cam.End2D()
		end
	end
end)

