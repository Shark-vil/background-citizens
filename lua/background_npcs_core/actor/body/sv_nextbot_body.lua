--[[
	NextBotBody: drives a bgn_nextbot entity (lua/entities/bgn_nextbot.lua).
	The bot follows graph waypoints or plans its own NavMesh route, according to the actor's route.

	Body choice: "bgn_actor_body npc|nextbot". The default is the regular game NPC, like in the old versions: other addons
	(model replacers, ragdoll and death mods, Bio-Annihilation 2, Followers...) see only real NPCs (IsNPC, OnNPCKilled).
	NextBot is opt-in for npc_citizen, npc_metropolice and npc_combine_s.
	The old value "auto" is the same as "npc".
--]]
local Body = bgNPC.Body
local NextBotBody = bgNPC.Class('BGN_NextBotBody', Body)
bgNPC.NextBotBody = NextBotBody
NextBotBody.CLASS = 'bgn_nextbot'
NextBotBody.SUPPORTED_CLASSES = {
  npc_citizen = true,
  npc_metropolice = true,
  npc_combine_s = true
}

local MOVE_AWAY_DISTANCE = 300
local cvar_body = CreateConVar('bgn_actor_body', 'npc', {FCVAR_ARCHIVE}, 'Background NPCs: actor body (npc - regular game NPCs, nextbot - requires a movement network; auto = npc)')
function NextBotBody:Init(actor, ent)
  Body.Init(self, actor, ent)
  ent:BGN_ResetHull() -- the spawner may have changed the model after Initialize
end

function NextBotBody:IsNextBot()
  return true
end

function NextBotBody:MoveTo(pos, run, use_navmesh)
  if not IsValid(self.ent) then return end
  if use_navmesh == nil then use_navmesh = bgNPC.Nav.BodyPathsItself(self) end
  self.ent:BGN_MoveTo(pos, run, use_navmesh)
end

function NextBotBody:StopMoving()
  if IsValid(self.ent) then self.ent:BGN_Stop() end
end

function NextBotBody:IsMoving()
  return IsValid(self.ent) and self.ent:BGN_IsMoving()
end

function NextBotBody:MoveAwayFromEnemy()
  local ent, enemy = self.ent, self:GetEnemy()
  if not IsValid(ent) or not IsValid(enemy) then return end
  local away = (ent:GetPos() - enemy:GetPos()):GetNormalized()
  away.z = 0
  self:MoveTo(ent:GetPos() + away * MOVE_AWAY_DISTANCE, true)
end

function NextBotBody:Cower()
  local ent = self.ent
  if not IsValid(ent) then return end
  ent:BGN_PlaySequence(ent:SelectWeightedSequence(ACT_COWER))
end

-- Maps the schedules the addon uses; the rest has no NextBot meaning.
function NextBotBody:RunSchedule(schedule)
  local ent = self.ent
  if not IsValid(ent) then return end
  if schedule == SCHED_MOVE_AWAY_FROM_ENEMY or schedule == SCHED_RUN_FROM_ENEMY then
    self:MoveAwayFromEnemy()
  elseif schedule == SCHED_IDLE_STAND or schedule == SCHED_NONE then
    ent:BGN_Stop()
  end
end

function NextBotBody:ClearSchedule()
  self:StopMoving()
end

function NextBotBody:IsBusyInCombat()
  return IsValid(self.ent) and self.ent:BGN_IsBusy()
end

-- Dispositions: the bot keeps its own table; an HL2 NPC that the bot hates is told to hate it back,
-- otherwise HL2 NPCs ignore NextBots.
function NextBotBody:SetDisposition(ent, disposition)
  if not IsValid(ent) then return end
  self.dispositions = self.dispositions or setmetatable({}, {
    __mode = 'k'
  })

  self.dispositions[ent] = disposition
  if disposition == D_HT and ent:IsNPC() and IsValid(self.ent) then ent:AddEntityRelationship(self.ent, D_HT, 99) end
end

function NextBotBody:GetDisposition(ent)
  return self.dispositions and self.dispositions[ent] or D_NU
end

function NextBotBody:SetEnemy(ent)
  if IsValid(self.ent) then self.ent:BGN_SetEnemy(ent) end
end

function NextBotBody:GetEnemy()
  return IsValid(self.ent) and self.ent:BGN_GetEnemy() or NULL
end

function NextBotBody:GetEnemyLastTimeSeen(ent)
  local bot = self.ent
  if not istable(self.enemy_seen) then
    self.enemy_seen = setmetatable({}, {
      __mode = 'k'
    })
  end

  if IsValid(bot) and IsValid(ent) and bot:CanSeeEnemy(ent) then self.enemy_seen[ent] = CurTime() end
  return self.enemy_seen[ent] or 0
end

function NextBotBody:SetAlertLevel(level)
  if IsValid(self.ent) then self.ent:BGN_SetAlert(level) end
end

function NextBotBody:GiveWeapon(weapon_class)
  if not IsValid(self.ent) then return NULL end
  return self.ent:Give(weapon_class)
end

function NextBotBody:GetActiveWeapon()
  local weapon = IsValid(self.ent) and self.ent:GetActiveWeapon() or NULL
  return IsValid(weapon) and not weapon.bgn_carried_item and weapon or NULL
end

function NextBotBody:RemoveActiveWeapon()
  if IsValid(self.ent) then self.ent:BGN_RemoveWeapon() end
end

function NextBotBody:PlaySequence(sequence_id)
  return IsValid(self.ent) and self.ent:BGN_PlaySequence(sequence_id)
end

function NextBotBody:StopSequence()
  if IsValid(self.ent) then self.ent:BGN_StopSequence() end
end

-- @return string entity class to create for an actor of this NPC class
function NextBotBody.ResolveClass(npc_class)
  if cvar_body:GetString() ~= 'nextbot' or not NextBotBody.SUPPORTED_CLASSES[npc_class] then return npc_class end
  if not navmesh.IsLoaded() and (not bgNPC.Nav or bgNPC.Nav.Count() == 0) then return npc_class end
  return NextBotBody.CLASS
end
