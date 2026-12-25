local PLUGIN = PLUGIN

--[[---------------------------------------------------------------------------
	Ремни ПНВ: один вокруг головы, второй через макушку. Форма снимается с головы
	персонажа вместе с причёской, поэтому ремень облегает любую голову.

	Система координат здесь: x — вперёд, y — влево, z — вверх, ноль — глаза.
---------------------------------------------------------------------------]]--

local HEAD = "ValveBiped.Bip01_Head1"
local RING, ARC = 32, 16     -- сегментов вокруг головы и через макушку
local HEIGHT, SLOPE = 1, 0.22 -- высота ремня над глазами и наклон к затылку
local HALF = 0.4             -- половина ширины ремня
local GAP = 0.08             -- зазор, чтобы ремень не тонул в волосах

local material = Material("ixheadgear/strap.png", "noclamp smooth mips nocull")
local cache = {}

local function GetBodygroupMask(entity)
	local mask, base = 0, 1

	for _, group in ipairs(entity:GetBodyGroups() or {}) do
		mask = mask + entity:GetBodygroup(group.id) * base
		base = base * math.max(group.num, 1)
	end

	return mask
end

-- из чего состоит голова: сам персонаж и навешенные на него лицо, волосы, одежда
local function GetParts(client)
	local parts = {client}

	for _, part in pairs(client.model_parts or {}) do
		if IsValid(part) and !part:GetNoDraw() then
			parts[#parts + 1] = part
		end
	end

	return parts
end

-- отрезки треугольников головы, которые проходят рядом с ремнями
local function CollectPoints(entity, eyesPos, points)
	local head = entity:LookupBone(HEAD)

	if !head or util.IsValidModel(entity:GetModel()) == false then return end

	local meshes, binds = util.GetModelMeshes(entity:GetModel(), 0, GetBodygroupMask(entity))
	local bind = binds and binds[head] and binds[head].matrix

	if !meshes or !bind then return end

	-- кости лица — дети головы
	local isHead = {}

	for id, data in pairs(binds) do
		local current, steps = id, 0

		while current and current >= 0 and steps < 64 do
			if current == head then
				isHead[id] = true
				break
			end

			current = binds[current] and binds[current].parent
			steps = steps + 1
		end
	end

	local toHead

	for _, mesh in ipairs(meshes) do
		local verts = mesh.triangles
		local converted = {}

		for i, vertex in ipairs(verts) do
			local weight = vertex.weights and vertex.weights[1]

			if weight and isHead[weight.bone] then
				-- матрица может быть и прямой, и обратной: голова должна оказаться возле нуля
				if !toHead then
					local inverse = bind:GetInverse()

					toHead = bind

					if inverse and (inverse * vertex.pos):LengthSqr() < (bind * vertex.pos):LengthSqr() then
						toHead = inverse
					end
				end

				local p = toHead * vertex.pos - eyesPos
				converted[i] = Vector(-p.y, -p.z, p.x)
			end
		end

		for i = 1, #verts - 2, 3 do
			local a, b, c = converted[i], converted[i + 1], converted[i + 2]

			if a and b and c and math.max(a.z, b.z, c.z) > 0.5 then
				for k = 0, 3 do
					local t = k / 4

					points[#points + 1] = LerpVector(t, a, b)
					points[#points + 1] = LerpVector(t, b, c)
					points[#points + 1] = LerpVector(t, c, a)
				end
			end
		end
	end
end

-- заполняет пропуски и сглаживает: ремень натянут и не проваливается в ямки
local function Smooth(radii, count, bClosed, default)
	local function Get(i)
		if bClosed then
			i = i % count
		end

		return radii[i]
	end

	for i = 0, count - 1 do
		if radii[i] then continue end

		local left, right

		for step = 1, count do
			left = left or (Get(i - step) and {Get(i - step), step})
			right = right or (Get(i + step) and {Get(i + step), step})
		end

		if left and right then
			radii[i] = Lerp(left[2] / (left[2] + right[2]), left[1], right[1])
		else
			radii[i] = left and left[1] or right and right[1] or default
		end
	end

	for _ = 1, 4 do
		for i = 0, count - 1 do
			local left, right = Get(i - 1), Get(i + 1)

			if left and right then
				radii[i] = math.max(radii[i], (left + right) * 0.5)
			end
		end
	end
end

local function BuildStrap(client, eyesPos)
	local points = {}

	for _, part in ipairs(GetParts(client)) do
		CollectPoints(part, eyesPos, points)
	end

	-- середина головы на высоте ремня
	local min, max = 0, 0

	for _, p in ipairs(points) do
		if math.abs(p.z - (HEIGHT + SLOPE * p.x)) < 0.5 and math.abs(p.y) < 1.5 then
			min, max = math.min(min, p.x), math.max(max, p.x)
		end
	end

	if min > -4 or min < -13 then min = -8.4 end
	if max > 3 then max = 0.3 end

	local center = (min + max) * 0.5
	local centerZ = HEIGHT + SLOPE * center
	local low, high, top = {}, {}, {}

	for _, p in ipairs(points) do
		local x, y = p.x - center, p.y
		local height = p.z - (HEIGHT + SLOPE * p.x)

		if math.abs(height) < HALF * 2 then
			local radius = math.sqrt(x * x + y * y)

			if radius > 2 and radius < 8 then
				local i = math.Round(math.atan2(y, x) / (2 * math.pi) * RING) % RING

				if height < HALF * 0.25 then low[i] = math.max(low[i] or 0, radius) end
				if height > -HALF * 0.25 then high[i] = math.max(high[i] or 0, radius) end
			end
		end

		if math.abs(y) < HALF * 2.5 and p.z > centerZ then
			local z = p.z - centerZ
			local radius = math.sqrt(x * x + z * z)

			if radius > 1.5 and radius < 8 then
				local i = math.Round(math.atan2(z, x) / math.pi * ARC)

				top[i] = math.max(top[i] or 0, radius)
			end
		end
	end

	Smooth(low, RING, true, 4.2)
	Smooth(high, RING, true, 4)
	Smooth(top, ARC + 1, false, 4.2)

	local strap = {ring = {}, arc = {}}

	for i = 0, RING do
		local angle = i / RING * 2 * math.pi
		local cos, sin = math.cos(angle), math.sin(angle)
		local r1, r2 = low[i % RING] + GAP, high[i % RING] + GAP
		local x1, x2 = center + cos * r1, center + cos * r2

		strap.ring[i] = {
			Vector(x1, sin * r1, HEIGHT + SLOPE * x1 - HALF),
			Vector(x2, sin * r2, HEIGHT + SLOPE * x2 + HALF),
			Vector(cos, sin, 0)
		}
	end

	for i = 0, ARC do
		local angle = i / ARC * math.pi
		local cos, sin = math.cos(angle), math.sin(angle)
		local radius = top[i] + GAP
		local x, z = center + cos * radius, centerZ + sin * radius

		strap.arc[i] = {
			Vector(x, -HALF, z),
			Vector(x, HALF, z),
			Vector(cos, 0, sin)
		}
	end

	-- точка на лбу, куда крепится прибор (в осях кости головы, от глаз)
	local front = (strap.ring[0][1] + strap.ring[0][2]) * 0.5
	strap.front = Vector(front.z, -front.x, 0)

	return strap
end

function PLUGIN:GetStrap(client, eyesPos)
	-- форма пересчитывается, когда меняется внешность
	local key = {}

	for _, part in ipairs(GetParts(client)) do
		key[#key + 1] = part:GetModel() .. GetBodygroupMask(part)
	end

	table.sort(key)
	key = table.concat(key, "|")

	if !cache[key] then
		cache[key] = BuildStrap(client, eyesPos)
	end

	return cache[key]
end

-- свет с шести сторон, как у обычных моделей
local function GetLighting(pos, bPanel)
	local light = {}

	for axis = 1, 3 do
		light[axis] = {}

		for _, sign in ipairs({1, -1}) do
			local normal = Vector(0, 0, 0)
			normal[axis] = sign
			light[axis][sign] = bPanel and Vector(0.4, 0.4, 0.4) or render.ComputeLighting(pos + normal * 8, normal)
		end
	end

	return light
end

local function GetColor(light, normal)
	local color = Vector(0, 0, 0)

	for axis = 1, 3 do
		color = color + light[axis][normal[axis] >= 0 and 1 or -1] * normal[axis] ^ 2
	end

	return math.Clamp(math.max(color.x, 0) ^ 0.4545, 0, 1) * 255,
		math.Clamp(math.max(color.y, 0) ^ 0.4545, 0, 1) * 255,
		math.Clamp(math.max(color.z, 0) ^ 0.4545, 0, 1) * 255
end

local function DrawBand(points, count, matrix, light)
	local world = {}

	for i = 0, count do
		local p = points[i]
		local normal = matrix:GetAngles()
		normal = normal:Forward() * p[3].x + normal:Right() * -p[3].y + normal:Up() * p[3].z

		local r, g, b = GetColor(light, normal)

		world[i] = {matrix * p[1], matrix * p[2], normal, r, g, b}
	end

	mesh.Begin(MATERIAL_QUADS, count)

	for i = 0, count - 1 do
		local a, b = world[i], world[i + 1]

		for _, v in ipairs({{a, 1, i, 1}, {a, 2, i, 0}, {b, 2, i + 1, 0}, {b, 1, i + 1, 1}}) do
			local side = v[1]

			mesh.Position(side[v[2]])
			mesh.Normal(side[3])
			mesh.TexCoord(0, v[3], v[4])
			mesh.Color(side[4], side[5], side[6], 255)
			mesh.AdvanceVertex()
		end
	end

	mesh.End()
end

-- headMatrix — кость головы
function PLUGIN:DrawStrap(strap, headMatrix, eyesPos, bPanel)
	local matrix = Matrix(headMatrix)
	matrix:Translate(eyesPos)

	-- оси кости головы -> вперёд, влево, вверх
	matrix = matrix * Matrix({
		{0, 0, 1, 0},
		{-1, 0, 0, 0},
		{0, -1, 0, 0},
		{0, 0, 0, 1}
	})

	local light = GetLighting(matrix:GetTranslation(), bPanel)

	render.SetMaterial(material)
	DrawBand(strap.ring, RING, matrix, light)
	DrawBand(strap.arc, ARC, matrix, light)
end
