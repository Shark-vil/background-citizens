-- Run the seating callbacks against an isolated seat and a removable prop.
local function SeatWorld()
  local callbacks = {}
  local seat = {isSeat = true}
  function seat:GetPos() return Vector() end
  function seat:GetAngles() return Angle() end
  function seat:GetStartSittingPos() return Vector(40, 0, 0) end
  function seat:GetSitting() return self.occupant end
  function seat:SetSitting(npc) self.occupant = npc end
  local env = setmetatable({
    bgNPC = {
      cfg = bgNPC.cfg,
      Table = bgNPC.Table,
      MoveToPoint = function() end,
      States = {
        Register = function(name, _, state) callbacks[name] = state end
      }
    },
    BGN_SEAT = {GetAllSeats = function() return {seat} end},
    ents = {FindInSphere = function() return {} end},
    hook = {Add = function() end},
    IsValid = function(ent) return istable(ent) and ent.valid == true end,
  }, {__index = _G})
  local function load(path)
    setfenv(CompileFile('background_npcs_core/' .. path), env)()
  end
  load('systems/seats/sv_seating.lua')
  load('brain/fsm/states/sv_sit_to_chair.lua')
  load('brain/fsm/states/sv_sit_to_chair_2.lua')
  load('brain/fsm/states/sh_scenic_npc.lua')

  local function Body()
    local npc = {valid = true, callbacks = {}, collision = COLLISION_GROUP_NPC}
    function npc:GetPos() return Vector() end
    function npc:GetForward() return Vector(1, 0, 0) end
    function npc:GetCollisionGroup() return self.collision end
    function npc:CallOnRemove(key, fn) self.callbacks[key] = fn end
    function npc:RemoveCallOnRemove(key) self.callbacks[key] = nil end
    function npc:SetParent(parent) self.parent = parent end
    function npc:GetParent() return self.parent end
    function npc:SetPos(pos) self.pos = pos end
    function npc:SetCollisionGroup(group) self.collision = group end
    function npc:SetAngles() end
    function npc:PhysWake() end
    return npc
  end

  local npc = Body()
  local actor = {npc = npc, GetNPC = function(self) return self.npc end}
  function actor:InVehicle() return self.in_vehicle == true end
  function actor:WalkToPos() end
  function actor:GetBody() return {StopMoving = function() end} end
  function actor:PlayStaticSequence() return false end
  function actor:IsAnimationPlayed() return false end
  function actor:SetState(state) self.state = state end
  return env, callbacks, actor, seat, Body
end

bgNPC.Test.Add('seating.custom_reservation', function(check)
  local _, states, actor, seat = SeatWorld()
  local custom = states.sit_to_chair_2
  local name, data = custom.pre_start(actor, 'sit_to_chair_2', {})
  check(seat:GetSitting() == actor:GetNPC(), 'direct custom seating must reserve the seat')
  check(custom.pre_start(actor, name, {}) == true, 'a reserved bench cannot be selected again')
  seat:SetSitting(actor:GetNPC())
  data.isStandAnimation, data.isSit = true, true
  custom.stop(actor, name, data)
  check(not IsValid(seat:GetSitting()) and (seat.sitDelay or 0) > CurTime(), 'standing up must free the seat')
  check(actor:GetNPC().pos == seat:GetStartSittingPos(), 'finish in front of the seat')

  local other = {valid = true}
  seat:SetSitting(other)
  data.isStandAnimation = false
  custom.stop(actor, name, data)
  check(seat:GetSitting() == other, 'cleanup cannot clear a new reservation')
end)

local function NextBot(npc)
  npc.mask = MASK_NPCSOLID
  function npc:GetSolidMask() return self.mask end
  function npc:SetSolidMask(mask) self.mask = mask end
  npc.loco = {gravity = 850}
  function npc.loco:GetGravity() return self.gravity end
  function npc.loco:SetGravity(gravity) self.gravity = gravity end
  return npc
end

bgNPC.Test.Add('seating.prop_lifetime', function(check)
  for _, movable in ipairs({true, false}) do
    local env, states, actor, _, Body = SeatWorld()
    local prop = states.sit_to_chair
    local chair = Body()
    function chair:GetClass() return 'prop_physics' end
    function chair:GetModel() return 'models/props_c17/chair02a.mdl' end
    function chair:GetAngles() return Angle() end
    function chair:GetForward() return Vector(1, 0, 0) end
    function chair:GetRight() return Vector(0, -1, 0) end
    function chair:GetUp() return Vector(0, 0, 1) end
    local phys = {valid = true, motion = movable}
    function phys:IsMotionEnabled() return self.motion end
    function phys:EnableMotion(enabled) self.motion = enabled end
    function phys:Wake() end
    function chair:GetPhysicsObject() return phys end
    env.ents.FindInSphere = function() return {chair} end

    local state, data = prop.pre_start(actor, 'sit_to_chair', {})
    prop.start(actor, state, data)
    prop.update(actor, state, data)
    check(chair.occupied and not phys.motion, 'the prop stays fixed during seating')
    prop.update(actor, state, data)
    check(actor.state == 'walk', 'vetoed animation must leave the seat')
    prop.stop(actor, state, data)
    check(not chair.occupied and phys.motion == movable, 'restore only motion that seating disabled')
    check(next(chair.callbacks) == nil and next(actor:GetNPC().callbacks) == nil, 'detach both removal callbacks')

    chair.sitDelay = 0
    local original = NextBot(actor:GetNPC())
    state, data = prop.pre_start(actor, 'sit_to_chair', {})
    prop.start(actor, state, data)
    prop.update(actor, state, data)
    local replacement = Body()
    actor.npc, actor.in_vehicle = replacement, true
    prop.stop(actor, state, data)
    check(replacement.pos == nil and not chair.occupied, 'prop cleanup frees the chair and leaves the new body alone')
    check(original.mask == MASK_NPCSOLID and original.loco.gravity == 850, 'prop cleanup restores the original NextBot')
    actor.npc, actor.in_vehicle = original, false

    chair.sitDelay = 0
    state, data = prop.pre_start(actor, 'sit_to_chair', {})
    prop.start(actor, state, data)
    prop.update(actor, state, data)
    local npc = actor:GetNPC()
    npc.valid = false
    for _, removed in pairs(npc.callbacks) do removed(npc) end
    check(not chair.occupied and phys.motion == movable, 'removing the body must also release the prop')
  end
end)

bgNPC.Test.Add('seating.nextbot_custom_exit', function(check)
  local _, states, actor, seat = SeatWorld()
  local npc = NextBot(actor:GetNPC())
  local custom = states.sit_to_chair_2
  local name, data = custom.pre_start(actor, 'sit_to_chair_2')
  custom.update(actor, name, data)
  check(data.isSit and npc.mask == 0 and npc.loco.gravity == 0, 'sitting suppresses NextBot locomotion')
  custom.stop(actor, name, data)
  check(npc.mask == MASK_NPCSOLID and npc.loco.gravity == 850, 'normal exit restores the original mask and gravity')
  check(not IsValid(seat:GetSitting()) and npc.collision == COLLISION_GROUP_NPC, 'normal exit releases the seat and restores the collision group')
end)

bgNPC.Test.Add('seating.custom_body_replacement', function(check)
  for _, removed in ipairs({false, true}) do
    local _, states, actor, seat, Body = SeatWorld()
    local seated = NextBot(actor:GetNPC())
    local custom = states.sit_to_chair_2
    local name, data = custom.pre_start(actor, 'sit_to_chair_2')
    custom.update(actor, name, data)
    check(data.isSit and seat:GetSitting() == seated, 'the NextBot owned this reservation')
    local replacement = Body()
    replacement.collision = COLLISION_GROUP_IN_VEHICLE
    actor.npc, actor.in_vehicle, seated.valid = replacement, true, not removed
    custom.update(actor, name, data)
    check(actor.state == 'walk', 'the replacement exits the stale chair state')
    custom.stop(actor, name, data)
    check(not IsValid(seat:GetSitting()) and seat:GetSitting() ~= seated, 'cleanup releases only the original reservation')
    check(replacement.pos == nil and replacement.collision == COLLISION_GROUP_IN_VEHICLE, 'chair cleanup leaves the vehicle visual alone')
    if not removed then
      check(seated.mask == MASK_NPCSOLID and seated.loco.gravity == 850, 'cleanup can still restore a surviving original body')
    end
  end
end)

bgNPC.Test.Add('seating.custom_partial_locomotion', function(check)
  local _, states, actor, seat = SeatWorld()
  local npc = actor:GetNPC()
  function npc:GetSolidMask() return MASK_NPCSOLID end
  npc.loco = {gravity = 850, GetGravity = function(self) return self.gravity end}
  local custom = states.sit_to_chair_2
  local name, data = custom.pre_start(actor, 'sit_to_chair_2')
  custom.update(actor, name, data)
  check(data.isSit and npc.loco.gravity == 850, 'optional locomotion methods may be unavailable')
  custom.stop(actor, name, data)
  check(not IsValid(seat:GetSitting()) and npc.collision == COLLISION_GROUP_NPC, 'ordinary cleanup still runs')
end)

bgNPC.Test.Add('seating.custom_refresh_cleanup', function(check)
  local _, states, actor, seat, Body = SeatWorld()
  local original = NextBot(actor:GetNPC())
  local custom = states.sit_to_chair_2
  local name, data = custom.pre_start(actor, 'sit_to_chair_2')
  custom.update(actor, name, data)
  data.occupant = nil -- state data created by the version before the fix
  local replacement = Body()
  replacement.collision = COLLISION_GROUP_IN_VEHICLE
  actor.npc, actor.in_vehicle, original.valid = replacement, true, false
  custom.stop(actor, name, data)
  check(replacement.pos == nil and replacement.collision == COLLISION_GROUP_IN_VEHICLE, 'old state data must not mutate the vehicle visual')
  actor.npc, actor.in_vehicle = Body(), false
  check(custom.pre_start(actor, name) == name, 'an invalid old occupant does not block reuse')
end)
