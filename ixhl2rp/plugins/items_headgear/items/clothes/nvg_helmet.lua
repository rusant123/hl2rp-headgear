local PLUGIN = PLUGIN
local MODEL = "models/bread/cod/characters/141/ghost_capture_or_kill.mdl"

ITEM.name = "item.nvg_helmet"
ITEM.description = "item.nvg_helmet.desc"
ITEM.model = Model("models/props_se/camera_lens001a.mdl") -- тело предмета на земле, само не видно
ITEM.width = 2
ITEM.height = 2
ITEM.rarity = 2
ITEM.equip_inv = 'head'
ITEM.equip_slot = nil
ITEM.isNVG = true
ITEM.contraband = true

-- аддона с моделью нет — остаётся обычная модель-заглушка
if file.Exists(MODEL, "GAME") then
	ITEM.icon_model = MODEL
	ITEM.iconCam = {
		pos = Vector(60, -45, 20),
		ang = Angle(14.93, 143.13, 0),
		fov = 13,
	}

	function ITEM:GetMaterial(entity)
		return IsValid(entity) and "ixheadgear/hidden" or nil
	end

	function ITEM:LayoutIcon(panel, entity)
		PLUGIN:LayoutNVGIcon(self.uniqueID, entity)
	end

	function ITEM:DrawEntity(entity)
		PLUGIN:DrawNVGEntity(self.uniqueID, entity)
	end
end
