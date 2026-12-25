local PLUGIN = PLUGIN

--[[---------------------------------------------------------------------------
	Надевание и снятие, как его видят со стороны. Готовой анимации в моделях нет,
	поэтому руки ведём сами: берём предмет у груди, подносим к лицу, затягиваем
	ремни на затылке. Снятие — то же самое в обратную сторону.

	Все точки: вперёд, влево, вверх от глаз, x — ход надевания от 0 до 1.
---------------------------------------------------------------------------]]--

-- где предмет относительно своего места на голове
local facePath = {
	{0.12, Vector(5, 0, -19)},
	{0.26, Vector(9, 0, -8)},
	{0.45, Vector(7, 0, -1)},
	{0.62, Vector(0, 0, 0)},
}

-- шлем опускаем сверху
local helmetPath = {
	{0.12, Vector(6, 0, -19)},
	{0.26, Vector(14, 0, -10)},
	{0.42, Vector(11, 0, 5)},
	{0.53, Vector(0.5, 0, 5)},
	{0.62, Vector(0, 0, 0)},
}

local ITEM_VISIBLE, ITEM_WORN = 0.12, 0.62

-- Позы левой руки, правая — зеркально. pos — где ладонь касается предмета или головы,
-- fingers — куда смотрят пальцы, palm — куда смотрит ладонь.
local BACK = { -- затягиваем ремни на затылке
	pos = Vector(-6, 4.3, 0.5), fingers = Vector(-0.5, -0.8, 0.25), palm = Vector(0.8, -0.5, 0), curl = 18
}
local CHIN = { -- застёгиваем шлем под подбородком
	pos = Vector(1, 1.8, -6.8), fingers = Vector(0.1, -0.9, 0.35), palm = Vector(-0.2, 0.3, 0.95), curl = 25
}
local AWAY = { -- отводим руки, не задевая голову
	pos = Vector(5, 9, -11), fingers = Vector(0.8, 0.2, -0.1), palm = Vector(0, -1, -0.2), curl = 15
}

local PALM_LENGTH, PALM_WIDTH = 3, 0.9 -- от запястья до середины ладони и толщина ладони

local function Ease(value)
	value = math.Clamp(value, 0, 1)

	return value * value * (3 - 2 * value)
end

local function Follow(path, x)
	if x <= path[1][1] then return path[1][2] end

	for i = 2, #path do
		local a, b = path[i - 1], path[i]

		if x <= b[1] then
			return LerpVector(Ease((x - a[1]) / (b[1] - a[1])), a[2], b[2])
		end
	end

	return path[#path][2]
end

-- ход надевания 0..1, nil — анимации нет
local function GetProgress(client)
	local anim = client.hgAnim

	if !anim then return end

	-- стоп-кадр для подгонки
	if anim.frozen then return anim.frozen, anim end

	local time = (CurTime() - anim.start) / anim.length

	if time >= 1 then return end

	return anim.bOn and time or 1 - time, anim
end

-- что рисовать в слоте: id предмета и сдвиг, если он ещё в руках
function PLUGIN:GetWorldItem(client, var, list)
	local x, anim = GetProgress(client)

	if x and list[anim.itemID] then
		if x < ITEM_VISIBLE then return end

		return anim.itemID, x < ITEM_WORN and Follow(anim.item.helmet and helmetPath or facePath, x) or nil
	end

	local id = client:GetNetVar(var, "")

	return list[id] and id or nil
end

local function Blend(a, b, t, bulge)
	local pos = LerpVector(t, a.pos, b.pos)

	-- руки обходят голову сбоку
	pos.y = pos.y + math.sin(t * math.pi) * bulge

	return {
		pos = pos,
		fingers = LerpVector(t, a.fingers, b.fingers),
		palm = LerpVector(t, a.palm, b.palm),
		curl = Lerp(t, a.curl, b.curl)
	}
end

local function GetPose(x, item, seat, offset)
	local grip = item.hands
	local hold = {
		pos = grip.pos + seat + offset,
		fingers = grip.fingers, palm = grip.palm, curl = grip.curl
	}

	if x < 0.64 then return hold end

	local finish = item.helmet and CHIN or BACK

	if x < 0.78 then
		return Blend(hold, finish, Ease((x - 0.64) / 0.14), 2.5)
	end

	-- подтягивает ремни короткими рывками
	if x < 0.86 then
		local pose = Blend(finish, finish, 0, 0)
		pose.pos = pose.pos - pose.palm * math.abs(math.sin((x - 0.78) / 0.08 * math.pi * 2)) * 0.5

		return pose
	end

	return Blend(finish, AWAY, Ease((x - 0.86) / 0.09), 4)
end

local arms, manipulated = {}, {}

for _, side in ipairs({"L", "R"}) do
	local prefix = "ValveBiped.Bip01_" .. side .. "_"
	local arm = {
		sign = side == "L" and 1 or -1,
		fingers = {},
		prefix .. "UpperArm", prefix .. "Forearm", prefix .. "Hand"
	}

	for finger = 1, 4 do
		arm.fingers[finger] = {
			prefix .. "Finger" .. finger, prefix .. "Finger" .. finger .. "1", prefix .. "Finger" .. finger .. "2"
		}

		table.Add(manipulated, arm.fingers[finger])
	end

	for i = 1, 3 do
		manipulated[#manipulated + 1] = arm[i]
	end

	arms[#arms + 1] = arm
end

local function ResetArms(client)
	for _, name in ipairs(manipulated) do
		local bone = client:LookupBone(name)

		if bone then
			client:ManipulateBoneAngles(bone, angle_zero)
		end
	end
end

local function StopWorldAnim(client)
	if !client.hgAnim then return end

	ResetArms(client)

	local weapon = client.hgAnim.weapon

	if IsValid(weapon) then
		weapon:SetNoDraw(false)
	end

	client.hgAnim = nil
end

function PLUGIN:StartWorldAnim(client, itemID, bOn)
	StopWorldAnim(client)

	local item = self.masks[itemID] or self.headItems[itemID]
	local length = self:GetAnimLength(item.anim, bOn)
	local weapon = client:GetActiveWeapon()

	-- оружие в правой руке улетело бы к лицу
	if IsValid(weapon) and !weapon:GetNoDraw() then
		weapon:SetNoDraw(true)
	else
		weapon = nil
	end

	local anim = {
		itemID = itemID, bOn = bOn, start = CurTime(), length = length,
		item = item, weapon = weapon
	}

	client.hgAnim = anim

	timer.Simple(length + 0.05, function()
		if IsValid(client) and client.hgAnim == anim then
			StopWorldAnim(client)
		end
	end)
end

-- поворачивает кость кратчайшим путём так, чтобы она смотрела вдоль direction
local function Aim(angles, direction, weight)
	local forward = angles:Forward()
	local axis = forward:Cross(direction)
	local length = axis:Length()
	local result = Angle(angles)

	if length > 0.0001 then
		axis:Normalize()
		result:RotateAroundAxis(axis, math.deg(math.atan2(length, forward:Dot(direction))) * weight)
	end

	return result
end

local function Relative(angles, parent)
	local _, result = WorldToLocal(vector_origin, angles, vector_origin, parent)

	return result
end

local function Apply(angles, parent)
	local _, result = LocalToWorld(vector_origin, angles, vector_origin, parent)

	return result
end

-- на сколько градусов повернуть кисть вокруг пальцев, чтобы ладонь смотрела вдоль palm.
-- У кистей обеих рук x — вдоль пальцев, -y — ладонь.
local function GetTwist(angles, palm)
	local axis, current = angles:Forward(), angles:Right()

	palm = palm - axis * palm:Dot(axis)

	if palm:LengthSqr() < 0.0001 then return 0 end

	palm:Normalize()

	return math.deg(math.atan2(current:Cross(palm):Dot(axis), current:Dot(palm)))
end

-- сгибает пальцы: curl — угол первой фаланги к ладони, дальше сильнее
local joints = {0.6, 1.3, 1.8}

local function CurlFingers(client, arm, hand, curl, weight, result)
	local along, palm = hand:Forward(), hand:Right()
	local axis = along:Cross(palm)

	for _, finger in ipairs(arm.fingers) do
		local parent = 0

		for i, name in ipairs(finger) do
			local bone = client:LookupBone(name)
			local matrix = bone and client:GetBoneMatrix(bone)

			if !matrix then break end

			local raw = matrix:GetAngles()
			local direction = raw:Forward()
			local current = math.deg(math.atan2(direction:Dot(palm), direction:Dot(along)))
			local turn = math.NormalizeAngle(curl * joints[i] - current) * weight
			local new = Angle(raw)

			new:RotateAroundAxis(axis, turn - parent)
			parent = turn

			result[#result + 1] = {bone, Relative(new, raw)}
		end
	end
end

-- рука из трёх костей: плечо и локоть считаем по двум сторонам треугольника
local function SolveArm(client, arm, target, fingers, palm, curl, pole, weight, result)
	local ids, pos, ang = {}, {}, {}

	for i, name in ipairs(arm) do
		ids[i] = client:LookupBone(name)

		local matrix = ids[i] and client:GetBoneMatrix(ids[i])

		if !matrix then return end

		pos[i], ang[i] = matrix:GetTranslation(), matrix:GetAngles()
	end

	local upper, lower = pos[1]:Distance(pos[2]), pos[2]:Distance(pos[3])

	if upper < 1 or lower < 1 then return end

	local direction = target - pos[1]
	local distance = math.Clamp(direction:Length(), math.abs(upper - lower) + 0.5, (upper + lower) * 0.98)
	direction:Normalize()
	target = pos[1] + direction * distance

	local along = (upper * upper + distance * distance - lower * lower) / (2 * distance)
	local out = math.sqrt(math.max(upper * upper - along * along, 0))
	local bend = pole - direction * pole:Dot(direction)
	bend:Normalize()

	local elbow = pos[1] + direction * along + bend * out

	local newUpper = Aim(ang[1], (elbow - pos[1]):GetNormalized(), weight)
	local oldLower = Apply(Relative(ang[2], ang[1]), newUpper)
	local newLower = Aim(oldLower, (target - elbow):GetNormalized(), weight)
	local handLocal = Relative(ang[3], ang[2])

	-- половину поворота кисти берёт на себя предплечье, как у живой руки
	local twist = GetTwist(Aim(Apply(handLocal, newLower), fingers, 1), palm)
	newLower:RotateAroundAxis(newLower:Forward(), twist * 0.5 * weight)

	local oldHand = Apply(handLocal, newLower)
	local newHand = Aim(oldHand, fingers, weight)
	newHand:RotateAroundAxis(newHand:Forward(), GetTwist(newHand, palm) * weight)

	result[#result + 1] = {ids[1], Relative(newUpper, ang[1])}
	result[#result + 1] = {ids[2], Relative(newLower, oldLower)}
	result[#result + 1] = {ids[3], Relative(newHand, oldHand)}

	CurlFingers(client, arm, ang[3], curl, weight, result)
end

-- путь предмета от первого лица: середина предмета относительно глаз
local viewPath = {
	{0.05, Vector(9, 0, -22)},
	{0.24, Vector(14, 0, -3.5)},
	{0.38, Vector(13, 0, -2.5)},
	{0.60, Vector(0, 0, 0)},
}

-- ставит руки entity (игрока или рук от первого лица) в нужную позу
local function PoseArms(entity, x, pose, origin, axes, weight)
	local result = {}

	local function ToWorld(vector, sign)
		return axes.forward * vector.x + axes.left * vector.y * sign + axes.up * vector.z
	end

	for _, arm in ipairs(arms) do
		local fingers = ToWorld(pose.fingers, arm.sign):GetNormalized()
		local palm = ToWorld(pose.palm, arm.sign)
		palm = (palm - fingers * palm:Dot(fingers)):GetNormalized()

		-- от точки касания к запястью
		local wrist = origin + ToWorld(pose.pos, arm.sign) - fingers * PALM_LENGTH - palm * PALM_WIDTH
		local pole = axes.left * arm.sign * 0.5 - axes.up + axes.forward * 0.1

		SolveArm(entity, arm, wrist, fingers, palm, pose.curl, pole, weight, result)
	end

	for _, data in ipairs(result) do
		entity:ManipulateBoneAngles(data[1], data[2])
	end

	entity:InvalidateBoneCache()
	entity:SetupBones()
end

-- От первого лица. hands — копия рук персонажа, x — ход надевания 0..1
local VIEW_SHOULDERS = Vector(-1, 0, -10)

function PLUGIN:DrawViewArms(hands, itemID, x)
	-- руки уже за головой
	if x > 0.8 then return end

	local item = self.masks[itemID] or self.headItems[itemID]
	local pos, ang = EyePos(), EyeAngles()
	local grip = item.hands.pos
	local center = Follow(viewPath, x)

	-- чем ближе к лицу, тем точнее предмет встаёт на своё место
	local held = math.Clamp((0.60 - x) / 0.22, 0, 1)
	local offset = center - Vector(grip.x, 0, grip.z) * Ease(held)

	if item.helmet then
		offset = offset + Vector(3, 0, 5) * math.sin(Ease(held) * math.pi)
	end

	if IsValid(hands) then
		ResetArms(hands)
		hands:SetAngles(ang)
		hands:SetPos(pos)
		hands:InvalidateBoneCache()
		hands:SetupBones()

		-- плечи там же, где у персонажа
		local left = hands:GetBoneMatrix(hands:LookupBone(arms[1][1]) or 0)
		local right = hands:GetBoneMatrix(hands:LookupBone(arms[2][1]) or 0)

		if left and right then
			local middle = (left:GetTranslation() + right:GetTranslation()) * 0.5

			hands:SetPos(pos + LocalToWorld(VIEW_SHOULDERS, angle_zero, pos, ang) - middle)
			hands:InvalidateBoneCache()
			hands:SetupBones()
		end

		PoseArms(hands, x, GetPose(x, item, vector_origin, offset), pos, {
			forward = ang:Forward(), left = -ang:Right(), up = ang:Up()
		}, 1)

		hands:DrawModel()
	end

	if x >= 0.60 then return end

	if self.masks[itemID] then
		self:DrawMaskAt(itemID, pos, ang, offset)
	else
		self:DrawNVGAt(itemID, pos, ang, offset)
	end
end

hook.Add("PrePlayerDraw", "ixHeadgearAnim", function(client)
	local x, anim = GetProgress(client)

	if !x or anim.frame == FrameNumber() then return end

	anim.frame = FrameNumber()

	-- исходная поза без наших поворотов
	ResetArms(client)
	client:InvalidateBoneCache()
	client:SetupBones()

	local bone = client:LookupBone("ValveBiped.Bip01_Head1")
	local head = bone and client:GetBoneMatrix(bone)

	if !head then return end

	-- у кости головы x — вверх, -y — вперёд, -z — влево
	local ang = head:GetAngles()
	local up, forward, left = ang:Forward(), ang:Right(), -ang:Up()
	local attachment = client:LookupAttachment("eyes")
	local eyes = attachment and attachment > 0 and client:GetAttachment(attachment)
	local origin = eyes and eyes.Pos or head:GetTranslation() + up * 3.7 + forward * 4

	-- руки поднимаются в начале и опускаются в конце
	local weight = Ease(x / 0.14) * Ease((1 - x) / 0.1)
	local seat = vector_origin

	if anim.item.strap then
		local shift = PLUGIN:GetNVGShift(client, anim.item, PLUGIN:GetEyes(client, head:GetTranslation(), ang))

		seat = Vector(-shift.y, 0, shift.x)
	end

	local offset = Follow(anim.item.helmet and helmetPath or facePath, x)

	PoseArms(client, x, GetPose(x, anim.item, seat, offset), origin, {forward = forward, left = left, up = up}, weight)
end)
