local PLUGIN = PLUGIN

ix.option.Add("gasmaskFog", ix.type.number, 100, {
	category = "optcat.headgear", min = 0, max = 150, decimals = 0
})

--[[---------------------------------------------------------------------------
	Своё дыхание. Три записи: спокойная, учащённая, тяжёлая.
	breaths - {начало вдоха, начало выдоха, конец выдоха} в секундах записи.
	По ним стекло запотевает ровно тогда, когда слышен выдох.
---------------------------------------------------------------------------]]--

local tracks = {
	{path = "sound/gmod4phun/gasmask/metro_gas_mask_light.wav", breaths = {
		{0.05, 0.70, 1.60}, {2.60, 3.40, 4.45}, {5.50, 6.30, 7.40}, {8.35, 9.10, 10.10}, {11.10, 11.80, 12.85}, {13.85, 14.65, 15.75}
	}},
	{path = "sound/gmod4phun/gasmask/metro_gas_mask_middle.wav", breaths = {
		{0.15, 0.75, 1.60}, {2.40, 3.00, 3.85}, {4.60, 5.25, 6.00}, {6.80, 7.45, 8.40}, {9.10, 9.85, 10.80}, {11.50, 12.10, 13.05},
		{13.75, 14.30, 15.25}, {16.00, 16.55, 17.55}, {18.30, 18.90, 19.80}, {20.55, 21.15, 22.10}, {22.90, 23.50, 24.45}
	}},
	{path = "sound/gmod4phun/gasmask/metro_gas_mask_hard.wav", breaths = {
		{0.05, 0.50, 1.40}, {1.80, 2.35, 3.20}, {3.60, 4.20, 5.05}, {5.40, 6.05, 6.90}, {7.35, 7.95, 8.85}, {9.25, 9.85, 10.70},
		{11.10, 11.65, 12.50}, {12.95, 13.55, 14.40}, {14.75, 15.45, 16.25}, {16.65, 17.30, 18.15}, {18.55, 19.20, 20.00}, {20.50, 21.10, 21.90}
	}},
}

PLUGIN.lungs = 0     -- наполненность лёгких, 0..1
PLUGIN.exertion = 0  -- одышка, 0..1
PLUGIN.fogBase = 0   -- накопившаяся испарина
PLUGIN.fogPuff = 0   -- пар от последнего выдоха

-- сколько осталось в фильтре (0..1), nil — фильтра нет
local function GetFilterFraction(client)
	local filterID = client.inventories and client:HasWearedFilter()
	local filter = filterID and ix.Item.instances[filterID]

	if filter and filter.GetFilterQuality then
		return filter:GetFilterQuality() / filter.filterQuality
	end
end

-- насколько тяжело персонажу дышать прямо сейчас
local function GetEffort(client)
	local character = client:GetCharacter()
	local maxStamina = character:GetMaxStamina()
	local effort = client:GetNetVar("brth", false) and 1 or 0

	if maxStamina > 0 then
		effort = math.max(effort, 1 - client:GetLocalVar("stm", maxStamina) / maxStamina)
	end

	if client:KeyDown(IN_SPEED) and client:OnGround() and !client:InVehicle() and client:GetVelocity():Length2DSqr() > 150 ^ 2 then
		effort = math.max(effort, 0.5)
	end

	local health = character.Health and character:Health()

	if health and health:GetPercent() < 0.4 then
		effort = math.max(effort, 0.7)
	end

	local filter = GetFilterFraction(client)

	if filter and filter < 0.1 then
		effort = math.max(effort, 0.75)
	end

	return math.Clamp(effort, 0, 1)
end

local function LoadTrack(track)
	if track.loading or IsValid(track.channel) or (track.retry or 0) > RealTime() then return end

	track.loading = true

	sound.PlayFile(track.path, "noplay noblock", function(channel, _, message)
		track.loading = nil

		if !IsValid(channel) then
			track.retry = RealTime() + 10
			ErrorNoHalt("[Headgear] Не открылся звук " .. track.path .. ": " .. tostring(message) .. "\n")
			return
		end

		channel:EnableLooping(true)
		channel:SetVolume(0)
		track.channel = channel
	end)
end

-- фаза дыхания в записи: "in", "out" или "pause", и доля фазы 0..1
local function GetPhase(track, time)
	for _, breath in ipairs(track.breaths) do
		if time < breath[1] then return "pause", 0 end
		if time < breath[2] then return "in", (time - breath[1]) / (breath[2] - breath[1]) end
		if time < breath[3] then return "out", (time - breath[2]) / (breath[3] - breath[2]) end
	end

	return "pause", 0
end

local function StopTracks()
	for _, track in ipairs(tracks) do
		if IsValid(track.channel) and track.channel:GetState() == GMOD_CHANNEL_PLAYING then
			track.channel:Pause()
		end

		track.volume = 0
	end

	PLUGIN.track = nil
end

-- маска уже на лице (во время надевания — после того, как она села)
local function IsMaskOn(client)
	local current = PLUGIN.current

	if current and current.name == "mask" then
		local bBefore = CurTime() - current.start < current.data.peak

		if current.bOn == bBefore then return false end
		if !current.bOn then return true end
	end

	return PLUGIN.masks[client:GetNetVar("hgMask", "")] != nil
end

hook.Add("Think", "ixHeadgearBreath", function()
	local client = LocalPlayer()
	local delta = math.min(FrameTime(), 0.1)

	if !IsValid(client) or !client:GetCharacter() or !client:Alive() or !IsMaskOn(client) then
		StopTracks()

		-- снятая маска высыхает
		PLUGIN.lungs = 0
		PLUGIN.exertion = 0
		PLUGIN.fogPuff = 0
		PLUGIN.fogBase = math.Approach(PLUGIN.fogBase, 0, delta * 0.2)
		return
	end

	-- одышка набирается быстро, проходит медленно
	local effort = GetEffort(client)
	PLUGIN.exertion = math.Approach(PLUGIN.exertion, effort, delta * (effort > PLUGIN.exertion and 0.12 or 0.05))

	local exertion = PLUGIN.exertion
	local old = PLUGIN.track or 1

	-- пороги с запасом, чтобы записи не прыгали туда-сюда
	local index = old

	if exertion > 0.72 then
		index = 3
	elseif exertion > 0.38 and exertion < 0.62 then
		index = 2
	elseif exertion < 0.28 then
		index = 1
	end

	for _, track in ipairs(tracks) do
		LoadTrack(track)
	end

	local active = tracks[index]

	if !IsValid(active.channel) then return end

	if PLUGIN.track != index then
		PLUGIN.track = index
		active.channel:SetTime(0)
	end

	local volume = (ix.option.Get("gasmaskVolume", 60) or 0) / 100

	-- игра свёрнута
	if !system.HasFocus() then volume = 0 end

	for k, track in ipairs(tracks) do
		local channel = track.channel

		if !IsValid(channel) then continue end

		track.volume = math.Approach(track.volume or 0, k == index and 1 or 0, delta * 2.5)

		if track.volume > 0 then
			if channel:GetState() != GMOD_CHANNEL_PLAYING then channel:Play() end

			channel:SetVolume(track.volume * volume)
		elseif channel:GetState() == GMOD_CHANNEL_PLAYING then
			channel:Pause()
		end
	end

	local phase, fraction = GetPhase(active, active.channel:GetTime())

	if phase == "in" then
		PLUGIN.lungs = math.max(PLUGIN.lungs, math.sin(fraction * math.pi * 0.5))
		PLUGIN.fogPuff = math.Approach(PLUGIN.fogPuff, 0, delta * 1.3) -- вдох стягивает пар
	elseif phase == "out" then
		PLUGIN.lungs = math.min(PLUGIN.lungs, math.cos(fraction * math.pi * 0.5))
		PLUGIN.fogPuff = math.Approach(PLUGIN.fogPuff, 1, delta * 1.8)
	else
		PLUGIN.lungs = math.Approach(PLUGIN.lungs, 0, delta)
		PLUGIN.fogPuff = math.Approach(PLUGIN.fogPuff, 0, delta * 0.45)
	end

	-- испарина: копится, пока персонаж запыхался, и сходит в покое
	local target = math.Clamp((exertion - 0.15) / 0.85, 0, 1)
	PLUGIN.fogBase = math.Approach(PLUGIN.fogBase, target, delta * (target > PLUGIN.fogBase and 0.07 or 0.035))
end)

--[[---------------------------------------------------------------------------
	Запотевание стекла
---------------------------------------------------------------------------]]--

local haze = Material("ixheadgear/fog_haze.png", "smooth")
local puffMaterial = Material("ixheadgear/fog_puff.png", "smooth")
local drops = Material("ixheadgear/fog_drops.png", "smooth")
local blur = Material("pp/blurscreen")
local brightness = 0.5

-- пар не светится: в темноте он тёмный, а с ПНВ его подсвечивает зелёный экранчик
local function GetFogColor()
	local light = render.GetLightColor(EyePos())
	local target = math.Clamp(math.sqrt(light.x * 0.3 + light.y * 0.59 + light.z * 0.11) * 1.1, 0.06, 0.9)

	brightness = math.Approach(brightness, target, RealFrameTime() * 0.6)

	if ix.nvgActive then
		return 60, 130, 75
	end

	return 215 * brightness, 225 * brightness, 230 * brightness
end

function PLUGIN:DrawFog()
	local scale = (ix.option.Get("gasmaskFog", 100) or 0) / 100

	if scale <= 0 then return end

	local base, puff, exertion = self.fogBase, self.fogPuff, self.exertion
	local hazeAlpha = math.Clamp((0.08 + base * 0.62 + puff * 0.08 * exertion) * scale, 0, 0.95)
	local puffAlpha = math.Clamp(puff * (0.22 + 0.5 * exertion) * scale, 0, 0.95)
	local dropsAlpha = math.Clamp((base - 0.35) / 0.65 * scale, 0, 1)
	local r, g, b = GetFogColor()
	local w, h = ScrW(), ScrH()

	cam.Start2D()
		-- сквозь мокрое стекло видно мутно
		local blurAmount = math.Clamp((base * 0.8 + puffAlpha * 0.5 - 0.25) * scale, 0, 1)

		if blurAmount > 0 then
			blur:SetFloat("$blur", blurAmount * 2.5)
			blur:Recompute()
			render.UpdateScreenEffectTexture()

			surface.SetMaterial(blur)
			surface.SetDrawColor(255, 255, 255, 255)
			surface.DrawTexturedRect(0, 0, w, h)
		end

		surface.SetMaterial(haze)
		surface.SetDrawColor(r, g, b, hazeAlpha * 255)
		surface.DrawTexturedRect(0, 0, w, h)

		-- облачко выдоха поднимается и расползается
		local grow = 1 + 0.12 * puff
		local pw, ph = w * grow, h * (0.85 + 0.25 * puff)

		surface.SetMaterial(puffMaterial)
		surface.SetDrawColor(r, g, b, puffAlpha * 255)
		surface.DrawTexturedRect((w - pw) * 0.5, h - ph, pw, ph)

		if dropsAlpha > 0 then
			surface.SetMaterial(drops)
			surface.SetDrawColor(r, g, b, dropsAlpha * 220)
			surface.DrawTexturedRect(0, 0, w, h)
		end
	cam.End2D()
end

--[[---------------------------------------------------------------------------
	Дыхание других игроков: слышно вблизи, тяжёлое — когда человек запыхался
---------------------------------------------------------------------------]]--

local BREATH_CALM = "gmod4phun/gasmask/metro_gas_mask_light.wav"
local BREATH_HARD = "gmod4phun/gasmask/metro_gas_mask_hard.wav"
local BREATH_DISTANCE = 500 ^ 2

local function StopBreath(client)
	local breath = client.hgBreath

	if !breath then return end

	breath.calm:FadeOut(0.3)
	breath.hard:FadeOut(0.3)
	client.hgBreath = nil
end

timer.Create("ixHeadgearBreath", 0.25, 0, function()
	local localPlayer = LocalPlayer()

	if !IsValid(localPlayer) or !localPlayer:GetCharacter() then return end

	local volume = (ix.option.Get("gasmaskVolume", 60) or 0) / 100

	for _, client in ipairs(player.GetAll()) do
		local bActive = client != localPlayer and volume > 0 and PLUGIN.masks[client:GetNetVar("hgMask", "")]
			and client:Alive() and client:GetCharacter() and !client:IsDormant() and !client:GetNoDraw()
			and client:GetPos():DistToSqr(localPlayer:GetPos()) < BREATH_DISTANCE

		if !bActive then
			StopBreath(client)
			continue
		end

		if !client.hgBreath then
			client.hgBreath = {
				calm = CreateSound(client, BREATH_CALM),
				hard = CreateSound(client, BREATH_HARD),
			}

			for _, patch in pairs(client.hgBreath) do
				patch:SetSoundLevel(50)
				patch:PlayEx(0.01, 100)
			end
		end

		local bHard = client:GetNetVar("brth", false)
		local level = volume * 0.8

		client.hgBreath.calm:ChangeVolume(bHard and 0.01 or level, 0.8)
		client.hgBreath.hard:ChangeVolume(bHard and level or 0.01, 0.8)
	end
end)
