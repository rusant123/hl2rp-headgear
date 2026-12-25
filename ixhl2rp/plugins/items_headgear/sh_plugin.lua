local PLUGIN = PLUGIN

PLUGIN.name = "Headgear"
PLUGIN.author = "Rusant & Claude"
PLUGIN.description = "Противогазы и ПНВ: оверлей, дыхание, анимация надевания, маска на лице."

ix.Net:AddPlayerVar("hgMask", false, nil, ix.Net.Type.String) -- uniqueID надетой маски (видят все)
ix.Net:AddPlayerVar("hgNVG", false, nil, ix.Net.Type.Bool)    -- включён ли ПНВ (другие видят, что он опущен на глаза)
ix.Net:AddPlayerVar("hgHead", false, nil, ix.Net.Type.String) -- uniqueID надетого ПНВ

--[[---------------------------------------------------------------------------
	Маски
	overlay - что видно на экране (nil — глаза не закрыты)
	anim    - какая анимация надевания (см. PLUGIN.anims)
	model   - модель на лице, pos/ang/scale — её место относительно глаз:
	          вперёд, влево, вверх. Подгоняется в игре командой ix_headgear_tune.
---------------------------------------------------------------------------]]--

PLUGIN.masks = {
	gasmask_standard = {
		overlay = "ixhl2rp/masks/metro/metromask1",
		anim = "mask",
		model = "models/autonomouscitizen/tlsor/props/face_gasmask2.mdl",
		pos = Vector(2.3, 0, -5.9), ang = Angle(0, 0, 0), scale = 1,
		-- хват левой руки, правая — зеркально: где ладонь касается предмета, куда смотрят
		-- пальцы и ладонь, насколько согнуты пальцы
		hands = {pos = Vector(-1.8, 4, -2.8), fingers = Vector(0.35, -0.08, 0.93), palm = Vector(0, -1, 0), curl = 22}
	},
	gasmask_m40 = {
		overlay = "ixhl2rp/masks/metro/metromask1",
		anim = "mask",
		model = "models/autonomous/africa/items/prop_face_gasmask_m40.mdl",
		pos = Vector(-5, 0.1, -6.2), ang = Angle(0, 0, 0), scale = 1,
		hands = {pos = Vector(-1.8, 3.7, -2.8), fingers = Vector(0.35, -0.08, 0.93), palm = Vector(0, -1, 0), curl = 22}
	},
	gasmask_early = {
		anim = "item",
		model = "models/autonomous/africa/items/prop_face_respirator.mdl",
		pos = Vector(-1.9, 0, -4.4), ang = Angle(0, 0, 0), scale = 1,
		hands = {pos = Vector(0, 3.6, -4.6), fingers = Vector(0.9, 0, 0.4), palm = Vector(0, -1, 0), curl = 40}
	},
}

--[[---------------------------------------------------------------------------
	Анимации от первого лица
	steps - последовательности модели и их длина в секундах
	peak  - момент, когда маска закрывает лицо (экран темнеет, оверлей появляется или пропадает)
	fade  - насколько темнеет экран (0..1)
---------------------------------------------------------------------------]]--

PLUGIN.anims = {
	mask = {
		model = "models/gmod4phun/c_contagion_gasmask.mdl",
		fade = 1,
		on = {steps = {{"draw", 0.53}, {"put_on", 1.86}}, peak = 1.85},
		off = {steps = {{"take_off", 1.36}, {"holster", 0.53}}, peak = 0.3},
	},
	item = { -- респиратор и ПНВ: руки ведём сами (cl_thirdperson.lua)
		fade = 0.6,
		on = {steps = {{"arms", 2.4}}, peak = 1.45},
		off = {steps = {{"arms", 2}}, peak = 0.8},
	},
}

PLUGIN.nvgKey = KEY_L

--[[---------------------------------------------------------------------------
	ПНВ на голове. Модель берётся прямо из аддона Ghost (Мастерская, 2882323199),
	всё лишнее от бойца прячется. Аддон должен быть у всех игроков.
	pos (вверх, назад, вбок), ang, scale - посадка относительно глаз, подгонка: ix_headgear_tune
	center - середина предмета для иконки и вещи на земле
---------------------------------------------------------------------------]]--

PLUGIN.nvgModel = "models/bread/cod/characters/141/ghost_capture_or_kill.mdl"

PLUGIN.headItems = {
	nvg = {
		anim = "item",
		strap = true, -- держится на ремнях, место на лбу находится само (cl_strap.lua)
		pos = Vector(0, 0, 0), ang = Angle(0, 0, 0), scale = 1.05,
		center = Vector(9, -5.4, 0),
		hands = {pos = Vector(1.5, 4.9, 5.8), fingers = Vector(0.85, 0, 0.5), palm = Vector(0, -1, 0), curl = 45}
	},
	nvg_helmet = {
		anim = "item",
		helmet = true,
		pos = Vector(0, 0, 0), ang = Angle(0, 0, 0), scale = 1.12,
		center = Vector(5, -1.5, 0),
		hands = {pos = Vector(-1.5, 5.2, 2), fingers = Vector(-0.15, -0.25, 0.95), palm = Vector(0, -1, 0), curl = 25}
	},
}

function PLUGIN:GetAnimLength(name, bOn)
	local anim = self.anims[name]

	if !anim then return 0 end

	local length = 0

	for _, step in ipairs((bOn and anim.on or anim.off).steps) do
		length = length + step[2]
	end

	return length
end

-- Пока руки заняты маской, стрелять и перезаряжаться нельзя
function PLUGIN:StartCommand(client, cmd)
	if (client.hgBusyUntil or 0) > CurTime() then
		cmd:RemoveKey(IN_ATTACK)
		cmd:RemoveKey(IN_ATTACK2)
		cmd:RemoveKey(IN_RELOAD)
	end
end

ix.util.Include("sv_plugin.lua")
ix.util.Include("cl_plugin.lua")
ix.util.Include("cl_breath.lua")
ix.util.Include("cl_nvg.lua")
ix.util.Include("cl_nvgmodel.lua")
ix.util.Include("cl_facemask.lua")
ix.util.Include("cl_strap.lua")
ix.util.Include("cl_thirdperson.lua")
ix.util.Include("cl_menu.lua")
