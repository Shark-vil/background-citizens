local areas = {}
local duration, radius_sqr = 60, 1500 ^ 2

local function ClearAttacker(victim)
  for i = #areas, 1, -1 do
    if areas[i].attacker == victim then table.remove(areas, i) end
  end
end

hook.Add('PlayerDeath', 'BGN_BanditSpawnDanger', ClearAttacker)
hook.Add('OnNPCKilled', 'BGN_BanditSpawnDanger', ClearAttacker)
hook.Add('PostCleanupMap', 'BGN_BanditSpawnDanger', function() table.Empty(areas) end)
hook.Add('BGN_OnKilledActor', 'BGN_BanditSpawnDanger', function(actor, attacker)
  local npc = actor:GetNPC()
  ClearAttacker(npc)
  if not actor:HasTeam('bandits') or not IsValid(npc) then return end
  attacker = bgNPC.Combat.ResolveVehicleAttacker(attacker)
  areas[#areas + 1] = {
    pos = npc:GetPos(),
    expires = CurTime() + duration,
    attacker = IsValid(attacker) and attacker ~= npc and attacker:Health() > 0 and attacker or nil,
  }
end)

hook.Add('BGN_OnValidSpawnActor', 'BGN_BanditSpawnDanger', function(_, data, _, pos)
  if not istable(data.team) or not table.HasValue(data.team, 'bandits') then return end
  for i = #areas, 1, -1 do
    local area = areas[i]
    if area.expires <= CurTime() or (area.attacker and (not IsValid(area.attacker) or area.attacker:Health() <= 0)) then
      table.remove(areas, i)
    elseif area.pos:DistToSqr(pos) <= radius_sqr then
      return true
    end
  end
end)
