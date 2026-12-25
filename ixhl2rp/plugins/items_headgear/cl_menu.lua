local PLUGIN = PLUGIN

--[[---------------------------------------------------------------------------
	Маски и ПНВ в меню бодигрупп (правая кнопка по игроку или /CharEditBodygroup)
---------------------------------------------------------------------------]]--

local rows = {
	{slot = "mask", var = "hgMask", title = "headgear.mask", list = PLUGIN.masks},
	{slot = "head", var = "hgHead", title = "headgear.nvg", list = PLUGIN.headItems},
}

-- у игроков своё хранилище, у рэгдоллов и NPC — обычные сетевые переменные
function PLUGIN:GetHeadgear(entity, var)
	if entity:IsPlayer() then
		return entity:GetNetVar(var, "")
	end

	return entity:GetNW2String(var, "")
end

local function AddRow(panel, row)
	local options = {""}

	for id in SortedPairs(row.list) do
		options[#options + 1] = id
	end

	local box = panel.bodygroups:Add("DPanel")
	box:Dock(TOP)
	box:DockMargin(20, 20, 20, 0)
	box:SetHeight(50)

	local name = box:Add("DLabel")
	name:SetText(L(row.title))
	name:SetFont("ixMediumFont")
	name:Dock(LEFT)
	name:DockMargin(30, 0, 0, 0)
	name:SetWidth(200)

	local value = box:Add("DLabel")
	local index = table.KeyFromValue(options, PLUGIN:GetHeadgear(panel.target, row.var)) or 1

	local function Select(new)
		index = (new - 1) % #options + 1

		local id = options[index]
		local item = ix.Item.stored[id]

		panel.headgear[row.slot] = id
		value:SetText(id == "" and L("headgear.none") or item and L(item.name) or id)
	end

	local function AddButton(text, step)
		local button = box:Add("DButton")
		button:Dock(RIGHT)
		button:SetText(L(text))
		button.DoClick = function()
			Select(index + step)
		end
	end

	AddButton("next", 1)
	AddButton("previous", -1)

	value:Dock(FILL)
	value:SetFont("ixSmallFont")
	value:SetContentAlignment(5)

	Select(index)
end

hook.Add("BodygroupViewPopulated", "ixHeadgear", function(panel)
	panel.headgear = {}

	for _, row in ipairs(rows) do
		AddRow(panel, row)
	end

	-- сразу показываем выбранное на модели
	function panel.model:PostDrawModel(entity)
		local mask, head = panel.headgear.mask, panel.headgear.head

		if mask != "" then
			local attachment = entity:LookupAttachment("eyes")
			local eyes = attachment and attachment > 0 and entity:GetAttachment(attachment)

			if eyes then
				PLUGIN:DrawMaskAt(mask, eyes.Pos, eyes.Ang)
			end
		end

		if head != "" then
			PLUGIN:DrawNVGOn(entity, head, nil, 0, true)
		end
	end
end)

hook.Add("BodygroupViewSave", "ixHeadgear", function(panel)
	if !panel.headgear then return end

	net.Start("ixHeadgearMenu")
		net.WriteEntity(panel.target)
		net.WriteString(panel.headgear.mask)
		net.WriteString(panel.headgear.head)
	net.SendToServer()
end)

--[[---------------------------------------------------------------------------
	Маски и ПНВ на рэгдоллах и NPC
---------------------------------------------------------------------------]]--

local MAX_DISTANCE = 4000 ^ 2
local figures = {}

timer.Create("ixHeadgearFigures", 0.5, 0, function()
	figures = {}

	for _, entity in ipairs(ents.GetAll()) do
		if entity:EntIndex() > 0 and !entity:IsPlayer() and
			(entity:GetNW2String("hgMask", "") != "" or entity:GetNW2String("hgHead", "") != "") then
			figures[#figures + 1] = entity
		end
	end
end)

hook.Add("PostDrawOpaqueRenderables", "ixHeadgearFigures", function(_, bSkybox, bSkybox3D)
	if bSkybox or bSkybox3D then return end

	for _, entity in ipairs(figures) do
		if !IsValid(entity) or entity:IsDormant() or entity:GetNoDraw() then continue end
		if entity:GetPos():DistToSqr(EyePos()) > MAX_DISTANCE then continue end

		local mask, head = entity:GetNW2String("hgMask", ""), entity:GetNW2String("hgHead", "")

		if PLUGIN.masks[mask] then
			local attachment = entity:LookupAttachment("eyes")
			local eyes = attachment and attachment > 0 and entity:GetAttachment(attachment)

			if eyes then
				PLUGIN:DrawMaskAt(mask, eyes.Pos, eyes.Ang)
			end
		end

		if PLUGIN.headItems[head] then
			PLUGIN:DrawNVGOn(entity, head, nil, 0)
		end
	end
end)
