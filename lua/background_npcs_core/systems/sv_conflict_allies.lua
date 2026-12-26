local Actors, Combat = bgNPC.Actors, bgNPC.Combat
local alliances = {}
local QUIET_TIME = 5

-- "bandits" is an umbrella, not a faction. A lone thief can only speak for himself.
local function Side(actor)
  if actor.data.gang then return 'gang_' .. actor.data.gang end
  if actor:HasTeam('bandits') then return actor.uid end
  if actor:HasTeam('residents') then return 'residents' end
  if actor.data.team and actor.data.team[1] then return actor.data.team[1] end
  return actor.uid
end

function Combat.IsTemporaryAlly(ply, actor)
  local allies = alliances[ply]
  return allies ~= nil and allies[Side(actor)] ~= nil
end

local function Thank(actor)
  local id = 'citizen_thanks'
  if actor:HasTeam('police') then
    id = 'police_thanks'
  elseif actor:HasTeam('medics') then
    id = 'medic_thanks'
  elseif actor:GetType() == 'thief' then
    id = 'thief_thanks'
  elseif actor.data.gang then
    id = 'gangster_thanks'
  elseif actor:HasTeam('bandits') then
    id = 'bandit_thanks'
  end
  bgNPC.Conversation.Say(actor, id)
end

-- Called on confirmed kills before death listeners remove the victim from enemy lists.
-- The return value exempts help for residents from the police crime counter.
function Combat.RecordAssistance(victim, ply)
  if not ply:IsPlayer() or not ply:Alive() or Combat.IsIgnored(ply) or bgNPC.Modes.IsPeaceful() or bgNPC.Modes.IsFriend() then return end
  local allies = alliances[ply]
  if allies and allies[Side(victim)] then
    allies[Side(victim)] = nil
    if not next(allies) then alliances[ply] = nil end
    return
  end
  if victim:HasTeam(ply) then return end

  local npc = victim:GetNPC()
  local helpedLaw, speaker
  local wanted = bgNPC.Modules.Get('wanted'):HasWanted(ply)
  for _, actor in ipairs(Actors.GetInRadius(ply:GetPos(), 2500)) do
    if actor == victim or not actor:HasEnemy(npc) or actor:HasEnemy(ply) or actor:HasTeam(victim)
      or actor:HasTeam('zombies') or not Combat.CanWitness(actor, ply, true) then continue end
    local side = Side(actor)
    if side == 'residents' then
      if wanted or victim:HasTeam('residents') then continue end
      helpedLaw = true
    end
    if allies and allies[side] then
      allies[side] = CurTime()
    elseif not actor:HasTeam(ply) then
      allies = allies or {}
      alliances[ply] = allies
      allies[side] = CurTime()
    end
    if not speaker and not actor:HasState('arrest') and not actor.hold_fire and not actor:InVehicle()
      and actor:GetPos():DistToSqr(ply:GetPos()) <= 800 ^ 2 then speaker = actor end
  end

  if speaker and (ply.bgn_thanks_after or 0) <= CurTime() then
    ply.bgn_thanks_after = CurTime() + 10
    Thank(speaker)
  end
  return helpedLaw
end

local function ClearPlayer(ply)
  alliances[ply] = nil
  ply.bgn_thanks_after = nil
end

for _, event in ipairs({'PlayerDeath', 'PlayerSilentDeath', 'PlayerDisconnected', 'BGN_PlayerArrest'}) do
  hook.Add(event, 'BGN_ConflictAllies', ClearPlayer)
end
hook.Add('PostCleanupMap', 'BGN_ConflictAllies', function() alliances = {} end)

-- A lull between waves does not break the alliance. Only active agreements
-- need a scan. Frightened bystanders are not attackers to be hunted down.
timer.Create('BGN_ConflictAllies', 1, 0, function()
  for ply, allies in pairs(alliances) do
    if not IsValid(ply) or not ply:Alive() or bgNPC.Modes.IsPeaceful() then
      alliances[ply] = nil
      continue
    end
    local now, pursued = CurTime(), false
    local defenders, threats = {}, {}
    local actors = Actors.GetAll()
    for i = #actors, 1, -1 do
      local actor = actors[i]
      if not actor:IsAlive() or not IsValid(actor:GetNPC()) then continue end
      local side = Side(actor)
      if allies[side] then
        if not actor:HasNoEnemies() then allies[side] = now end
        if actor.weapon and actor:EqualStateGroup('calm') and not actor:InVehicle()
          and actor:GetPos():DistToSqr(ply:GetPos()) <= 2500 ^ 2 then
          defenders[#defenders + 1] = actor
        end
      elseif actor:HasEnemy(ply) then
        pursued = true
        if actor:HasState('defense') and actor:GetEnemy() == ply then threats[#threats + 1] = actor:GetNPC() end
      end
    end
    for side, last in pairs(allies) do
      if pursued then
        allies[side] = now
      elseif now - last >= QUIET_TIME then
        allies[side] = nil
      end
    end
    if not next(allies) then alliances[ply] = nil end
    for _, actor in ipairs(defenders) do
      for _, threat in ipairs(threats) do
        if actor:HasTeam(threat) or not Combat.CanWitness(actor, threat) then continue end
        local reaction = actor:GetReactionForDamage(threat)
        if reaction == 'defense' or reaction == 'arrest' then
          actor:AddEnemy(threat, 'defense')
          if actor:HasEnemy(threat) then
            actor:SetState('defense')
            break
          end
        end
      end
    end
  end
end)
