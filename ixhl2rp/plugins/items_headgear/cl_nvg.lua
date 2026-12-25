local PLUGIN = PLUGIN

--[[---------------------------------------------------------------------------
	Прибор ночного видения: невидимая другим подсветка + зелёная картинка с шумом
---------------------------------------------------------------------------]]--

local LIGHT_DISTANCE = 2600

local colorModify = {
	["$pp_colour_addr"] = 0,
	["$pp_colour_addg"] = 0,
	["$pp_colour_addb"] = 0,
	["$pp_colour_brightness"] = 0.04,
	["$pp_colour_contrast"] = 1.5,
	["$pp_colour_colour"] = 0,
	["$pp_colour_mulr"] = 0,
	["$pp_colour_mulg"] = 0,
	["$pp_colour_mulb"] = 0
}

local vignette = Material("helix/gui/vignette.png")
local noise = CreateMaterial("ixHeadgearNoise", "UnlitGeneric", {
	["$basetexture"] = "vgui/grain",
	["$additive"] = 1,
	["$vertexcolor"] = 1,
	["$vertexalpha"] = 1,
})

local function RemoveLight()
	if IsValid(PLUGIN.nvgLight) then
		PLUGIN.nvgLight:Remove()
	end

	PLUGIN.nvgLight = nil
end

-- прибор работает только от первого лица и у живого персонажа
local function IsActive()
	local client = LocalPlayer()

	return IsValid(client) and client:GetCharacter() and client:Alive()
		and client:GetNetVar("hgNVG", false) and !client:ShouldDrawLocalPlayer()
end

hook.Add("Think", "ixHeadgearNVG", function()
	local bActive = IsActive() and true or false

	if bActive != (ix.nvgActive or false) then
		ix.nvgActive = bActive -- это же смотрит «мрачная атмосфера», чтобы не затемнять картинку

		if bActive then
			PLUGIN.nvgStart = CurTime()
			surface.PlaySound("hlw/memoryreplacement/nightvisionon.wav")
		end
	end

	if !bActive then
		RemoveLight()
		return
	end

	if !IsValid(PLUGIN.nvgLight) then
		local light = ProjectedTexture()

		light:SetTexture("effects/flashlight/soft")
		light:SetFOV(125)
		light:SetNearZ(24)
		light:SetFarZ(LIGHT_DISTANCE)
		light:SetBrightness(2)
		light:SetColor(color_white)
		light:SetEnableShadows(false)

		PLUGIN.nvgLight = light
	end

	PLUGIN.nvgLight:SetPos(LocalPlayer():EyePos())
	PLUGIN.nvgLight:SetAngles(LocalPlayer():EyeAngles())
	PLUGIN.nvgLight:Update()
end)

function PLUGIN:DrawNVG()
	if !ix.nvgActive then return end

	local w, h = ScrW(), ScrH()

	-- вспышка при включении: трубка «разгорается»
	local warmup = math.Clamp((CurTime() - (self.nvgStart or 0)) / 0.7, 0, 1)

	colorModify["$pp_colour_brightness"] = Lerp(warmup, 0.7, 0.04)

	DrawColorModify(colorModify)
	DrawBloom(0.6, 1.2, 8, 8, 2, 1, 1, 1, 1)

	cam.Start2D()
		-- умножаем чёрно-белую картинку на зелёный
		render.OverrideBlend(true, BLEND_DST_COLOR, BLEND_ZERO, BLENDFUNC_ADD)
			surface.SetDrawColor(70, 255, 100, 255)
			surface.DrawRect(0, 0, w, h)
		render.OverrideBlend(false)

		-- шум: каждый кадр сдвигаем текстуру случайно
		local u, v = math.random(), math.random()

		surface.SetMaterial(noise)
		surface.SetDrawColor(60, 160, 80, 22)
		surface.DrawTexturedRectUV(0, 0, w, h, u, v, u + w / 512, v + h / 512)

		-- тёмные края
		surface.SetMaterial(vignette)
		surface.SetDrawColor(0, 0, 0, 255)
		surface.DrawTexturedRect(0, 0, w, h)
		surface.DrawTexturedRect(0, 0, w, h)
	cam.End2D()
end

function PLUGIN:OnReloaded()
	RemoveLight()
end
