local PLUGIN = PLUGIN

--[[---------------------------------------------------------------------------
	Мрачная атмосфера: мир темнее и бледнее, тёмный туман вдали, затемнённые края экрана.
	Сервер включает/выключает её настройкой survivalAtmosphere,
	а каждый игрок может ослабить эффект у себя: F1 → Настройки → «Выживание».
---------------------------------------------------------------------------]]--

ix.option.Add("survivalDarkness", ix.type.number, 70, {
	category = "optcat.survival", min = 0, max = 100, decimals = 0
})

-- сила эффекта от 0 до 1 (0 — выключено)
local function GetStrength()
	-- в приборе ночного видения (плагин items_headgear) мир не затемняем
	if ix.nvgActive then return 0 end

	if !ix.config.Get("survivalAtmosphere", true) then
		return 0
	end

	return math.Clamp((ix.option.Get("survivalDarkness", 70) or 0) / 100, 0, 1)
end

local colorModify = {
	["$pp_colour_addr"] = 0,
	["$pp_colour_addg"] = 0,
	["$pp_colour_addb"] = 0,
	["$pp_colour_brightness"] = 0,
	["$pp_colour_contrast"] = 1,
	["$pp_colour_colour"] = 1,
	["$pp_colour_mulr"] = 0,
	["$pp_colour_mulg"] = 0,
	["$pp_colour_mulb"] = 0
}

local gradientUp = Material("gui/gradient_up")
local gradientDown = Material("gui/gradient_down")
local gradientLeft = Material("gui/gradient")

hook.Add("RenderScreenspaceEffects", "ixSurvivalAtmosphere", function()
	local strength = GetStrength()

	if strength <= 0 then return end

	-- темнее, контрастнее, почти без цвета, с лёгким холодным оттенком
	colorModify["$pp_colour_brightness"] = -0.06 * strength
	colorModify["$pp_colour_contrast"] = 1 + 0.12 * strength
	colorModify["$pp_colour_colour"] = 1 - 0.5 * strength
	colorModify["$pp_colour_addb"] = 0.006 * strength

	DrawColorModify(colorModify)

	-- края экрана уходят в темноту (виньетка)
	local w, h = ScrW(), ScrH()
	local alpha = 235 * strength

	cam.Start2D()
		surface.SetDrawColor(0, 0, 0, alpha)

		surface.SetMaterial(gradientDown)
		surface.DrawTexturedRect(0, 0, w, h * 0.3)

		surface.SetMaterial(gradientUp)
		surface.DrawTexturedRect(0, h * 0.7, w, h * 0.3)

		surface.SetMaterial(gradientLeft)
		surface.DrawTexturedRect(0, 0, w * 0.25, h)
		surface.DrawTexturedRectUV(w * 0.75, 0, w * 0.25, h, 1, 0, 0, 1)
	cam.End2D()
end)

-- тёмный туман: дальние предметы растворяются в черноте
local fogColor = {r = 14, g = 15, b = 17}

local function SetupFog(scale)
	local strength = GetStrength()

	-- карта на столе рисует мир сверху — туман её бы закрыл
	if strength <= 0 or PLUGIN.renderingMap then return end

	-- на сервере стоит StormFox2: туманом управляет его погода, не перебиваем её
	if StormFox2 then return end

	scale = scale or 1

	render.FogMode(MATERIAL_FOG_LINEAR)
	render.FogStart(Lerp(strength, 1200, 250) * scale)
	render.FogEnd(Lerp(strength, 6000, 3000) * scale)
	render.FogMaxDensity(0.8 * strength)
	render.FogColor(fogColor.r, fogColor.g, fogColor.b)

	return true
end

hook.Add("SetupWorldFog", "ixSurvivalAtmosphere", function()
	return SetupFog(1)
end)

hook.Add("SetupSkyboxFog", "ixSurvivalAtmosphere", function(scale)
	return SetupFog(scale)
end)
