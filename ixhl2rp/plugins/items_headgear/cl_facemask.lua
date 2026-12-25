local PLUGIN = PLUGIN

--[[---------------------------------------------------------------------------
	Маска на лице (видят другие игроки и сам игрок от третьего лица)
---------------------------------------------------------------------------]]--

local models = {}

local function GetMaskModel(path)
	if !IsValid(models[path]) then
		models[path] = ClientsideModel(path, RENDERGROUP_OPAQUE)

		if IsValid(models[path]) then
			models[path]:SetNoDraw(true)
		end
	end

	return models[path]
end

-- pos, ang — положение глаз
function PLUGIN:DrawMaskAt(id, eyePos, eyeAng, offset)
	local info = self.masks[id]
	local model = info and info.model and GetMaskModel(info.model)

	if !IsValid(model) then return end

	local pos, ang = LocalToWorld(info.pos * info.scale + (offset or vector_origin), info.ang, eyePos, eyeAng)

	model:SetModelScale(info.scale, 0)
	model:SetRenderOrigin(pos)
	model:SetRenderAngles(ang)
	model:SetupBones()
	model:DrawModel()
end

hook.Add("PostPlayerDraw", "ixHeadgear", function(client)
	-- пока маску надевают или снимают, она в руках
	local id, offset = PLUGIN:GetWorldItem(client, "hgMask", PLUGIN.masks)

	if !id then return end

	local attachment = client:LookupAttachment("eyes")
	local eyes = attachment and attachment > 0 and client:GetAttachment(attachment)

	if !eyes then return end

	-- камера внутри головы: маска закрыла бы весь экран
	if client == LocalPlayer() and EyePos():DistToSqr(eyes.Pos) < 100 then return end

	PLUGIN:DrawMaskAt(id, eyes.Pos, eyes.Ang, offset)
end)

--[[---------------------------------------------------------------------------
	Подгонка маски: встать от третьего лица в маске, ввести в консоль ix_headgear_tune,
	подвигать ползунки. «Скопировать» кладёт готовые числа в буфер обмена.
	Меняет картинку только у себя, до перезахода.
---------------------------------------------------------------------------]]--

concommand.Add("ix_headgear_tune", function()
	-- надеты и маска, и ПНВ — сначала правим ПНВ
	local maskID = LocalPlayer():GetNetVar("hgHead", "")
	local info = PLUGIN.headItems[maskID]

	if !info then
		maskID = LocalPlayer():GetNetVar("hgMask", "")
		info = PLUGIN.masks[maskID]
	end

	local bHead = PLUGIN.headItems[maskID] != nil

	if !info then
		LocalPlayer():ChatPrint("Сначала наденьте маску или ПНВ.")
		return
	end

	if IsValid(PLUGIN.tunePanel) then PLUGIN.tunePanel:Remove() end

	local frame = vgui.Create("DFrame")
	frame:SetTitle("Подгонка: " .. maskID)
	frame:SetSize(380, 330)
	frame:SetPos(20, ScrH() * 0.5 - 165)
	frame:MakePopup()

	PLUGIN.tunePanel = frame

	local function AddSlider(text, min, max, get, set)
		local slider = frame:Add("DNumSlider")
		slider:Dock(TOP)
		slider:SetText(text)
		slider:SetMinMax(min, max)
		slider:SetDecimals(2)
		slider:SetValue(get())
		slider.OnValueChanged = function(_, value) set(value) end
	end

	for _, v in ipairs(bHead and {{"Вверх", "x"}, {"Назад", "y"}, {"Вбок", "z"}} or {{"Вперёд", "x"}, {"Влево", "y"}, {"Вверх", "z"}}) do
		AddSlider(v[1], -15, 15, function() return info.pos[v[2]] end, function(value) info.pos[v[2]] = value end)
	end

	for _, v in ipairs({{"Наклон", "p"}, {"Поворот", "y"}, {"Крен", "r"}}) do
		AddSlider(v[1], -180, 180, function() return info.ang[v[2]] end, function(value) info.ang[v[2]] = value end)
	end

	AddSlider("Размер", 0.5, 1.5, function() return info.scale end, function(value) info.scale = value end)

	local button = frame:Add("DButton")
	button:Dock(BOTTOM)
	button:SetText("Скопировать числа")
	button.DoClick = function()
		local text = string.format("%s: pos = Vector(%.2f, %.2f, %.2f), ang = Angle(%.1f, %.1f, %.1f), scale = %.2f",
			maskID, info.pos.x, info.pos.y, info.pos.z, info.ang.p, info.ang.y, info.ang.r, info.scale)

		SetClipboardText(text)
		LocalPlayer():ChatPrint(text)
	end
end)
