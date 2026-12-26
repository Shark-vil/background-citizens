--[[
	Medics: eligible deaths need a witness. Artagdoll patients can also be discovered later.
	A free medic takes the call, otherwise one is spawned
	near the body (bgNPC:FindSpawnPosition) with an ambulance when Decent Vehicle and the medic config have one.
	The ambulance drives to the body with the siren (npc_dvbgn_police, actor.drive_target_pos), the medic gets out,
	revives the actor (state "medic_revive") and drives away. A body can be revived for CORPSE_TIME seconds,
	and only while it exists: a removed server ragdoll or a client report of a removed client ragdoll closes the
	call (call.closed), and the medic goes back to its car.

	Medics come in pairs when the limit allows: the partner rides along, gets out with the medic, kneels at the
	body too and gets back in with it. No new ambulance is spawned when a player near the call already has one
	around (AMBULANCE_RADIUS); an empty one there is taken instead.
	Attacked by a player: the one reviving keeps reviving (saving a life comes first), the other one fights
	with fists (state "brawl"); below LOW_HEALTH a medic drops everything and runs, by car when there is one.
--]]
-- Named timers are replaced on reload. Their assignments and pending spawns survive.
local Medics = bgNPC.Medics or {}
bgNPC.Medics = Medics
local CORPSE_TIME = 90
local ARTAGDOLL_ATTACH_TIME = 2
local DISCOVERY_RADIUS = 1500
local APPROACH_TIME = 40
local ROUTE_RETRY_TIME = 10
local EXIT_DIST_SQR = 700 ^ 2 -- the ambulance stops this close to the body
local VEHICLE_WAIT = 2 -- the medic enters the spawned ambulance after a short delay
local STOPPED_EXIT_TIME = 5 -- an ambulance standing this long gets out even far from the body
local STOPPED_SPEED = 50
local MEDIC_TYPE = 'medic'
local BODY_GONE_DIST_SQR = 200 ^ 2
local AMBULANCE_RADIUS = 3000
local LOW_HEALTH = 0.3
local PARTNER_PULL_DIST_SQR = 400 ^ 2 -- the partner this close gets in together, the car doesn't leave it behind
local REVIVE_OFFSETS = {Vector(0, 0, 8), Vector(40, 0, 8), Vector(-40, 0, 8), Vector(0, 40, 8), Vector(0, -40, 8), Vector(60, 60, 8), Vector(-60, -60, 8), Vector(60, -60, 8), Vector(-60, 60, 8),}
local calls = Medics.calls or {}
Medics.calls = calls
-- What the last hit was, to tell a death the medics can still fight for from one they cannot.
-- Only an explosion or a point-blank shot is always fatal; a vehicle hit is saved with the ordinary chance.
local POINT_BLANK_DIST_SQR = 150 ^ 2
local SHOT_DAMAGE = bit.bor(DMG_BULLET, DMG_BUCKSHOT)
hook.Add('EntityTakeDamage', 'BGN_Medics_LastDamage', function(target, dmginfo)
  if not (target:IsNPC() or target:IsNextBot()) then return end
  local attacker = dmginfo:GetAttacker()
  local damage_type = dmginfo:GetDamageType()
  target.bgn_last_damage_blast = bit.band(damage_type, DMG_BLAST) ~= 0
  target.bgn_last_damage_point_blank = bit.band(damage_type, SHOT_DAMAGE) ~= 0 and IsValid(attacker) and attacker:GetPos():DistToSqr(target:GetPos()) <= POINT_BLANK_DIST_SQR
end)

local function IsHopeless(npc)
  if npc.bgn_last_damage_blast or npc.bgn_last_damage_point_blank then return true end
  return math.random(100) <= GetConVar('bgn_medic_hopeless_chance'):GetInt()
end

-- Keeps police inspection off the original death scene while a patient is in the rescue queue.
function Medics.IsHandling(pos)
  for _, call in ipairs(calls) do
    local death_pos = call.death_pos or call.pos
    if (call.medic or call.artagdoll) and not call.gone and not call.verdict and not call.done and not call.closed
      and death_pos:DistToSqr(pos) < BODY_GONE_DIST_SQR then return true end
  end
  return false
end

-- Dispatch uses the same danger group as a new medic spawn.
function Medics.IsBlocked(pos)
  return bgNPC.SpawnDanger.IsBlocked(bgNPC.Config.GetActor(MEDIC_TYPE), pos)
end

-- @return boolean the actor is at war with the residents (either side counts)
local function FightsResidents(actor)
  local npc = actor:GetNPC()
  for _, resident in ipairs(bgNPC.Actors.GetByTeam('residents')) do
    if resident:HasEnemy(npc) or actor:HasEnemy(resident:GetNPC()) then return true end
  end
  return false
end

-- Only the innocent are saved: not an enemy of the residents, nor one of a team fighting them right now.
-- Residents never pass as enemies of each other (HasEnemy), so they are always saved.
local function IsInnocent(actor)
  if FightsResidents(actor) then return false end
  for _, other in ipairs(bgNPC.Actors.GetAll()) do
    if other ~= actor and other:HasTeam(actor) and other:IsAlive() and bgNPC.Combat.IsFighting(other:GetNPC()) and FightsResidents(other) then return false end
  end
  return true
end

local artagdoll = GetConVar('bgn_module_artagdoll')
local function ArtagdollEnabled(players)
  if not artagdoll:GetBool() or not ActiveRagdoll or not ActiveRagdoll.Get then return false end
  local enabled = GetConVar('ar_enabled')
  local group = GetConVar(players and 'ar_enabled_players' or 'ar_enabled_npcs')
  return enabled and enabled:GetBool() and group and group:GetBool()
end

-- Returns pending, alive, dead or gone and tracks the position of an assessed body.
function Medics.ArtagdollStatus(call)
  local ply, rag = call.player, call.ragdoll
  if not ArtagdollEnabled(ply) then return 'gone' end
  if ply and (not IsValid(ply) or ply:Alive() or ply:GetRagdollEntity() ~= rag) then return 'gone' end
  if rag ~= nil and not IsValid(rag) then return 'gone' end
  if IsValid(rag) then
    local body = ActiveRagdoll.Get(rag)
    local health = body and body.health or (DMS_Health and DMS_Health.Active and DMS_Health.Active[rag])
    if health and (health.dead or (health.currentHP and health.currentHP <= 0)) then
      call.pos = rag:GetPos()
      return 'dead'
    end
    if health and health.currentHP and body and IsValid(body.controller) then
      call.pos = rag:GetPos()
      return 'alive'
    end
  end

  if CurTime() < call.time + ARTAGDOLL_ATTACH_TIME then return 'pending' end
  return 'gone'
end

-- Capture innocence before PlayerDeath clears wanted and combat memory.
hook.Add('DoPlayerDeath', 'BGN_Medics_Player', function(ply, attacker)
  if not ArtagdollEnabled(true) or not bgNPC.Config.IsTypeActive(MEDIC_TYPE) then return end
  if bgNPC.Modules.Get('wanted'):HasWanted(ply) or bgNPC.Modules.Get('player_arrest'):HasTarget(ply) then return end
  local killer = bgNPC.Actors.Get(attacker)
  if killer and killer:HasTeam('police') then return end
  for _, resident in ipairs(bgNPC.Actors.GetByTeam('residents')) do
    if resident:HasEnemy(ply) then return end
  end
  ply.bgn_medic_patient = true
end)

hook.Add('PlayerDeath', 'BGN_Medics_Player', function(ply)
  if not ply.bgn_medic_patient then return end
  ply.bgn_medic_patient = nil
  local rag = ply:GetRagdollEntity()
  if not IsValid(rag) then return end
  calls[#calls + 1] = {player = ply, ragdoll = rag, pos = rag:GetPos(), time = CurTime(), artagdoll = true}
end)

-- Ordinary deaths need an immediate allied witness. Artagdoll keeps the same
-- team rules for late discovery, but a medic can also report any eligible patient.
local function WitnessedDeath(actor, npc)
  local _, witnesses = bgNPC.Vision.ActorsThatSee(npc)
  for _, witness in ipairs(witnesses) do
    if witness ~= actor and witness:HasTeam(actor) then return true end
  end
  return false
end

local function Discovered(actor, target)
  for _, witness in ipairs(bgNPC.Actors.GetInRadius(target:GetPos(), DISCOVERY_RADIUS)) do
    if witness ~= actor and (witness:GetType() == MEDIC_TYPE or witness:HasTeam(actor))
      and witness:IsAlive() and bgNPC.Util.CanSeeEntity(witness:GetNPC(), target, true) then
      return true
    end
  end
  return false
end

hook.Add('BGN_OnKilledActor', 'BGN_Medics_Call', function(actor, attacker)
  local npc = actor:GetNPC()
  if not bgNPC.Config.IsTypeActive(MEDIC_TYPE) or actor:InVehicle() then return end
  if actor:GetType() == MEDIC_TYPE and IsValid(npc) then
    attacker = bgNPC.Combat.ResolveVehicleAttacker(attacker)
  end

  local killer = IsValid(attacker) and bgNPC.Actors.Get(attacker)
  if killer and killer:HasTeam('police') then -- shot by the police: no ambulance
    return
  end

  if not IsValid(npc) then return end
  local active = ArtagdollEnabled(false)
  if not active and not WitnessedDeath(actor, npc) then return end
  if not IsInnocent(actor) then return end

  local undiscovered
  if active then
    npc:SetShouldServerRagdoll(true)
    -- Keep the original team and gang identity until the first sighting.
    if not Discovered(actor, npc) then undiscovered = actor end
  end
  local now = CurTime()
  calls[#calls + 1] = {
    artagdoll = active,
    deadline = active and now + CORPSE_TIME or nil,
    undiscovered = undiscovered,
    death_pos = active and npc:GetPos() or nil,
    pos = npc:GetPos(),
    npc = npc,
    type = actor:GetType(),
    model = npc:GetModel(),
    skin = npc:GetSkin(),
    time = now,
    hopeless = not active and IsHopeless(npc), -- Artagdoll owns the patient's health after engine death.
  }
end)

-- A medic's enemies are only those who hurt it (not the wanted, not other people's fights).
local function Release(medic)
  medic.medic_call = nil
  medic.drive_target_pos = nil
  medic.medic_vehicle_wait = nil
  medic.medic_stopped_since = nil
  -- Respond marks the medic eternal even while it is fleeing or fighting; only medic_revive (and the car) resets it,
  -- so a medic that never got to it stayed immune to the remover and piled up over the limit
  if not medic:InVehicle() and not medic:HasState('medic_revive') then medic.eternal = false end
end

hook.Add('PostCleanupMap', 'BGN_Medics_ClearCalls', function()
  for _, call in ipairs(calls) do
    call.closed = true
    if call.medic and call.medic.medic_call == call then Release(call.medic) end
    if call.partner and call.partner.medic_call == call then Release(call.partner) end
  end
  table.Empty(calls)
  table.Empty(Medics.pending)
end)

local function TreatmentData(medic, call)
  if not medic or medic.medic_call ~= call or not medic:IsAlive() or not medic:HasState('medic_revive') then return end
  local data = medic:GetStateData()
  if data.call == call and data.revive_end and not data.returning then return data end
end

-- Give another crew priority, but let a medic retry if the patient can move.
function Medics.ReleaseResponder(medic, unreachable)
  local call = medic.medic_call
  if call then
    if unreachable then
      call.unreachable = call.unreachable or {}
      call.unreachable[medic] = call.deadline and CurTime() + ROUTE_RETRY_TIME or math.huge
    end
    if call.medic == medic then
      local partner = call.partner
      call.medic, call.partner = nil, nil
      if partner and partner.medic_call == call then
        -- A partner already at the patient can take over. A stuck passenger
        -- shares the driver's timeout instead of reserving the same trip again.
        if unreachable and not TreatmentData(partner, call) then
          Medics.ReleaseResponder(partner, true)
        else
          call.medic = partner
        end
      end
    elseif call.partner == medic then
      call.partner = nil
    end
  end

  Release(medic)
end

-- The medic reviving the body of a call (not its partner)
local function IsReviving(medic)
  local call = medic.medic_call
  return call ~= nil and call.medic == medic and not call.done and not call.closed
end

-- Below LOW_HEALTH: leaves the call and runs, by car when one of its own is near (go_to_police_car)
local function Flee(medic, attacker)
  Medics.ReleaseResponder(medic)
  medic:AddEnemy(attacker, 'fear')
  medic:SetState('go_to_police_car', {
    after_state = 'fear'
  }, true)

  if not medic:HasState('go_to_police_car') then medic:SetState('fear', nil, true) end
end

-- A medic's enemies are only those who hurt it (not the wanted, not other people's fights).
hook.Add('BGN_PreReactionTakeDamage', 'BGN_Medics_Attacker', function(attacker, target, _, dmginfo)
  local actor = bgNPC.Actors.Get(target)
  if not actor or actor:GetType() ~= MEDIC_TYPE then return end
  actor.medic_attackers = actor.medic_attackers or setmetatable({}, {
    __mode = 'k'
  })

  actor.medic_attackers[attacker] = true
  local health = actor:Health() - (dmginfo and dmginfo:GetDamage() or 0)
  if health < actor:GetMaxHealth() * LOW_HEALTH then
    Flee(actor, attacker)
    return false
  end

  -- fists against a player only (a brawl needs both sides; an armed actor is run from as usual)
  if not attacker:IsPlayer() then return end
  local partner = actor.medic_partner
  local fighter = actor
  if IsReviving(actor) then
    -- saving a life comes first: the partner fights, or nobody
    fighter = partner and partner:IsAlive() and not partner:InVehicle() and partner:Health() >= partner:GetMaxHealth() * LOW_HEALTH and partner or nil
  end

  if fighter and not fighter:HasState('brawl') then
    fighter:SetState('brawl', {
      enemy = attacker
    }, true)
  end
  return false
end)

hook.Add('BGN_AddActorEnemy', 'BGN_Medics_OnlyAttackers', function(actor, ent) if actor:GetType() == MEDIC_TYPE and not (actor.medic_attackers and actor.medic_attackers[ent]) then return true end end)
-- npc_citizen picks its own model by citizentype on spawn; "unique" (4) keeps the medic model given before it.
hook.Add('BGN_PreSpawnActor', 'BGN_Medics_Model', function(npc, npc_type, data)
  if npc_type ~= MEDIC_TYPE or not istable(data.models) or #data.models == 0 then return end
  npc:SetKeyValue('citizentype', 4)
  npc:SetModel(data.models[math.random(#data.models)])
end)

-- A server-side ragdoll (ai_serverragdolls 1) is removed on revive.
hook.Add('CreateEntityRagdoll', 'BGN_Medics_Ragdoll', function(owner, ragdoll)
  for i = #calls, 1, -1 do
    if calls[i].npc == owner then
      calls[i].ragdoll = ragdoll
      return
    end
  end
end)

-- Clients own the usual NPC ragdolls: one tells when it fades or is cleaned up.
-- shortcut: any client may close a call near a position, harmless (the medic just leaves), rate-limited by Net
bgNPC.Net.Receive('bgn.medic_body_gone', function(_, pos)
  if not isvector(pos) then return end
  for _, call in ipairs(calls) do
    if not call.artagdoll and not call.ragdoll and not call.done and call.pos:DistToSqr(pos) < BODY_GONE_DIST_SQR then call.gone = true end
  end
end)

-- Brings the dead actor back: a new actor of the same type with the same look on the body's place,
-- or next to it when the place is taken (a car, another actor). The body stays when nowhere fits.
function Medics.Revive(call)
  if call.artagdoll and Medics.ArtagdollStatus(call) ~= 'alive' then return end
  if Medics.IsBlocked(call.pos) then return end
  if call.player then
    local ply = call.player
    local mins, maxs = ply:GetHull()
    for _, offset in ipairs(REVIVE_OFFSETS) do
      local pos = call.pos + offset
      local trace = util.TraceHull({start = pos, endpos = pos, mins = mins, maxs = maxs, filter = call.ragdoll, mask = MASK_PLAYERSOLID})
      if not trace.Hit then
        ply:Spawn()
        if not ply:Alive() then return end
        ply:SetPos(pos)
        if IsValid(call.ragdoll) then call.ragdoll:Remove() end
        ply:EmitSound('items/smallmedkit1.wav', 75)
        return true
      end
    end
    return
  end
  if call.type == MEDIC_TYPE and not Medics.CanSpawn() then return end
  local actor
  for _, offset in ipairs(REVIVE_OFFSETS) do
    actor = bgNPC:SpawnActor(call.type, call.pos + offset)
    if actor then break end
  end

  if not actor then return end
  local npc = actor:GetNPC()
  if not IsValid(npc) then return end
  if IsValid(call.ragdoll) then
    call.ragdoll:Remove() -- Artagdoll releases its own controller on removal.
  else
    bgNPC.Net.Send('bgn.body_remove', nil, call.pos)
  end
  npc:SetModel(call.model)
  npc:SetSkin(call.skin or 0)
  npc:EmitSound('items/smallmedkit1.wav', 75)
  -- Incident observers key the death by its original position.
  call.pos = call.death_pos or call.pos
  hook.Run('BGN_ActorRevived', actor, call)
  return true
end

-- Actor.Create registers next tick. Count partners and simultaneous calls in that gap.
Medics.pending = Medics.pending or setmetatable({}, {__mode = 'k'})
function Medics.CanSpawn()
  if not bgNPC.Config.IsTypeActive(MEDIC_TYPE) then return false end
  local count = bgNPC.Actors.Count(MEDIC_TYPE)
  for actor in pairs(Medics.pending) do
    if actor.is_removed or not IsValid(actor:GetNPC()) or bgNPC.Actors.GetByUid(actor.uid) == actor then
      Medics.pending[actor] = nil
    else
      count = count + 1
    end
  end
  return count < bgNPC.Config.GetTypeLimit(MEDIC_TYPE)
end

local function IsFree(medic, call)
  local retry_at = call.unreachable and call.unreachable[medic]
  return medic:IsAlive() and not medic.medic_call and not medic:EqualStateGroup('danger')
    and (not retry_at or CurTime() >= retry_at)
end

-- The medic and its partner (when free) take the call; the partner only assists
local function Assign(medic, call)
  call.medic = medic
  call.approach_deadline = CurTime() + APPROACH_TIME
  medic.medic_call = call
  local partner = medic.medic_partner
  if partner and IsFree(partner, call) then
    call.partner = partner
    partner.medic_call = call
  end
end

local function IsAmbulance(vehicle_provider)
  return string.Explode('|', vehicle_provider.type)[1] == 'medics'
end

-- @return Entity|nil an empty ambulance near pos to take
-- @return boolean an ambulance is already around a player who is near pos (no new one is spawned then)
local function AmbulancesNear(pos)
  local radius_sqr = AMBULANCE_RADIUS ^ 2
  local players = {}
  for _, ply in ipairs(player.GetAll()) do
    if ply:GetPos():DistToSqr(pos) < radius_sqr then players[#players + 1] = ply end
  end

  local empty, around
  for _, vehicle_provider in ipairs(bgNPC.DVCars or {}) do
    local car = vehicle_provider:GetVehicle()
    if IsValid(car) and IsAmbulance(vehicle_provider) then
      local car_pos = car:GetPos()
      if not vehicle_provider:GetDriver() and #vehicle_provider:GetPassengers() == 0 and car_pos:DistToSqr(pos) < radius_sqr then empty = car end
      for _, ply in ipairs(players) do
        if car_pos:DistToSqr(ply:GetPos()) < radius_sqr then
          around = true
          break
        end
      end
    end
  end
  return empty, around
end

-- Gets both into the car once the driver is in (the driver's own EnterVehicle takes 0.5 s, SpawnVehicleWithActor more)
local function PartnerRidesAlong(medic, partner, call)
  timer.Simple(VEHICLE_WAIT - 0.5, function()
    if medic.medic_call ~= call or partner.medic_call ~= call or call.closed or call.done then return end
    if partner:IsAlive() and not partner:InVehicle() and medic:IsAlive() and medic:InVehicle() then
      partner:EnterVehicle(medic:GetVehicle())
    end
  end)
end

-- @return table|nil nearest free medic, or a new one (with a partner when the limit allows)
local function FindMedic(call)
  if not bgNPC.Config.IsTypeActive(MEDIC_TYPE) then return end
  local best, best_dist
  for _, medic in ipairs(bgNPC.Actors.GetByType(MEDIC_TYPE)) do
    if IsFree(medic, call) then
      local dist = medic:GetPos():DistToSqr(call.pos)
      if not best or dist < best_dist then best, best_dist = medic, dist end
    end
  end

  if best then return best end
  if not Medics.CanSpawn() then return end
  local pos = bgNPC:FindSpawnPosition({
    position = call.pos
  })

  if not pos then return end
  local medic = bgNPC:SpawnActor(MEDIC_TYPE, pos, false, true)
  if not medic then return end
  local partner = bgNPC:SpawnActor(MEDIC_TYPE, pos + Vector(40, 0, 0), false, true)
  if partner then medic.medic_partner, partner.medic_partner = partner, medic end
  local empty, around = AmbulancesNear(call.pos)
  local by_car = false
  if empty then
    medic:EnterVehicle(empty)
    by_car = true
  elseif not around then
    by_car = bgNPC:SpawnVehicleWithActor(medic, true)
  end

  if by_car then
    medic.medic_vehicle_wait = CurTime() + VEHICLE_WAIT
    if partner then PartnerRidesAlong(medic, partner, call) end
  end
  return medic
end

-- Moves the medic towards the body: drives while in the ambulance, walks and revives on foot.
local function Respond(medic, call)
  local now = CurTime()
  if (medic.medic_vehicle_wait or 0) > now then return end
  -- driving ignores the medic's fear: the car keeps going to the body
  if medic:InVehicle() then
    local vehicle = medic:GetVehicle()
    if IsValid(vehicle) and vehicle:GetPos():DistToSqr(call.pos) > EXIT_DIST_SQR then
      medic.drive_target_pos = call.pos
      if vehicle:GetVelocity():Length() > STOPPED_SPEED then
        medic.medic_stopped_since = nil
        return
      end

      -- stuck or the body is off the road: walk the rest
      medic.medic_stopped_since = medic.medic_stopped_since or now
      if now - medic.medic_stopped_since < STOPPED_EXIT_TIME then return end
    end

    medic.drive_target_pos = nil
    medic.medic_stopped_since = nil
    if not medic:ExitVehicle() then return end
    medic.medic_ambulance = vehicle
  end

  -- the partner gets out too and goes along
  local partner = call.partner
  local helpers = {medic}
  if partner and partner:IsAlive() and partner.medic_call == call then
    if partner:InVehicle() then
      local vehicle = partner:GetVehicle()
      if partner:ExitVehicle() then
        partner.medic_ambulance = vehicle
        helpers[2] = partner
      end
    else
      helpers[2] = partner
    end
  end

  for _, actor in ipairs(helpers) do
    actor.eternal = true -- on foot out of the players' sight the remover would take or teleport it
    -- in a fight or running: not now (a brawl ends by itself and the revive goes on)
    if not actor:EqualStateGroup('danger') and not actor:HasState('brawl') then
      -- forced: a medic still walking back from the previous call is in the same state
      local data = actor:HasState('medic_revive') and actor:GetStateData()
      if not data or data.call ~= call or data.returning then
        actor:SetState('medic_revive', {
          call = call
        }, true)
      end
    end
  end
end

Medics.PARTNER_PULL_DIST_SQR = PARTNER_PULL_DIST_SQR

-- Only the primary medic's current treatment may run past the NPC deadline.
-- Allow one dispatch interval for the FSM to complete its final attempt.
local function FinishingTreatment(call, now)
  local data = TreatmentData(call.medic, call)
  return data and not data.revive_retry and now < data.revive_end + 1
end

-- Artagdoll owns the controller and sound loop. A failed addon callback must
-- still release the crew and allow BGN's ordinary corpse cleanup to run.
local function ArtagdollCallback(owner, method, ...)
  if not owner or not owner[method] then return end
  local ok, err = pcall(owner[method], owner, ...)
  if not ok then ErrorNoHalt('[Background NPCs] Artagdoll ' .. method .. ': ' .. tostring(err) .. '\n') end
end

local function EndCasualty(rag)
  local body = ActiveRagdoll.Get(rag)
  ArtagdollCallback(DMS_Health, 'Die', rag)
  -- Fall back to the addon's teardown if Die was missing or only ran partially.
  if body and IsValid(body.controller) then ArtagdollCallback(body, 'Destroy') end
  local sound = SoundManager and SoundManager.ActiveSounds and SoundManager.ActiveSounds[rag]
  if sound and not sound.FadingOut then ArtagdollCallback(SoundManager, 'Stop', rag, 0) end
end

local function ExpireCall(call, status, now)
  if not call.deadline then return call.time + CORPSE_TIME < now end
  if now < call.deadline then return false end
  if status == 'alive' then
    if FinishingTreatment(call, now) then return false end
    EndCasualty(call.ragdoll)
  end
  return true
end

timer.Create('BGN_MedicsDispatch', 1, 0, function()
  local now = CurTime()
  for i = #calls, 1, -1 do
    local call = calls[i]
    local status = call.artagdoll and not call.done and Medics.ArtagdollStatus(call)
    local medic = call.medic
    local expired = ExpireCall(call, status, now)
    -- Remember the report even if danger temporarily prevents dispatch.
    if not expired and call.undiscovered and status == 'alive' and Discovered(call.undiscovered, call.ragdoll) then
      call.undiscovered = nil
    end
    -- An assigned crew can still examine the body and announce the verdict.
    if status == 'gone' or (status == 'dead' and not (medic and medic:IsAlive())
      and not (call.partner and call.partner:IsAlive())) then
      call.gone = true
    end
    local body_removed = call.ragdoll ~= nil and not IsValid(call.ragdoll)
    if call.done or call.gone or body_removed or expired then
      call.closed = true
      table.remove(calls, i)
      if medic and medic.medic_call == call then Release(medic) end
      if call.partner and call.partner.medic_call == call then Release(call.partner) end
    elseif status == 'pending' or call.undiscovered or Medics.IsBlocked(call.pos) then
      for _, responder in pairs({call.medic, call.partner}) do
        if responder:IsAlive() and responder.medic_call == call then
          Release(responder)
          responder:StopWalk()
          responder:GetBody():StopMoving()
        end
      end

      call.medic, call.partner = nil, nil
    elseif not medic or not medic:IsAlive() then
      if medic and medic.medic_call == call then Medics.ReleaseResponder(medic) end
      if not call.medic or not call.medic:IsAlive() then
        medic = FindMedic(call)
        if medic then Assign(medic, call) end
      end
    elseif call.approach_deadline and now >= call.approach_deadline and not TreatmentData(medic, call) then
      Medics.ReleaseResponder(medic, true)
    else
      Respond(medic, call)
    end
  end
end)
