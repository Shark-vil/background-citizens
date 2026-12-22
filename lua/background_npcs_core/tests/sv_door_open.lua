-- Exercise real door interactions without changing live doors.
local function World()
  local hooks, pending = {}, {}
  local env = setmetatable({
    bgNPC = {Doors = {}, Siege = {}, Util = {}, Actors = {GetAll = function() return {} end}},
    hook = {
      Add = function(event, _, fn) hooks[event] = fn end,
      Run = function(event, actor, door, source)
        if event == 'BGN_PreOpenDoor' and door.denied then return true end
        if event == 'BGN_PreCloseDoor' and actor.prevent_close then return true end
        if hooks[event] then return hooks[event](actor, door, source) end
      end
    },
    timer = {Create = function() end, Simple = function(_, fn) pending[#pending + 1] = fn end},
    cvars = {
      AddChangeCallback = function(name, callback)
        if name == 'bgn_npc_open_doors' then hooks.setting = callback end
      end
    },
    IsValid = function(value) return istable(value) and value.valid end
  }, {__index = _G})
  local function load(path)
    local chunk = assert(CompileFile('background_npcs_core/' .. path))
    setfenv(chunk, env)()
  end
  load('systems/sv_door_hold.lua')
  env.bgNPC.Doors.Geometry = function(door) return door.center, door.normal, door.size end
  env.bgNPC.Util.CanActorOpenDoor = function(door) return door.valid and (not door.locked or env.unlock) end
  env.bgNPC.Util.IsDoorOpen = function(door) return door.open end
  env.bgNPC.Util.IsDoorLocked = function(door) return door.locked end
  local function leaf(x, y)
    local door = {valid = true, center = Vector(x, y, 50), normal = Vector(0, 1, 0), size = Vector(48, 4, 100), calls = {}}
    function door:GetClass() return 'prop_door_rotating' end
    function door:GetPos() return self.center end
    function door:GetInternalVariable(field)
      if field == 'm_flAutoReturnDelay' then return 3 end
      if field == 'm_flSpeed' then return 100 end
    end
    function door:SetSaveValue() end
    function door:Fire(input) self.calls[#self.calls + 1] = input end
    return door
  end
  local first, second, unrelated = leaf(0, 0), leaf(48, 0), leaf(0, 40)
  local entities = {first, second, unrelated}
  env.ents = {FindInSphere = function() return entities end}
  load('actor/events/sv_open_door.lua')
  local actor = {animations = 0, HasState = function() return false end}
  function actor:GetNPC() return self end
  function actor:PlayStaticSequence() self.animations = self.animations + 1 end
  return env, actor, entities, hooks, pending, load
end

bgNPC.Test.Add('doors.native_capabilities', function(check)
  local w, actor, entities, hooks, _, load = World()
  local allowed = false
  local doors = CAP_OPEN_DOORS + CAP_AUTO_DOORS
  local npc = {valid = true, caps = doors + CAP_USE_WEAPONS}
  function npc:IsNPC() return true end
  function npc:SetNW2Bool() end
  function npc:CapabilitiesGet() return self.caps end
  function npc:CapabilitiesAdd(mask) self.caps = bit.bor(self.caps, mask) end
  function npc:CapabilitiesRemove(mask) self.caps = bit.band(self.caps, bit.bnot(mask)) end
  local function Access() return bit.band(npc.caps, doors) end
  local function Toggle(value)
    allowed = value
    hooks.setting(nil, nil, value and '1' or '0')
  end

  w.GetConVar = function(name)
    if name ~= 'bgn_npc_open_doors' then return GetConVar(name) end
    return {GetBool = function() return allowed end}
  end
  w.bgNPC.Class = function() return {} end
  w.bgNPC.Body = {Init = function() end}
  w.bgNPC.Actors.GetAll = function() return {actor} end
  local pose
  w.bgNPC.States = {Register = function(_, _, state) pose = state end}
  function actor:GetNPC() return npc end
  function actor:GetBody() return {StopMoving = function() end, SetAlertLevel = function() end} end
  function actor:HasNoEnemies() return true end
  function actor:StopWalk() end
  function actor:StopStaticSequence() end
  load('actor/body/sv_npc_body.lua')
  load('brain/fsm/states/sh_scenic_npc.lua')
  load('systems/siege/sv_siege.lua')

  w.bgNPC.NPCBody.Init({}, actor, npc)
  check(Access() == 0, 'disabled door opening also removes native capabilities supplied by the class')
  Toggle(true)
  check(Access() == doors, 'the setting enables ordinary NPC door use')
  npc:CapabilitiesRemove(CAP_OPEN_DOORS)
  local scene = {door = entities[1], seq = 'adoorknock'}
  pose.start(actor, 'scenic_npc', scene)
  check(Access() == 0, 'the door scene suppresses native opening')
  pose.stop(actor, 'scenic_npc', scene)
  check(Access() == CAP_AUTO_DOORS, 'the scene must not grant an absent capability')

  local siege = w.bgNPC.Siege
  local data = {entry = {}}
  siege.Quiet(actor, data)
  Toggle(false)
  Toggle(true)
  check(Access() == 0, 'a setting change cannot unmute an active siege')
  Toggle(false)
  siege.Detach(actor, data)
  check(Access() == 0, 'detaching respects the current door setting')
  check(bit.band(npc.caps, CAP_USE_WEAPONS) ~= 0, 'weapon access is restored independently')
  data = {entry = {}}
  siege.Quiet(actor, data)
  Toggle(true)
  check(Access() == 0, 'an initially disabled actor stays quiet until it leaves the siege')
  siege.Detach(actor, data)
  check(Access() == doors, 'enabling during the siege takes effect at exit')
end)

bgNPC.Test.Add('doors.scenic_setup', function(check)
  local w, actor, entities, hooks = World()
  local first, second = unpack(entities)
  actor.pending_scenic_door = first
  hooks.BGN_ActorLookAtObject(actor, first, 20)
  w.bgNPC.Doors.OpenPair(actor, second, false)
  check(#first.calls == 0 and #second.calls == 0, 'neither body can open a paired doorway while being staged')
  actor.pending_scenic_door = nil
  check(w.bgNPC.Doors.OpenPair(actor, first, false), 'ordinary opening resumes after cancellation')
end)

bgNPC.Test.Add('doors.paired_opening', function(check)
  local env, actor, entities, hooks, pending = World()
  local first, second, unrelated = unpack(entities)
  check(env.bgNPC.Doors.FindPartner(first, entities) == second, 'adjacent leaf is matched')
  check(env.bgNPC.Doors.FindPartner(first, {first, unrelated}) == nil, 'separate doorway is not matched')
  hooks.BGN_ActorLookAtObject(actor, first, 20)
  check(first.calls[1] == 'OpenAwayFrom' and second.calls[1] == 'OpenAwayFrom', 'both permitted leaves open')
  check(#unrelated.calls == 0 and actor.animations == 1, 'other doors are untouched and animation plays once')
  for _, fn in ipairs(pending) do fn() end
  check(first.calls[2] == 'close' and second.calls[2] == 'close', 'both leaves close independently')

  first.calls, second.calls = {}, {}
  second.locked = true
  hooks.BGN_ActorLookAtObject(actor, first, 20)
  check(first.calls[1] == 'OpenAwayFrom' and #second.calls == 0, 'locked partner remains closed')
  first.bgNPCOpenDoor, first.calls, second.locked, first.denied = false, {}, false, true
  hooks.BGN_ActorLookAtObject(actor, first, 20)
  check(#first.calls == 0 and #second.calls == 0, 'a veto on the first leaf prevents the paired opening')
end)

bgNPC.Test.Add('doors.nextbot_opening', function(check)
  local w, actor, entities, _, pending = World()
  local first, second = unpack(entities)
  w.ENT, w.CLIENT, w.AddCSLuaFile = {}, false, function() end
  w.util = {TraceLine = function() return {Entity = first, Fraction = 0.6} end}
  setfenv(assert(CompileFile('entities/bgn_nextbot.lua')), w)()
  local bot = setmetatable({
    BGN_ACTOR_OBJECT = actor,
    GetPos = function() return Vector() end,
    GetForward = function() return Vector(1, 0, 0) end,
    loco = {ClearStuck = function() end}
  }, {__index = w.ENT})

  w.unlock = true
  first.locked, second.locked, first.denied = true, true, true
  bot:OpenDoorsAhead()
  check(#first.calls == 0 and #second.calls == 0, 'a movement trace cannot bypass a veto')
  first.denied = false
  bot:OpenDoorsAhead()
  check(bot.sidestep_pos and actor.animations == 0, 'movement retains swing clearance without a static pose')
  for _, close in ipairs(pending) do close() end
  for _, door in ipairs({first, second}) do
    check(table.concat(door.calls, ',') == 'unlock,OpenAwayFrom,close,lock', 'each permitted leaf closes and relocks')
  end
end)

bgNPC.Test.Add('doors.close_ownership', function(check)
  local w, actor, entities, hooks, pending = World()
  local first, second = unpack(entities)
  second.locked = true
  local look = hooks.BGN_ActorLookAtObject
  look(actor, first, 20)
  local spot = {door = first}
  check(w.bgNPC.Doors.Reserve(actor, spot) and w.bgNPC.Doors.Close(spot), 'a hold takes over a normal door')
  w.bgNPC.Doors.Release(actor)
  look(actor, first, 20)
  local count = #first.calls
  pending[1]()
  check(#first.calls == count and first.bgNPCOpenDoor, 'the old timer cannot close a new opening')
  first.prevent_close = true
  pending[2]()
  check(#first.calls == count and not first.bgNPCOpenDoor, 'a veto ends this timer without claiming future openings')

  first.locked, w.unlock = true, true
  look(actor, first, 20)
  first.locked = false
  check(not w.bgNPC.Doors.Close(spot), 'a temporary unlock cannot be claimed as a brace lock')
end)

bgNPC.Test.Add('doors.siege_permission', function(check)
  local w, actor, entities, _, _, load = World()
  load('systems/siege/sv_siege.lua')
  actor.mechanics = {animator_controller = true}
  function actor:IsValidSequence() return true end
  function actor:LookupSequence() return 1 end
  function actor:SequenceDuration() return 1 end
  local first, second = unpack(entities)
  local entry = {portal = {doors = {first, second}}}
  actor.siege = entry
  second.denied = true
  check(not w.bgNPC.Siege.Open(actor, entry), 'a veto on either leaf prevents the assault opening')
  check(#first.calls == 0 and #second.calls == 0, 'all permissions are checked before moving any leaf')
  second.denied = false
  check(w.bgNPC.Siege.Open(actor, entry), 'the assault can open its own permitted entry')
end)
