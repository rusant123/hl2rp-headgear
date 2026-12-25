local PLUGIN = PLUGIN

--[[---------------------------------------------------------------------------
	ПНВ из модели бойца Ghost. Модель целиком, но:
	- лишние части отключены бодигруппами;
	- голова и тело, которые отключить нельзя, закрыты невидимым материалом
	  и вдобавок сжаты в точку;
	- кости головы и шарнира прибора ставим сами: где голова игрока, там и ПНВ.
---------------------------------------------------------------------------]]--

local HIDDEN = "ixheadgear/hidden"

-- что оставить видимым
local nvgParts = {
	parts_nvg_mount_b = true,
	offhand_vm_nvgquad_black = true,
	offhand_vm_nvgquad_glass = true,
	nvgquad_light_legal = true,
}

local helmetParts = {
	sp_hero_ghost_nightwar_helmet = true,
	parts_headset_ghost_b = true,
	buckle_master_urban = true,
	usmc_headset = true,
	domino_battery_pack = true,
	helmet_strobe_01 = true,
	seal_team_v3_nvg_battery_a = true,
	seal_team_v3_helmet_strobe_a = true,
	seal_team_v3_u_headset_black = true,
	duct_tape_pieces_a = true,
}

-- положение глаз бойца и шарнира прибора относительно кости головы
-- (у костей ValveBiped: x — вверх, -y — вперёд, z — вбок)
local ghostEyes = Vector(3.6, -3.05, 0)
local defaultEyes = Vector(3.7, -4.3, 0)
-- середина задней стороны крепления, которой оно касается лба
local mountPoint = ghostEyes + Vector(3.5, -1.15, 0)
local hinge = Matrix({
	{0, 0.985, 0.172, 6.657},
	{0, 0.172, -0.985, -5.39},
	{-1, 0, 0, -0.093},
	{0, 0, 0, 1}
})

-- на сколько повернуть прибор, чтобы он опустился на глаза
local LOWER_ANGLE = 138

local collapsed = Vector(0.001, 0.001, 0.001)

local function BuildBones(entity, count)
	local head = entity.hgMatrix

	if !head then return end

	local headBone, hingeBone = entity.hgHeadBone, entity.hgHingeBone
	local hidden = Matrix(head)
	hidden:Scale(collapsed)

	for i = 0, count - 1 do
		if i != headBone and i != hingeBone and entity:GetBoneMatrix(i) then
			entity:SetBoneMatrix(i, hidden)
		end
	end

	local tubes = head * hinge

	-- прибор на ремне сидит ближе к лицу, чем на шлеме: опуская, слегка выдвигаем его
	if entity.hgShift then
		local shift, lower = entity.hgShift, entity.hgLower or 0
		local back = Vector(-shift.x, -shift.y * 0.5, 0) * lower
		tubes:SetTranslation(head * (hinge:GetTranslation() + back))
	end

	tubes:Rotate(Angle(0, 0, LOWER_ANGLE * (entity.hgLower or 0)))

	entity:SetBoneMatrix(headBone, head)
	entity:SetBoneMatrix(hingeBone, tubes)
end

local function SetupModel(entity, info)
	entity.hgHeadBone = entity:LookupBone("ValveBiped.Bip01_Head1")
	entity.hgHingeBone = entity:LookupBone("j_nvg")

	if !entity.hgHeadBone or !entity.hgHingeBone then return false end

	-- у отключаемых частей вариант 1 — пустой
	for _, group in ipairs(entity:GetBodyGroups()) do
		local bKeep = group.name:find("^NVG") or (info.helmet and group.name == "Helmet")

		if group.num > 1 then
			entity:SetBodygroup(group.id, bKeep and 0 or 1)
		end
	end

	for i, path in ipairs(entity:GetMaterials()) do
		if i > 32 then break end -- больше движок не умеет, дальше только снаряжение тела

		local name = string.GetFileFromFilename(path)

		if !nvgParts[name] and !(info.helmet and helmetParts[name]) then
			entity:SetSubMaterial(i - 1, HIDDEN)
		end
	end

	entity:AddCallback("BuildBonePositions", BuildBones)

	return true
end

local models = {}

local function GetModel(id)
	local info = PLUGIN.headItems[id]

	if !info or models[id] == false then return end

	if !IsValid(models[id]) then
		models[id] = false

		if !file.Exists(PLUGIN.nvgModel, "GAME") then return end

		local model = ClientsideModel(PLUGIN.nvgModel, RENDERGROUP_OPAQUE)

		if !IsValid(model) then return end

		model:SetNoDraw(true)

		if !SetupModel(model, info) then
			model:Remove()
			return
		end

		models[id] = model
	end

	return models[id], info
end

local function DrawModel(model, matrix, lower, shift)
	model.hgShift = shift
	model.hgMatrix = matrix
	model.hgLower = lower

	model:SetPos(matrix:GetTranslation()) -- освещение берётся отсюда
	model:InvalidateBoneCache()
	model:SetupBones()
	model:DrawModel()
end

-- насколько прибор на ремне сдвинут от заводского места, чтобы касаться лба (оси кости головы)
function PLUGIN:GetNVGShift(entity, info, eyesPos)
	if !info.strap then return vector_origin end

	return self:GetStrap(entity, eyesPos).front - (mountPoint - ghostEyes) * info.scale
end

-- глаза относительно кости головы: у разных лиц они на разной высоте
function PLUGIN:GetEyes(entity, pos, ang)
	local attachment = entity:LookupAttachment("eyes")
	local eyes = attachment and attachment > 0 and entity:GetAttachment(attachment)

	return eyes and WorldToLocal(eyes.Pos, eyes.Ang, pos, ang) or defaultEyes
end

-- offset — сдвиг, если прибор ещё в руках; bPanel — рисуем в меню, а не в мире
function PLUGIN:DrawNVGOn(entity, id, offset, lower, bPanel)
	local bone = entity:LookupBone("ValveBiped.Bip01_Head1")
	local boneMatrix = bone and entity:GetBoneMatrix(bone)

	if !boneMatrix then return end

	local pos, ang = boneMatrix:GetTranslation(), boneMatrix:GetAngles()

	-- камера внутри головы
	if entity == LocalPlayer() and EyePos():DistToSqr(pos) < 144 then return end

	local model, info = GetModel(id)

	if !model then return end

	local eyesPos = self:GetEyes(entity, pos, ang)
	local shift = self:GetNVGShift(entity, info, eyesPos)
	local seat = info.strap and !offset and shift or nil

	local matrix = Matrix()
	matrix:SetTranslation(pos)
	matrix:SetAngles(ang)

	-- пока прибор в руках, ремней на голове нет
	if seat then
		self:DrawStrap(self:GetStrap(entity, eyesPos), matrix, eyesPos, bPanel)
	end

	if offset then
		-- вперёд, влево, вверх -> оси кости головы
		shift = shift + Vector(offset.z, -offset.x, -offset.y)
	end

	matrix:Translate(eyesPos + shift + info.pos)
	matrix:Rotate(info.ang)
	matrix:Scale(Vector(info.scale, info.scale, info.scale))
	matrix:Translate(-ghostEyes)

	DrawModel(model, matrix, lower, seat)
end

-- на голове
hook.Add("PostPlayerDraw", "ixHeadgearNVG", function(client)
	local id, offset = PLUGIN:GetWorldItem(client, "hgHead", PLUGIN.headItems)

	if !id then return end

	-- опускается и поднимается плавно, у каждого игрока своё положение
	local time = CurTime()
	local delta = math.Clamp(time - (client.hgLowerTime or time), 0, 0.1)
	client.hgLowerTime = time
	client.hgLower = math.Approach(client.hgLower or 0, client:GetNetVar("hgNVG", false) and 1 or 0, delta * 3)

	PLUGIN:DrawNVGOn(client, id, offset, client.hgLower)
end)

-- прибор сам по себе: лицом вперёд, серединой в начале координат
local function GetStandMatrix(info)
	local matrix = Matrix({
		{0, -1, 0, 0},
		{0, 0, -1, 0},
		{1, 0, 0, 0},
		{0, 0, 0, 1}
	})
	matrix:Translate(-info.center)

	return matrix
end

-- в руках от первого лица. pos, ang — глаза, offset — сдвиг: вперёд, влево, вверх
function PLUGIN:DrawNVGAt(id, pos, ang, offset)
	local model, info = GetModel(id)

	if !model then return end

	local matrix = Matrix()
	matrix:SetTranslation(pos)
	matrix:SetAngles(ang)
	matrix:Translate(offset)

	matrix = matrix * Matrix({
		{0, -1, 0, 0},
		{0, 0, -1, 0},
		{1, 0, 0, 0},
		{0, 0, 0, 1}
	})
	matrix:Scale(Vector(info.scale, info.scale, info.scale))
	matrix:Translate(-ghostEyes)

	DrawModel(model, matrix, 0)
end

-- иконка в инвентаре
function PLUGIN:LayoutNVGIcon(id, entity)
	local info = self.headItems[id]

	if !info or entity.hgMatrix or entity:GetModel() != self.nvgModel then return end

	if SetupModel(entity, info) then
		entity.hgMatrix = GetStandMatrix(info)
		entity.hgLower = 0
		entity:InvalidateBoneCache()
	end
end

-- вещь на земле
function PLUGIN:DrawNVGEntity(id, entity)
	local model, info = GetModel(id)

	if !model then return end

	DrawModel(model, entity:GetWorldTransformMatrix() * GetStandMatrix(info), 0)
end
