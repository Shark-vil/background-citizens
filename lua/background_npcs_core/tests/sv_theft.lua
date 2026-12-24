-- Load the three integrations without changing live inventories, balances or hooks.
local function World(mode)
  local hooks = {}
  local env = setmetatable({
    engine = {ActiveGamemode = function() return mode end},
    hook = {Add = function(_, name, fn) hooks[name] = fn end},
    bgNPC = {Actors = {Get = function(ent) return ent.actor end}, Table = bgNPC.Table},
    IsValid = function(ent) return istable(ent) end,
    ents = {Create = function() end}
  }, {__index = _G})
  for _, name in ipairs({'sandbox', 'darkrp', 'n2money'}) do
    local chunk = assert(CompileFile('background_npcs_core/systems/steal_money/sv_' .. name .. '.lua'))
    setfenv(chunk, env)()
  end

  local thief = {bgn_is_stealer = true}
  function thief:GetNPC() return self end
  function thief:GetPos() return vector_origin end
  function thief:GetUp() return vector_up end
  function thief:GetForward() return Vector(1, 0, 0) end
  return hooks, thief, env
end

bgNPC.Test.Add('theft.unsupported_victims', function(check)
  local sandbox, thief = World('sandbox')
  local bot = {}
  function bot:IsPlayer() return false end
  function bot:GetActiveWeapon() return {} end
  function bot:GetNWString() return 'pending' end
  sandbox.BGN_Sandbox_StealMoney(thief, bot, true)
  sandbox.BGN_nMoney2_StealMoney(thief, bot, true)
  local darkrp = World('darkrp')
  darkrp.BGN_DarkRp_StealMoney(thief, bot, true)
  check(not thief.bgn_weaponStealData and not thief.bgn_nMoney2Steal and not thief.bgn_moneySteal, 'unsupported targets have nothing to transfer')
end)

local function Attempt()
  local scene = {now = 0, outcomes = {}, states = {}, hooks = {}, entities = {}}
  local env = setmetatable({
    CurTime = function() return scene.now end,
    ents = {FindInSphere = function() return scene.entities end},
    hook = {
      Add = function(_, id, fn) scene.hooks[id] = fn end,
      Run = function(event, _, _, success)
        if event == 'BGN_StealFinish' then table.insert(scene.outcomes, success) end
      end,
    },
    bgNPC = {
      Util = {
        IsLivingEntity = function(ent) return ent and ent.alive end,
        IsInView = function(ent) return ent.looking end,
      },
      Modes = {IsPeaceful = function() return false end},
      Combat = {IsIgnored = function() return false end},
      Actors = {Get = function(ent) return ent.actor end},
      Vision = {HasLineOfSight = function(ent) return not ent.blocked end},
      States = {Register = function(name, _, state) scene.states[name] = state end},
    },
  }, {__index = _G})
  local chunk = assert(CompileFile('background_npcs_core/brain/fsm/states/sv_steal.lua'))
  setfenv(chunk, env)()

  local function Body(x, is_player)
    local ent = {pos = Vector(x, 0, 0), alive = true}
    function ent:GetPos() return self.pos end
    ent.WorldSpaceCenter = ent.GetPos
    function ent:IsPlayer() return is_player end
    function ent:InVehicle() return false end
    function ent:EmitSound() end
    return ent
  end

  local npc, victim = Body(0, false), Body(40, true)
  local thief = {walkPath = {}, weapon = 'weapon_pistol'}
  function thief:GetNPC() return npc end
  function thief:InVehicle() return false end
  function thief:HasState(state) return self.state == state end
  function thief:GetStateData() return self.data end
  function thief:SetState(state, data) self.state, self.data = state, data end
  function thief:ClearSchedule() end
  function thief:StopWalk() end
  function thief:PlayStaticSequence() return false end
  function thief:GetDistantPointToPoint() return Vector(-800, 0, 0) end
  function thief:WalkToPos(_, movement) self.movement = movement end
  npc.actor = thief
  scene.entities = {npc, victim}
  local state, data = scene.states.steal.pre_start(thief, 'steal')
  thief:SetState(state, data)
  return scene, thief, victim
end

bgNPC.Test.Add('theft.attempt_and_escape', function(check)
  local scene, thief, victim = Attempt()
  victim.looking = true
  scene.states.steal.update(thief, thief.state, thief.data)
  check(not thief.data.attempt_until and #scene.outcomes == 0, 'looking at the approach does not trigger theft')

  victim.looking = false
  scene.states.steal.update(thief, thief.state, thief.data)
  scene.now = 5
  scene.states.steal.update(thief, thief.state, thief.data)
  check(thief.state == 'steal_escape' and scene.outcomes[1] == true, 'unsupported animation still completes the attempt once')
  scene.states.steal_escape.update(thief, thief.state, thief.data)
  check(thief.movement == 'run' and #scene.outcomes == 1, 'an armed thief runs without entering combat')
  local retaliator = scene.hooks.BGN_StealTargetSet(victim, thief:GetNPC())
  check(retaliator == thief:GetNPC(), 'only the current victim can retaliate during the escape')
end)

bgNPC.Test.Add('theft.detection_and_interruption', function(check)
  local scene, thief, victim = Attempt()
  scene.states.steal.update(thief, thief.state, thief.data)
  victim.looking = true
  victim.blocked = true
  scene.states.steal.update(thief, thief.state, thief.data)
  check(#scene.outcomes == 0, 'an obstructed victim cannot catch the thief')
  victim.blocked = false
  scene.states.steal.update(thief, thief.state, thief.data)
  check(scene.outcomes[1] == false and thief.state == 'steal_escape', 'a caught thief escapes without transferring loot')

  scene, thief, victim = Attempt()
  scene.states.steal.update(thief, thief.state, thief.data)
  victim.pos = Vector(300, 0, 0)
  scene.now = 5
  scene.states.steal.update(thief, thief.state, thief.data)
  check(#scene.outcomes == 0 and thief.state == 'steal_escape', 'a moving victim cancels the transfer')
end)

bgNPC.Test.Add('theft.recovery', function(check)
  local hooks, thief, env = World('sandbox')
  local bot = {actor = {}}
  function bot:IsPlayer() return false end
  function bot:IsNPC() return false end
  function bot:IsNextBot() return true end
  function bot.actor:HasTeam(team) return self.team == team end

  local weapon = {}
  function weapon:SetPos() end
  function weapon:Spawn() self.clip = 18 end
  function weapon:SetClip1(value) self.clip = value end
  function weapon:SetClip2(value) self.secondary = value end
  thief.bgn_weaponStealData = {class = 'weapon_pistol', clip1 = 7, clip2 = 0}
  thief.bgn_nMoney2Steal = 10
  local recover = hooks.BGN_Sandbox_DropStealMoney
  recover(bot, thief)
  check(thief.bgn_weaponStealData, 'civilian hits do not release loot')
  bot.actor.team = 'police'
  recover(bot, thief)
  hooks.BGN_nMoney2_DropStealMoney(bot, thief)
  check(thief.bgn_weaponStealData and thief.bgn_nMoney2Steal == 10, 'failed creation must retain loot')
  env.ents.Create = function() return weapon end
  recover(bot, thief)
  check(not thief.bgn_weaponStealData and weapon.clip == 7 and weapon.secondary == 0, 'a police NextBot recovers the saved clips after spawn')
end)
