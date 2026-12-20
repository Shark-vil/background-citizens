local RAM_REACTION_CHANCE = 10 -- percent of rams by an actor-driven car that the police in the rammed car react to
-- Not only IsVehicle(): simfphys/LVS/Glide chassis are scripted entities, and a hit on them must reach the occupants too.
hook.Add('EntityTakeDamage', 'BGN_DVCarsDamageReaction', function(target, dmginfo)
  if dmginfo:GetDamage() <= 0 then return end
  local attacker = bgNPC.Combat.ResolveVehicleAttacker(dmginfo:GetAttacker(), dmginfo:GetInflictor())
  if not bgNPC.Combat.IsAttacker(attacker) then return end
  local cars = bgNPC.DVCars
  for i = 1, #cars do
    local vehicle_provider = cars[i]
    if vehicle_provider and vehicle_provider:GetVehicle() == target then
      local inflictor = dmginfo:GetInflictor()
      if IsValid(inflictor) and inflictor:GetClass() == 'glide_projectile' and inflictor:GetOwner() == target then return true end
      -- Exiting removes actors from the provider's list.
      local passengers = {}
      local police_inside = false
      -- Approximate a chassis shot by the seated body nearest the impact.
      local shot = dmginfo:IsDamageType(DMG_BULLET) or dmginfo:IsDamageType(DMG_BUCKSHOT)
      local impact = shot and dmginfo:GetDamagePosition()
      local nearest_distance = math.huge
      for k, actor in ipairs(vehicle_provider:GetPassengers()) do
        if not shot then
          passengers[k] = actor
        elseif actor:IsAlive() and actor:InVehicle() and IsValid(actor:GetNPC()) then
          local distance = actor:GetPos():DistToSqr(impact)
          if distance < nearest_distance then
            passengers[1] = actor
            nearest_distance = distance
          end
        end

        police_inside = police_inside or actor:HasTeam('police')
      end

      -- another actor's car rams a police car: a civilian's ram is always ignored, others only get a reaction now and then
      local rammer = bgNPC.Actors.Get(attacker)
      if police_inside and rammer and rammer:InVehicle() and (dmginfo:IsDamageType(DMG_CRUSH) or dmginfo:IsDamageType(DMG_VEHICLE)) then if rammer:IsCivilian() or not bgNPC.Util.Chance(RAM_REACTION_CHANCE) then return end end
      for k = 1, #passengers do
        local actor = passengers[k]
        if actor and actor:IsAlive() and not actor:HasProtectedVehicle() then
          local allied = actor:HasTeam(attacker)
          -- a shot through the car hits the occupant in full; a crash only shakes them
          local damage = dmginfo:GetDamage()
          if dmginfo:IsDamageType(DMG_CRUSH) or dmginfo:IsDamageType(DMG_VEHICLE) then damage = damage / math.random(2, 10) end
          if actor:InVehicle() then
            actor:TakeVehicleDamage(damage, attacker, dmginfo:GetInflictor())
          else
            actor:GetNPC():TakeDamage(damage, attacker, dmginfo:GetInflictor())
          end

          if not allied and actor:IsAlive() and actor:HasTeam('police') then
            actor:ExitVehicle()
          elseif not allied and actor:IsAlive() and math.random(0, 100) <= 5 then
            actor:ExitVehicle()
          end
        end
      end
    end
  end
end)
