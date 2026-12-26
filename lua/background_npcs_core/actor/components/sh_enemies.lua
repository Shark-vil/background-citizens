local Actor = bgNPC.Actor
local Assert = bgNPC.Assert
local H = Actor.Helpers
--
-- ---------------------------------------------------------------------------
-- Enemies
-- ---------------------------------------------------------------------------
-- Only personal sightings update the observed position. Radio reports copy
-- the source timestamp in ShareEnemyMemory instead.
function Actor:RememberSight(enemy)
  self.enemy_last_seen = self.enemy_last_seen or {}
  self.enemy_last_position = self.enemy_last_position or {}
  local now = CurTime()
  self.enemy_last_seen[enemy] = now
  -- The inspector must distinguish personal sight from a newer radio report.
  if enemy:IsPlayer() then
    self.player_last_sighted = self.player_last_sighted or {}
    self.player_last_sighted[enemy] = now
  end
  self.enemy_last_position[enemy] = enemy:GetPos()
end

local function SeesEnemy(npc, enemy)
  if enemy:IsPlayer() then return bgNPC.Vision.SeesPlayer(npc, enemy, 'memory') end
  return bgNPC.Vision.HasLineOfSight(npc, enemy, 'memory')
end

-- @param ent entity enemy (NPC, NextBot or player)
-- @param reaction string|nil 'fear' makes the NPC afraid instead of hostile
-- @param always_visible boolean|nil the enemy is never forgotten when out of sight
function Actor:AddEnemy(ent, reaction, always_visible)
  Assert.Arg(1, ent, 'entity|actor|nil', 'ACTOR:AddEnemy')
  Assert.Arg(2, reaction, 'string|nil', 'ACTOR:AddEnemy')
  Assert.Arg(3, always_visible, 'boolean|nil', 'ACTOR:AddEnemy')
  if not self.mechanics.enemies_controller then return end
  if bgNPC.Modes.IsPeaceful() then return end
  if istable(ent) then ent = ent:GetNPC() end
  if not IsValid(ent) or bgNPC.Combat.IsIgnored(ent) then return end
  if ent:IsPlayer() and not ent:Alive() then return end
  -- also an actor seated in a car: its body is a Decent Vehicle entity
  if not bgNPC.Combat.IsAttacker(ent) then return end
  if not self:IsAlive() then return end
  local npc = self.npc
  if npc == ent or bgNPC.Table.HasValue(self.enemies, ent) then return end
  if self:HasTeam(ent) then return end
  if hook.Run('BGN_AddActorEnemy', self, ent) then return end
  local relationship = reaction == 'fear' and D_FR or D_HT
  self.enemies_count = self.enemies_count + 1
  self.enemies[self.enemies_count] = ent
  -- Search grace is not evidence that the observer saw the target.
  self.enemy_added_at = self.enemy_added_at or {}
  self.enemy_added_at[ent] = CurTime()
  if SeesEnemy(npc, ent) or (not ent:IsPlayer() and bgNPC.Modules.Get('wanted'):HasWanted(ent)) then
    self:RememberSight(ent)
  end

  if always_visible then
    self.enemies_always_visible_count = self.enemies_always_visible_count + 1
    self.enemies_always_visible[self.enemies_always_visible_count] = ent
  end

  -- Native NPCs can swing before the next defense update.
  if SERVER and self:HasTeam('police') and self:IsMeleeWeapon() and not bgNPC.Combat.CanPoliceUseStunstick(self, ent) then
    self:FoldWeapon()
    self:PrepareWeapon()
  end
  local body = self.body
  if body then
    body:SetDisposition(ent, relationship)
    body:SetAlertLevel(relationship == D_HT and 'combat' or 'alert')
    -- the body would otherwise get its enemy on the next EnemiesRecalculate, up to a second later
    if not IsValid(body:GetEnemy()) then body:SetEnemy(ent, self.enemy_last_position and self.enemy_last_position[ent]) end
  end

  if SERVER and bgNPC.DebugInspector then bgNPC.DebugInspector.Emit(self, 'enemy_added', ent) end
end

-- A car can remain valid after its occupant leaves or is forgotten.
local function ReleaseEnemyVehicle(actor)
  local car = actor.enemy_vehicle
  actor.enemy_vehicle = nil
  local body = actor.body
  if not body or not IsValid(car) then return end
  if body:GetEnemy() == car then body:SetEnemy(NULL) end
  body:SetDisposition(car, D_NU)
end

-- @param ent entity|nil enemy to remove
-- @param index number|nil enemy index, takes priority over ent
-- @return number enemies count after removal
function Actor:RemoveEnemy(ent, index)
  Assert.Arg(2, index, 'number|nil', 'ACTOR:RemoveEnemy')
  if not self.mechanics.enemies_controller then return self.enemies_count end
  if index then ent = self.enemies[index] end
  if ent == nil then return self.enemies_count end
  if hook.Run('BGN_RemoveActorEnemy', self, ent) then return self.enemies_count end
  if self.traffic_offenders then self.traffic_offenders[ent] = nil end
  local old_count = self.enemies_count
  local body = self.body
  if ent == self.walkTarget then self.walkTarget = NULL end
  if ent == self.combat_enemy then
    ReleaseEnemyVehicle(self)
    self.combat_enemy = nil
  end
  if body and IsValid(ent) then
    body:SetDisposition(ent, self:HasTeam(ent) and D_LI or D_NU)
    if body.ForgetEnemy then
      body:ForgetEnemy(ent)
    elseif body:GetEnemy() == ent then
      body:SetEnemy(NULL)
    end
  end

  if index and self.enemies[index] == ent then
    table.remove(self.enemies, index)
  else
    table.RemoveByValue(self.enemies, ent)
  end

  table.RemoveByValue(self.enemies_always_visible, ent)
  if self.player_last_sighted then self.player_last_sighted[ent] = nil end
  if self.enemy_added_at then self.enemy_added_at[ent] = nil end
  if self.enemy_damage_at then self.enemy_damage_at[ent] = nil end
  if self.enemy_last_seen then self.enemy_last_seen[ent] = nil end
  if self.enemy_last_position then self.enemy_last_position[ent] = nil end
  self.enemies_count = #self.enemies
  self.enemies_always_visible_count = #self.enemies_always_visible
  if old_count > 0 and self.enemies_count == 0 then hook.Run('BGN_ResetEnemiesForActor', self) end
  return self.enemies_count
end

function Actor:RemoveAllEnemies()
  if not self.mechanics.enemies_controller then return end
  for i = self.enemies_count, 1, -1 do
    self:RemoveEnemy(nil, i)
  end

  -- Hooks may reject a removal; make sure the list is consistent anyway.
  if self.enemies_count ~= 0 then
    self.traffic_offenders = nil
    self.player_last_sighted = nil
    self.enemy_added_at = nil
    self.enemy_damage_at = nil
    self.enemy_last_seen = nil
    self.enemy_last_position = nil
    self.enemies = {}
    self.enemies_count = 0
    self.enemies_always_visible = {}
    self.enemies_always_visible_count = 0
    hook.Run('BGN_ResetEnemiesForActor', self)
  end
end

-- @param ent entity|actor
function Actor:HasEnemy(ent)
  if istable(ent) and ent.isBgnClass then ent = ent.npc end
  if not IsValid(ent) then return false end
  if SERVER and self:HasTeam(ent) then return false end
  return bgNPC.Table.HasValue(self.enemies, ent)
end

function Actor:EnemiesCount()
  return self.enemies_count
end

function Actor:HasNoEnemies()
  return self.enemies_count == 0
end

local ENEMY_FORGET_TIME = 60
local CALM_ENEMY_FORGET_TIME = 20
local FEAR_STATES = {'fear', 'run_from_danger', 'dyspnea_danger'}
local FLIGHT_AFTER_CONTACT = 5

-- Reports carry the original observation time. Damage opens a search
-- without disclosing a position, even if a different player hits us next.
function Actor:GetThreatContactTime(enemy)
  local seen = self.enemy_last_seen and self.enemy_last_seen[enemy]
  local hit = self.enemy_damage_at and self.enemy_damage_at[enemy]
  if hit and (not seen or hit > seen) then return hit end
  return seen
end

local function LastContact(actor, enemy)
  local seen = actor:GetThreatContactTime(enemy) or (actor.enemy_added_at and actor.enemy_added_at[enemy]) or 0
  if actor.last_attacker == enemy then return math.max(seen, actor.last_attacked_at or 0) end
  return seen
end

-- A hidden player must not mask another active threat or steer a fleeing
-- civilian from behind a wall. Unknown positions still allow a short fright.
function Actor:GetFearThreat()
  local nearest, position, distance
  for _, enemy in ipairs(self.enemies) do
    if bgNPC.Util.IsLivingEntity(enemy) then
      local pos
      if enemy:IsPlayer() then
        if CurTime() - LastContact(self, enemy) <= FLIGHT_AFTER_CONTACT then
          pos = self.enemy_last_position and self.enemy_last_position[enemy]
          if not pos and not nearest then nearest = enemy end
        end
      else
        pos = enemy:GetPos()
      end

      if pos then
        local d = self:GetPos():DistToSqr(pos)
        if not distance or d < distance then nearest, position, distance = enemy, pos, d end
      end
    end
  end
  return nearest, position
end

-- Removes dead enemies, forgets enemies that were not seen for a long time
-- and points the body at the selected combat target.
function Actor:EnemiesRecalculate()
  if not self.mechanics.enemies_controller then return end
  local body = self.body
  if not body or not body:IsValid() then return end
  self.enemies_count = #self.enemies
  self.enemies_always_visible_count = #self.enemies_always_visible
  for i = self.enemies_count, 1, -1 do
    local enemy = self.enemies[i]
    local alive = bgNPC.Util.IsLivingEntity(enemy)
    if not alive or self:HasTeam(enemy) then
      if not alive and IsValid(enemy) and self:HasTeam('police') then self:Voice('police_target_down') end
      self:RemoveEnemy(nil, i)
    elseif (enemy.bgn_always_visible and not enemy:IsPlayer()) or SeesEnemy(self.npc, enemy) then
      self:RememberSight(enemy)
      -- A frightened actor stops fearing an actor that has not fought for a while, even in plain sight.
      if not enemy:IsPlayer() and self:HasState(FEAR_STATES) and not bgNPC.Combat.IsFighting(enemy) and not bgNPC.Modules.Get('wanted'):HasWanted(enemy) then
        self.enemy_calm_since = self.enemy_calm_since or {}
        self.enemy_calm_since[enemy] = self.enemy_calm_since[enemy] or CurTime()
        if self.enemy_calm_since[enemy] + CALM_ENEMY_FORGET_TIME < CurTime() then
          self.enemy_calm_since[enemy] = nil
          self:RemoveEnemy(enemy)
        end
      elseif self.enemy_calm_since then
        self.enemy_calm_since[enemy] = nil
      end
    else
      -- NPC pursuit writes refresh engine memory too; only sightings/reports may extend our search.
      local last_seen = self.enemy_last_seen and self.enemy_last_seen[enemy]
      last_seen = last_seen or (self.enemy_added_at and self.enemy_added_at[enemy]) or 0
      local scared = enemy:IsPlayer() and not self:HasTeam('police') and self:HasState(FEAR_STATES)
      local timeout = scared and CALM_ENEMY_FORGET_TIME or ENEMY_FORGET_TIME
      if scared then last_seen = LastContact(self, enemy) end
      if last_seen + timeout < CurTime() and (scared or not bgNPC.Modules.Get('wanted'):HasWanted(enemy))
        and not bgNPC.Table.HasValue(self.enemies_always_visible, enemy) then
        if self:HasTeam('police') then self:Voice('police_target_lost') end
        self:RemoveEnemy(enemy)
      end
    end
  end

  local enemy = self:GetEnemy()
  -- Keep the occupant in memory, but aim at the chassis that blocks shots at the seat.
  local vehicle
  if IsValid(enemy) then
    local seat, parent = bgNPC.Vision.CarOf(enemy)
    vehicle = parent or seat
  end

  if self.enemy_vehicle ~= vehicle then ReleaseEnemyVehicle(self) end
  self.enemy_vehicle = vehicle
  if vehicle then body:SetDisposition(vehicle, D_HT) end
  body:SetEnemy(vehicle or enemy, self.enemy_last_position and self.enemy_last_position[enemy])
end

-- Preserve the normal combat order within each tier. Only officers assigned to
-- suppress sustained NPC fire may leave a living player to the rest of the patrol.
function Actor:GetEnemy()
  local function Valid(enemy)
    return bgNPC.Util.IsLivingEntity(enemy) and self:HasEnemy(enemy)
  end

  local now = CurTime()
  local cover = self.cover_attacker
  if cover then
    local target = cover:GetNPC()
    if now < self.cover_until and Valid(target) then
      self.combat_enemy = target
      return target
    end
    self.cover_attacker = nil
  end

  local enemy = self.last_attacker
  if now - (self.last_attacked_at or 0) > 5 or not Valid(enemy) then
    enemy = self.siege and self.siege.enemy
    if not Valid(enemy) then enemy = self.squad and self.squad.enemy end
    if not Valid(enemy) then enemy = self.combat_enemy end
    if not Valid(enemy) then enemy = nil end
  end

  -- Keep a stable player target when an NPC hits us or the squad changes focus.
  local previous = self.combat_enemy
  if not enemy or not enemy:IsPlayer() then
    if IsValid(previous) and previous:IsPlayer() and Valid(previous) then
      enemy = previous
    elseif not enemy or self.enemies_count > 1 then
      local player, player_distance, nearest, distance
      for _, candidate in ipairs(self.enemies) do
        if bgNPC.Util.IsLivingEntity(candidate) and not self:HasTeam(candidate) then
          local d = self:GetPos():DistToSqr(candidate:GetPos())
          if candidate:IsPlayer() then
            if not player_distance or d < player_distance then player, player_distance = candidate, d end
          elseif not distance or d < distance then
            nearest, distance = candidate, d
          end
        end
      end
      enemy = player or enemy or nearest
    end
  end

  self.combat_enemy = enemy
  return enemy or NULL
end

function Actor:ShareEnemyMemory(source, enemy)
  if not self:HasEnemy(enemy) then return false end
  local pos = source.enemy_last_position and source.enemy_last_position[enemy]
  local seen = source.enemy_last_seen and source.enemy_last_seen[enemy]
  if not pos or not seen or CurTime() - seen > ENEMY_FORGET_TIME then return false end
  if self.enemy_last_seen and (self.enemy_last_seen[enemy] or -math.huge) >= seen then return false end
  self.enemy_last_position = self.enemy_last_position or {}
  self.enemy_last_seen = self.enemy_last_seen or {}
  self.enemy_last_position[enemy], self.enemy_last_seen[enemy] = Vector(pos), seen
  return true
end

function Actor:GetFirstEnemy()
  return H.FindFirstValid(self.enemies, 1, self.enemies_count, 1)
end

function Actor:GetLastEnemy()
  return H.FindFirstValid(self.enemies, self.enemies_count, 1, -1)
end

function Actor:GetNearEnemy()
  if not IsValid(self.npc) then return NULL end
  return H.FindNearest(self.enemies, self.enemies_count, self.npc:GetPos())
end
