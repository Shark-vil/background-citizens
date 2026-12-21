-- Exercise paired leaves and the ordinary NPC opener without changing live doors.
bgNPC.Test.Add('doors.paired_opening', function(check)
  local hooks, pending = {}, {}
  local env = setmetatable({
    bgNPC = {Doors = {}, Util = {}, Actors = {GetAll = function() return {} end}},
    hook = {
      Add = function(event, _, fn) hooks[event] = fn end,
      Run = function(event, _, door) if event == 'BGN_PreOpenDoor' and door.denied then return true end end
    },
    timer = {Create = function() end, Simple = function(_, fn) pending[#pending + 1] = fn end},
    cvars = {AddChangeCallback = function() end},
    IsValid = function(value) return istable(value) and value.valid end
  }, {__index = _G})
  local function load(path)
    local chunk = assert(CompileFile('background_npcs_core/' .. path))
    setfenv(chunk, env)()
  end
  load('systems/sv_door_hold.lua')
  env.bgNPC.Doors.Geometry = function(door) return door.center, door.normal, door.size end
  env.bgNPC.Util.CanActorOpenDoor = function(door) return door.valid and not door.locked end
  env.bgNPC.Util.IsDoorOpen = function(door) return door.open end
  env.bgNPC.Util.IsDoorLocked = function(door) return door.locked end
  local function leaf(x, y)
    local door = {valid = true, center = Vector(x, y, 50), normal = Vector(0, 1, 0), size = Vector(48, 4, 100), calls = {}}
    function door:GetClass() return 'prop_door_rotating' end
    function door:GetPos() return self.center end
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

  check(env.bgNPC.Doors.FindPartner(first, entities) == second, 'adjacent leaf is matched')
  check(env.bgNPC.Doors.FindPartner(first, {first, unrelated}) == nil, 'separate doorway is not matched')
  hooks.BGN_ActorLookAtObject(actor, first, 20)
  check(first.calls[1] == 'OpenAwayFrom' and second.calls[1] == 'OpenAwayFrom', 'both permitted leaves open')
  check(#unrelated.calls == 0 and actor.animations == 1, 'other doors are untouched and animation plays once')
  for _, fn in ipairs(pending) do fn() end
  check(first.calls[2] == 'close' and second.calls[2] == 'close', 'both leaves close independently')

  first.calls, second.calls, pending = {}, {}, {}
  second.locked = true
  hooks.BGN_ActorLookAtObject(actor, first, 20)
  check(first.calls[1] == 'OpenAwayFrom' and #second.calls == 0, 'locked partner remains closed')
  first.bgNPCOpenDoor, first.calls, second.locked, first.denied = false, {}, false, true
  hooks.BGN_ActorLookAtObject(actor, first, 20)
  check(#first.calls == 0 and #second.calls == 0, 'a veto on the first leaf prevents the paired opening')
end)
