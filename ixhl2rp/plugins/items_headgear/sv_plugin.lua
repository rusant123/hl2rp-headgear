local PLUGIN = PLUGIN

util.AddNetworkString("ixHeadgearAnim")
util.AddNetworkString("ixHeadgearMenu")

local function GetSlotItem(client, slot)
	local inventory = client.inventories and client:GetInventory(slot)
	local itemID = inventory and inventory:GetFirstAtSlot(1, 1)

	return itemID and ix.Item.instances[itemID]
end

local function PlayAnim(client, itemID, bOn)
	local info = PLUGIN.masks[itemID] or PLUGIN.headItems[itemID]

	if !info then return end

	client.hgBusyUntil = CurTime() + PLUGIN:GetAnimLength(info.anim, bOn)
	client:EmitSound(bOn and "gmod4phun/gasmask/goprone_03.wav" or "gmod4phun/gasmask/unprone.wav", 60)

	-- руки заняты
	if IsValid(client:GetActiveWeapon()) then
		client:SetWepRaised(false)
	end

	net.Start("ixHeadgearAnim")
		net.WriteEntity(client)
		net.WriteString(itemID)
		net.WriteBool(bOn)
	net.Broadcast()
end

function PLUGIN:SetNVG(client, bState)
	client:SetNetVar("hgNVG", bState and true or false)
	client.hgNVGOn = bState and true or false
end

local lists = {mask = PLUGIN.masks, head = PLUGIN.headItems}

-- Что надето в слоте: вещь из инвентаря, а если её нет — выбранное в меню бодигрупп.
-- Второй ответ — true, если это настоящая вещь.
function PLUGIN:GetWorn(client, slot)
	local item = GetSlotItem(client, slot)

	if item and lists[slot][item.uniqueID] then
		return item.uniqueID, true
	end

	local id = client:GetCharacter():GetData("hgMenu", {})[slot]

	return lists[slot][id or ""] and id or "", false
end

-- одевает фигуру, которая не игрок; сохраняется в дубликатах
local function Wear(entity, chosen)
	entity:SetNW2String("hgMask", lists.mask[chosen.mask or ""] and chosen.mask or "")
	entity:SetNW2String("hgHead", lists.head[chosen.head or ""] and chosen.head or "")
end

duplicator.RegisterEntityModifier("hgWear", function(_, entity, data)
	Wear(entity, data)
end)

net.Receive("ixHeadgearMenu", function(_, client)
	if !ix.command.HasAccess(client, "CharEditBodygroup") then return end

	local target = net.ReadEntity()
	local chosen = {mask = net.ReadString(), head = net.ReadString()}

	if !client:IsAdmin() then target = client end

	-- рэгдолл или NPC: просто запоминаем, что на нём
	if IsValid(target) and !target:IsPlayer() then
		if !target:LookupBone("ValveBiped.Bip01_Head1") then return end

		Wear(target, chosen)
		duplicator.StoreEntityModifier(target, "hgWear", chosen)
		return
	end

	if !IsValid(target) or !target:IsPlayer() or !target:GetCharacter() then return end

	local character = target:GetCharacter()
	local data = table.Copy(character:GetData("hgMenu", {}))
	local bChanged = false

	for slot, id in pairs(chosen) do
		local worn, bItem = PLUGIN:GetWorn(target, slot)

		if id == worn or (id != "" and !lists[slot][id]) then continue end

		if bItem then
			client:Notify("Сначала снимите маску или ПНВ в инвентаре.")
		else
			data[slot] = id != "" and id or nil
			bChanged = true
		end
	end

	if bChanged then
		character:SetData("hgMenu", data)
	end
end)

-- Сверяет слоты «маска» и «голова» с тем, что было. Так ловятся все способы снять вещь:
-- перетащили, выбросили, забрали при обыске.
function PLUGIN:RefreshHeadgear(client)
	local character = client:GetCharacter()

	if !character or !client:Alive() then return end

	local maskID = self:GetWorn(client, "mask")
	local headID = self:GetWorn(client, "head")
	local bNVG = headID != ""

	-- вход в игру или возрождение: вещи уже надеты, анимация не нужна
	local bSilent = client.hgCharacter != character:GetID()
	client.hgCharacter = character:GetID()

	-- руки ещё заняты: следующая вещь подождёт своей очереди
	if !bSilent and (client.hgBusyUntil or 0) > CurTime() then return end

	local oldMask = client.hgMaskID or ""

	if bSilent or oldMask != maskID then
		client.hgMaskID = maskID
		client:SetNetVar("hgMask", maskID)

		if !bSilent then
			PlayAnim(client, maskID != "" and maskID or oldMask, maskID != "")
			return
		end
	end

	local oldHead = client.hgHeadID or ""

	if bSilent or oldHead != headID then
		client.hgHasNVG = bNVG
		client.hgHeadID = headID
		client:SetNetVar("hgHead", headID)
		self:SetNVG(client, false)

		if !bSilent then
			PlayAnim(client, bNVG and headID or oldHead, bNVG)

			if bNVG then
				client:Notify("ПНВ надет. Включить или выключить — клавиша L.")
			end
		end
	end
end

timer.Create("ixHeadgearRefresh", 0.25, 0, function()
	for _, client in ipairs(player.GetAll()) do
		-- пока вещи персонажа загружаются, слоты ещё пустые
		if client:GetCharacter() and (client.hgReadyAt or 0) <= CurTime() then
			PLUGIN:RefreshHeadgear(client)
		end
	end
end)

function PLUGIN:PlayerLoadedCharacter(client)
	client.hgCharacter = nil
	client.hgReadyAt = CurTime() + 2
	client:SetNetVar("hgMask", "")
	client:SetNetVar("hgHead", "")
	self:SetNVG(client, false)
end

function PLUGIN:PlayerDeath(client)
	client.hgCharacter = nil
	client.hgBusyUntil = nil
	client:SetNetVar("hgMask", "")
	client:SetNetVar("hgHead", "")
	self:SetNVG(client, false)
end

function PLUGIN:PlayerButtonDown(client, button)
	if button != self.nvgKey or !client.hgHasNVG then return end
	if !client:GetCharacter() or !client:Alive() or client:IsRestricted() then return end
	if (client.hgBusyUntil or 0) > CurTime() or (client.hgNextNVG or 0) > CurTime() then return end

	client.hgNextNVG = CurTime() + 0.5
	self:SetNVG(client, !client.hgNVGOn)

	-- тихий щелчок слышат рядом; писк включения — только сам игрок (cl_nvg.lua)
	client:EmitSound("items/flashlight1.wav", 50, client.hgNVGOn and 110 or 90)
end

for _, name in ipairs({"fog_haze", "fog_puff", "fog_drops", "strap"}) do
	resource.AddFile("materials/ixheadgear/" .. name .. ".png")
end

resource.AddFile("materials/ixheadgear/hidden.vmt")
resource.AddWorkshop("2882323199") -- модель ПНВ
