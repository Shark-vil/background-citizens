-- Run the real registry, witness, damage and removal hooks without touching live actors.
local function World(reverse)
  local w = setmetatable({kills = 0, credits = 0}, {__index = _G})
  w.BGN_ACTOR = {} -- sh_actor also installs the compatibility constructor
  w.now = 100
  w.CurTime = function() return w.now end
  local events = {}
  local function Ignore() end
  local function No() return false end
  w.IsValid = function(ent) return istable(ent) and ent.valid == true end
  w.hook = {}
  function w.hook.Add(event, id, fn)
    local handlers = events[event] or {}
    events[event] = handlers
    handlers[id] = fn
  end

  function w.hook.Remove(event, id)
    if events[event] then events[event][id] = nil end
  end

  function w.hook.Run(event, ...)
    local handlers = events[event] or {}
    local ids = {}
    for id in pairs(handlers) do ids[#ids + 1] = id end
    table.sort(ids, function(a, b)
      if reverse then return a > b end
      return a < b
    end)
    for _, id in ipairs(ids) do
      local result = handlers[id](...)
      if result ~= nil then return result end
    end
  end

  w.bgNPC = {
    Actors = {}, Assert = {Arg = Ignore}, Tasks = {Add = Ignore, Remove = Ignore},
    Net = {Send = Ignore, Receive = Ignore}, Body = {For = Ignore},
    Combat = {
      ResolveVehicleAttacker = function(a) return a end,
      IsAttacker = w.IsValid, IsIgnored = No, IsCrossfire = No, IsTrafficHit = No,
      RecordAssistance = Ignore
    },
    Statistics = {
      AddKill = function() w.credits = w.credits + 1 end,
      Reset = Ignore, GetSum = function() return 0 end
    }
  }
  w.GetConVar = function() return {GetFloat = function() return 0 end} end
  w.ents = {Create = Ignore}
  w.timer = {Create = Ignore, Simple = function(_, callback) w.delayed = callback end}
  w.DamageInfo = function()
    return {
      SetDamage = function(self, amount) self.amount = amount end,
      GetDamage = function(self) return self.amount end,
      SetAttacker = Ignore, SetInflictor = Ignore
    }
  end

  for _, path in ipairs({
    'core/sh_class', 'core/sh_util', 'api/sh_actors', 'actor/sh_actor', 'actor/components/sh_vehicle',
    'actor/events/sv_killed_actor', 'spawner/sv_actor_remover', 'api/sv_police_force'
  }) do
    setfenv(assert(CompileFile('background_npcs_core/' .. path .. '.lua')), w)()
  end
  w.bgNPC.Util.Log = Ignore
  w.Entity = function()
    local npc = {
      valid = true, hp = 10, IsPlayer = No, SetNW2Bool = Ignore,
      EntIndex = function() return 1 end, GetPos = function() return Vector() end,
      Health = function(self) return self.hp end,
      SetHealth = function(self, hp) self.hp = hp end
    }
    function npc:Remove()
      w.hook.Run('EntityRemoved', self)
      self.valid = false
    end
    return npc
  end
  w.shooter = w.Entity()
  w.victim = w.Entity()
  w.actor = setmetatable({
    npc = w.victim, uid = 22, type = 'citizen', data = {}, mechanics = {},
    HasEnemy = No, HasTeam = No, GetName = function() return 'victim' end
  }, w.bgNPC.Actor)
  w.victim.isBgnActor, w.victim.BGN_ACTOR_OBJECT = true, w.actor
  w.bgNPC.Actors.Register(w.actor)
  w.hook.Add('BGN_OnKilledActor', 'Observe', function(actor)
    w.kills = w.kills + 1
    w.seated = actor:InVehicle()
  end)
  w.hook.Run('EntityTakeDamage', w.victim, {
    GetAttacker = function() return w.shooter end, GetInflictor = Ignore
  })
  return w
end

bgNPC.Test.Add('death.vehicle_dispatch', function(check)
  for _, reverse in ipairs({false, true}) do
    local w = World(reverse)
    w.actor.vehicle_body = {health = 10}
    w.actor.vehicle = {IsValid = function() return true end, RemovePassenger = function() end}
    w.actor:TakeVehicleDamage(2, w.shooter)
    check(w.actor:IsAlive() and w.kills == 0, 'a nonlethal hit preserves the binding')
    w.hook.Add('BGN_PostVehicleDamage', 'NestedHit', function(actor)
      check(not actor:IsAlive() and not actor.is_removed, 'queries leave a dying occupant bound')
      actor:TakeVehicleDamage(8, w.shooter)
    end)
    w.actor:TakeVehicleDamage(8, w.shooter)
    w.hook.Run('OnNPCKilled', w.victim, w.shooter)
    check(w.kills == 1 and w.credits == 1 and w.seated, 'all listeners see one seated death')
    check(w.actor.is_removed and not w.victim.valid, 'detach and remove after dispatch')
  end
end)

bgNPC.Test.Add('death.missing_visual', function(check)
  local w = World()
  w.actor.vehicle_body = {health = 10}
  w.actor.vehicle = {IsValid = function() return true end, RemovePassenger = function() end}
  w.victim:Remove()
  setmetatable(w.victim, {__newindex = function() error('write to removed visual') end})
  w.actor:TakeVehicleDamage(10, w.shooter)
  w.delayed()
  check(w.kills == 1 and w.credits == 1 and w.seated, 'delayed seat recovery cannot lose or repeat a death')
end)

bgNPC.Test.Add('death.removal_attribution', function(check)
  for _, reverse in ipairs({false, true}) do
    for _, reason in ipairs({'live', 'arrest', 'fade', 'cleanup', 'explicit', 'dead', 'notified'}) do
      local w = World(reverse)
      local npc = w.victim
      if reason ~= 'live' then npc.hp = 0 end
      if reason == 'arrest' then npc.bgn_arrested = true end
      if reason == 'fade' then npc.bgn_fade_remove = true end
      if reason == 'cleanup' then w.hook.Run('PreCleanupMap') end
      if reason == 'notified' then
        w.hook.Run('OnNPCKilled', npc, w.shooter)
        w.hook.Run('OnNPCKilled', npc, w.shooter)
      end
      if reason == 'explicit' then w.actor:Remove() else npc:Remove() end
      local expected = (reason == 'dead' or reason == 'notified') and 1 or 0
      check(w.kills == expected and w.credits == expected and w.actor.is_removed, reason .. ' removal')
    end
  end
end)

bgNPC.Test.Add('death.replaced_body', function(check)
  local w = World(true)
  local replacement = w.Entity()
  w.bgNPC.Actors.Rebind(w.actor, replacement)
  w.victim:Remove()
  check(w.actor:IsAlive(), 'a stale callback cannot retire the new body')
  replacement.hp = 0
  replacement:Remove()
  check(w.kills == 0, 'damage to a previous body cannot credit a later removal')
end)

bgNPC.Test.Add('death.danger_tracks_character', function(check)
  local w = World()
  w.GetConVar = function() return {GetBool = function() return true end} end
  w.bgNPC.cfg = {spawn_danger_groups = {}}
  setfenv(assert(CompileFile('background_npcs_core/systems/sh_spawn_danger.lua')), w)()
  setfenv(assert(CompileFile('background_npcs_core/systems/sv_spawn_danger.lua')), w)()
  local data = {spawn_danger = 'test'}
  local victim = {
    GetNPC = function() return w.shooter end,
    RemoveActor = function() end,
    GetData = function() return data end,
    InVehicle = function() return false end,
  }
  w.hook.Run('BGN_OnKilledActor', victim, w.victim)
  local blocked = w.bgNPC.SpawnDanger.IsBlocked
  check(blocked(data, Vector()), 'initial zone exists')
  local seat = w.Entity()
  w.actor.vehicle_body = {health = 10}
  w.actor.vehicle = {IsValid = function() return true end}
  w.bgNPC.Actors.Rebind(w.actor, seat)
  w.victim:Remove()
  check(blocked(data, Vector()), 'boarding preserves the zone')
  seat:Remove()
  check(blocked(data, Vector()), 'lost visual during seat recovery is not a death')
  local restored = w.Entity()
  w.actor.vehicle_body, w.actor.vehicle = nil, nil
  w.bgNPC.Actors.Rebind(w.actor, restored)
  w.delayed()
  check(blocked(data, Vector()), 'the zone follows the restored body')
  w.hook.Run('OnNPCKilled', restored, w.shooter)
  check(not blocked(data, Vector()), 'actual death clears the original zone')
end)

bgNPC.Test.Add('theft.rebind_and_recovery', function(check)
  local w = World()
  w.bgNPC.States = {Register = function() end}
  w.engine = {ActiveGamemode = function() return 'sandbox' end}
  for _, path in ipairs({'brain/fsm/states/sv_steal', 'systems/steal_money/sv_sandbox'}) do
    setfenv(assert(CompileFile('background_npcs_core/' .. path .. '.lua')), w)()
  end
  local player = w.shooter
  local active = {GetClass = function() return 'active' end}
  local spare = {
    class = 'weapon_pistol', GetClass = function(self) return self.class end,
    Clip1 = function() return 7 end, Clip2 = function() return 2 end,
  }
  function player:IsNPC() return false end
  function player:IsNextBot() return false end
  function player:IsPlayer() return true end
  function player:GetWeapons() return {active, spare} end
  function player:GetActiveWeapon() return active end
  local stripped = {}
  function player:StripWeapon(class) stripped[#stripped + 1] = class end
  local function Steal()
    w.hook.Run('BGN_StealFinish', w.actor, player, true)
  end
  w.victim.bgn_is_stealer = true
  w.victim.bgn_moneySteal, w.victim.bgn_nMoney2Steal = 27, 32
  Steal()
  spare.class = 'weapon_ar2'
  Steal()
  check(#stripped == 1 and stripped[1] == 'weapon_pistol', 'a second theft leaves the next weapon equipped or in inventory')
  local seat = w.Entity()
  w.actor.vehicle_body = {health = 10}
  w.bgNPC.Actors.Rebind(w.actor, seat)
  w.victim:Remove()
  seat:Remove()
  local restored = w.Entity()
  w.actor.vehicle_body = nil
  w.bgNPC.Actors.Rebind(w.actor, restored)
  w.delayed()
  Steal()
  check(#stripped == 1 and restored.bgn_moneySteal == 27 and restored.bgn_nMoney2Steal == 32, 'all loot survives a lost visual')
  function restored:GetUp() return Vector(0, 0, 1) end
  function restored:GetForward() return Vector(1, 0, 0) end
  local function Recover()
    w.hook.Run('BGN_PreReactionTakeDamage', player, restored)
  end
  Recover()
  Steal()
  check(#stripped == 1, 'a failed drop still reserves the inventory slot')
  local drops = {}
  w.ents.Create = function(class)
    local weapon = {valid = true, class = class}
    function weapon:SetPos() end
    function weapon:Spawn() self.clip1, self.clip2 = 18, 0 end
    function weapon:SetClip1(n) self.clip1 = n end
    function weapon:SetClip2(n) self.clip2 = n end
    drops[#drops + 1] = weapon
    return weapon
  end
  Recover()
  Recover()
  check(#drops == 1 and drops[1].class == stripped[1] and drops[1].clip1 == 7 and drops[1].clip2 == 2,
    'the first weapon and both clips are recoverable exactly once')
  Steal()
  check(#stripped == 2 and stripped[2] == 'weapon_ar2', 'successful recovery frees the slot')
end)

bgNPC.Test.Add('theft.seated_recovery', function(check)
  local w = World()
  w.bgNPC.States = {Register = function() end}
  w.engine = {ActiveGamemode = function() return 'darkrp' end}
  local total = 0
  w.DarkRP = {createMoneyBag = function(_, amount) total = total + amount end}
  setfenv(assert(CompileFile('background_npcs_core/brain/fsm/states/sv_steal.lua')), w)()
  setfenv(assert(CompileFile('background_npcs_core/systems/steal_money/sv_darkrp.lua')), w)()
  w.victim.bgn_is_stealer, w.victim.bgn_moneySteal = true, 30
  function w.shooter:IsPlayer() return true end
  function w.shooter:IsNPC() return false end
  function w.shooter:IsNextBot() return false end
  local seat = w.Entity()
  function seat:GetUp() return Vector(0, 0, 1) end
  function seat:GetForward() return Vector(1, 0, 0) end
  w.actor.vehicle_body = {health = 10}
  w.bgNPC.Actors.Rebind(w.actor, seat)
  w.hook.Run('BGN_PreReactionTakeDamage', w.shooter, seat)
  check(total == 30 and not w.victim.bgn_moneySteal, 'damage in the car releases the same money')
  w.actor.vehicle_body = nil
  local restored = w.Entity()
  w.bgNPC.Actors.Rebind(w.actor, restored)
  w.hook.Run('BGN_PreReactionTakeDamage', w.shooter, restored)
  check(total == 30 and restored.bgn_moneySteal == 0, 'exit cannot restore money already recovered')
end)

bgNPC.Test.Add('death.stale_credit', function(check)
  for _, reverse in ipairs({false, true}) do
    local w = World(reverse)
    w.now = w.now + 120
    w.victim.hp = 0
    w.victim:Remove()
    check(w.kills == 0 and w.credits == 0, 'an unrelated removal cannot confirm an old hit')
  end
end)

bgNPC.Test.Add('death.duplicate_notice', function(check)
  local w = World()
  local notices = 0
  w.bgNPC.Net.Send = function(name)
    if name == 'bgn_base_on_npc_killed' then notices = notices + 1 end
  end
  w.shooter.isBgnActor, w.shooter.BGN_ACTOR_OBJECT = true, {}
  w.hook.Run('OnNPCKilled', w.victim, w.shooter)
  w.hook.Run('OnNPCKilled', w.victim, w.shooter)
  check(notices == 1 and w.kills == 1 and w.credits == 1, 'duplicate actor kills send one kill feed entry')
end)

bgNPC.Test.Add('death.nested_post_damage', function(check)
  local w = World()
  w.actor.vehicle_body = {health = 10}
  w.actor.vehicle = {IsValid = function() return true end, RemovePassenger = function() end}
  local deaths, corpses = 0, 0
  w.hook.Add('OnNPCKilled', 'Count', function() deaths = deaths + 1 end)
  w.ents.Create = function() corpses = corpses + 1 end
  w.hook.Add('BGN_PostVehicleDamage', 'SecondHit', function(actor, attacker, damage)
    if damage == 1 then actor:TakeVehicleDamage(9, attacker) end
  end)
  w.actor:TakeVehicleDamage(1, w.shooter)
  check(deaths == 1 and corpses == 1 and w.kills == 1, 'only the nested lethal hit owns ragdoll and death')
end)

bgNPC.Test.Add('death.post_damage_error', function(check)
  local w = World()
  w.actor.vehicle_body = {health = 10}
  w.actor.vehicle = {IsValid = function() return true end, RemovePassenger = function() end}
  w.ErrorNoHaltWithStack = function(message) w.reported = message end
  w.hook.Add('BGN_PostVehicleDamage', 'Failure', function() error('test listener') end)
  w.actor:TakeVehicleDamage(10, w.shooter)
  check(w.reported and w.kills == 1 and w.actor.is_removed, 'a broken damage listener cannot strand a dead occupant')
end)

bgNPC.Test.Add('death.intercepted_notification', function(check)
  local w = World()
  w.actor.vehicle_body = {health = 10}
  w.actor.vehicle = {IsValid = function() return true end, RemovePassenger = function() end}
  local notices = 0
  w.hook.Add('OnNPCKilled', 'AnotherAddon', function()
    notices = notices + 1
    return true
  end)
  w.actor:TakeVehicleDamage(10, w.shooter)
  check(notices == 1 and w.kills == 1 and w.credits == 1, 'an early engine hook return cannot suppress actor death')
end)

bgNPC.Test.Add('death.observed_before_notification', function(check)
  local w = World()
  w.victim.hp = 0
  check(not w.actor:IsAlive(), 'an on-foot scan observes death first')
  w.hook.Run('OnNPCKilled', w.victim, w.shooter)
  w.victim:Remove()
  check(w.kills == 1 and w.credits == 1, 'the still-bound body identifies the fallen actor')
end)

bgNPC.Test.Add('death.fallback_listener_error', function(check)
  local w = World()
  w.actor.vehicle_body = {health = 10}
  w.actor.vehicle = {IsValid = function() return true end, RemovePassenger = function() end}
  w.ErrorNoHaltWithStack = function(message) w.reported = message end
  w.hook.Add('BGN_OnKilledActor', 'Failure', function() error('test death listener') end)
  w.victim:Remove()
  w.actor:TakeVehicleDamage(10, w.shooter)
  check(w.reported and w.actor.is_removed and w.credits == 1, 'fallback listener failure cannot strand a seat')
end)
