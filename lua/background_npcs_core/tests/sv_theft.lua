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
  local scene = {now = 0, outcomes = {}, states = {}, hooks = {}, entities = {}, actors = {}, lines = {}}
  local env = setmetatable({
    CurTime = function() return scene.now end,
    GetConVar = function() return {GetBool = function() return true end} end,
    math = setmetatable({
      random = function(_, upper) return upper and 4 or scene.reaction end,
    }, {__index = math}),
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
        Chance = function(percent) return percent == 30 and scene.noticed end,
      },
      Modes = {IsPeaceful = function() return false end},
      Combat = {
        IsIgnored = function() return false end,
        CanWitness = function(actor, target)
          return actor.npc.looking and not actor.npc.blocked and actor.npc ~= target and actor.hidden ~= target
        end,
      },
      Actors = {
        Get = function(ent) return ent.actor end,
        GetInRadius = function() return scene.actors end,
      },
      Conversation = {
        Say = function(actor, id) scene.lines[actor] = id end,
        Animate = function(actor, mood) actor.animation = mood end,
      },
      Modules = {Get = function()
        return {Surrender = function(_, thief, officer)
          scene.arrested = thief
          officer:SetState('arrest')
          return true
        end}
      end},
      Vision = {HasLineOfSight = function(ent) return not ent.blocked end},
      States = {Register = function(name, _, state) scene.states[name] = state end},
    },
  }, {__index = _G})
  local chunk = assert(CompileFile('background_npcs_core/brain/fsm/states/sv_steal.lua'))
  setfenv(chunk, env)()

  local function Body(x, is_player)
    local ent = {pos = Vector(x, 0, 0), alive = true, health = 10, angles = Angle()}
    function ent:GetPos() return self.pos end
    ent.WorldSpaceCenter = ent.GetPos
    function ent:IsPlayer() return is_player end
    function ent:InVehicle() return false end
    function ent:EmitSound() end
    function ent:GetAngles() return self.angles end
    function ent:SetAngles(angles) self.angles = angles end
    function ent:Health() return self.health end
    function ent:SetHealth(health) self.health = health end
    return ent
  end

  local npc, victim = Body(0, false), Body(40, true)
  function scene.Actor(body, team)
    local actor = {npc = body, state = 'walk', walkPath = {}, weapon = 'weapon_pistol'}
    function actor:GetNPC() return self.npc end
    function actor:GetPos() return self.npc:GetPos() end
    function actor:GetType() return team == 'bandits' and 'thief' or 'citizen' end
    function actor:IsAlive() return self.npc.alive end
    function actor:HasTeam(name) return name == team end
    function actor:HasNoEnemies() return true end
    function actor:IsStateLock() return false end
    function actor:IsStateDelay() return false end
    function actor:GetData() return {} end
    function actor:IsWanted() return false end
    function actor:InVehicle() return false end
    function actor:EqualStateGroup(group) return self.state == 'walk' and group == 'calm' end
    function actor:HasState(state) return self.state == state end
    function actor:GetStateData() return self.data end
    function actor:SetState(state, data)
      self.state, self.data = state, data
      return true
    end
    function actor:ClearSchedule() end
    function actor:StopWalk() end
    function actor:PlayStaticSequence() return false end
    function actor:GetDistantPointToPoint() return Vector(-800, 0, 0) end
    function actor:WalkToPos(_, movement) self.movement = movement end
    body.actor = actor
    table.insert(scene.actors, actor)
    return actor
  end

  scene.Body = Body
  local thief = scene.Actor(npc, 'bandits')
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

bgNPC.Test.Add('theft.victim_reactions_and_police', function(check)
  for reaction = 1, 3 do
    local scene, thief, body = Attempt()
    local victim = scene.Actor(body, 'residents')
    local bystander = scene.Actor(scene.Body(90), 'residents')
    bystander.npc.looking = true
    scene.states.steal.update(thief, thief.state, thief.data)
    scene.reaction = reaction
    scene.noticed = true
    scene.now = 5
    scene.states.steal.update(thief, thief.state, thief.data)
    check(scene.outcomes[1] == true and bystander.state == 'walk', 'a completed theft never recruits civilian witnesses')
    if reaction == 1 then
      check(scene.lines[victim] == 'theft_call_police' and victim.state == 'walk', 'a call for police leaves the victim out of combat')
    elseif reaction == 2 then
      check(scene.lines[victim] == 'theft_shout' and victim.state == 'walk', 'shouting does not start a chase')
    else
      check(victim.state == 'steal_pursuit' and thief.state == 'steal_escape', 'only the victim chases for a punch')
      thief.npc.health = 2
      scene.states.steal_pursuit.update(victim, victim.state, victim.data)
      check(thief.npc.health == 1 and victim.animation == 'punch' and victim.state == 'walk',
        'the victim lands one nonlethal punch and breaks off')
    end
  end

  local scene, thief, body = Attempt()
  local nearest = scene.Actor(scene.Body(48), 'police')
  local farther = scene.Actor(scene.Body(75), 'police')
  nearest.npc.looking, farther.npc.looking = true, true
  scene.states.steal.update(thief, thief.state, thief.data)
  check(nearest.state == 'walk' and farther.state == 'walk', 'the approach alone is not actionable')
  scene.states.steal.update(thief, thief.state, thief.data)
  check(scene.outcomes[1] == false and nearest.state == 'steal_pursuit' and farther.state == 'walk',
    'a witnessed attempt starts one police pursuit and stops the transfer')
  scene.states.steal_pursuit.update(nearest, nearest.state, nearest.data)
  check(scene.arrested == thief and nearest.state == 'arrest', 'a police officer in reach hands off to arrest')

  scene, thief, body = Attempt()
  local victim = scene.Actor(body, 'residents')
  local responding = scene.Actor(scene.Body(80), 'police')
  responding.npc.looking = true
  responding.hidden = body
  scene.reaction = 1
  scene.noticed = true
  scene.states.steal.update(thief, thief.state, thief.data)
  scene.now = 5
  scene.states.steal.update(thief, thief.state, thief.data)
  check(scene.lines[victim] == 'theft_call_police' and responding.state == 'steal_pursuit' and scene.outcomes[1] == true,
    'an officer who missed the attempt can respond to the victim’s call')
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
