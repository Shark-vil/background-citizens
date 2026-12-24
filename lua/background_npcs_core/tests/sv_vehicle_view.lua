bgNPC.Test.Add('spawner.vehicle_camera_cover', function(check)
  local receive, now, wall = nil, 0, 0
  local velocity = Vector()
  local car = {GetVelocity = function() return velocity end}
  local seat = {GetParent = function() return car end, GetVelocity = function() return Vector() end}
  local ply = {
    GetPos = function() return Vector() end,
    EyePos = function() return Vector(0, 0, 60) end,
    GetVehicle = function() return seat end,
    InVehicle = function() return true end
  }
  local function Players() return {ply} end
  local camera = Vector(0, -200, 150)
  local exposed_eye, exposed_side
  local point = Vector(0, 1000, 0)
  local npc = {GetPos = function() return point end}
  local api = {
    Net = {Receive = function(_, fn) receive = fn end},
    Table = {Shuffle = function(t) return t end, Random = function(t) return t[1] end},
    Util = {Chance = function() return true end, IsVectorInWater = function() return false end},
    Points = {GetInRadius = function() return {npc} end},
    Animator = {}
  }
  local env = setmetatable({
    bgNPC = api,
    hook = {Add = function() end},
    CurTime = function() return now end,
    IsValid = function(ent) return ent == seat or ent == car or ent == ply or ent == npc end,
    GetConVar = function(name)
      local radius = name == 'bgn_spawn_block_radius' and 100 or 2000
      return {GetFloat = function() return radius end, GetBool = function() return false end}
    end,
    player = {GetAll = Players, GetHumans = Players},
    ents = {FindInSphere = function() return {} end},
    DecentVehicleDestination = {Waypoints = {{Target = point, Neighbors = {2}}, {Target = point * 3}}},
    util = {
      IsInWorld = function() return true end,
      TraceLine = function(data)
        check(data.start == camera or data.start == ply:EyePos() or data.start == camera + velocity * 0.25,
          'trace starts at the camera, seat or projected view')
        check(not data.filter(seat), 'seat cannot hide the road')
        if data.start == exposed_eye or (exposed_side and data.endpos.x > 0) then return {Hit = false} end
        return {Hit = data.endpos.z <= wall, HitPos = point * 0.5}
      end
    }
  }, {__index = _G})
  for _, name in ipairs({'sh_spawn_view', 'sv_spawner', 'sv_dv_spawner'}) do
    setfenv(assert(CompileFile('background_npcs_core/spawner/' .. name .. '.lua')), env)()
  end

  local function Ignore() end
  env.timer = {Create = Ignore}
  api.Tasks = {Add = Ignore}
  api.Net.Receive = Ignore
  for _, name in ipairs({'sh_ghost_crowd', 'sv_ghost_crowd'}) do
    setfenv(assert(CompileFile('background_npcs_core/systems/' .. name .. '.lua')), env)()
  end
  local driver = {ply = ply, eye = ply:EyePos(), dir = Vector(0, -1, 0)}
  local seen = api.GhostCrowd.IsSeenByPlayer
  receive(ply, seat, camera - ply:EyePos(), Vector(0, 1, 0))
  check(seen(driver, point), 'camera sees the ghost despite opposite server aim')
  check(not seen(driver, point * -1), 'ghost behind the camera is out of view')
  check(not api.InSpawnView(ply, point * -1), 'offscreen positions remain available')
  check(not api:IsHiddenSpawnPosition(point), 'clear street blocks spawning')
  check(not api.FindVehicleSpawnLocation(Vector()), 'clear street blocks traffic')
  wall = 45
  check(api.CanSeeSpawnActor(ply, npc), 'visible head prevents recycling')
  check(not api:IsHiddenSpawnPosition(point), 'low cover cannot hide a pedestrian')
  wall = 150
  check(not seen(driver, point), 'solid cover hides the ghost')
  check(api:FindSpawnPosition({position = Vector()}) == point, 'wall allows a pedestrian ahead')
  check(api.FindVehicleSpawnLocation(Vector()) ~= nil, 'wall allows traffic ahead')
  exposed_eye = ply:EyePos()
  check(not api:IsHiddenSpawnPosition(point), 'the seat has already passed the corner')
  exposed_eye, exposed_side = nil, true
  check(not api:IsHiddenSpawnPosition(point), 'a shoulder is exposed around the corner')
  exposed_side = false
  velocity = Vector(0, 800, 0)
  exposed_eye = camera + velocity * 0.25
  check(seen(driver, point), 'fast approach keeps a ghost visible around the corner')
  check(not api:IsHiddenSpawnPosition(point), 'moving chassis exposes the corner despite stationary seat velocity')
  exposed_eye = nil
  local behind = {GetPos = function() return point * -1 end}
  api.Points.GetInRadius = function() return {behind, npc} end
  check(api:FindSpawnPosition() == point, 'prefer a covered spot down the road to an open spot behind')
  local nextPoint = api:FindSpawnPosition({position = Vector(), accept = function(pos) return pos ~= point end})
  check(nextPoint == behind:GetPos(), 'skip a covered street when the raised helicopter is exposed')
  now = 1
  wall = 0
  check(seen(driver, point), 'expired camera direction cannot remove an exposed ghost')
  check(api.InSpawnView(ply, point * -1), 'expired direction cannot authorize an exposed spawn')

  ply.InVehicle = function() return false end
  check(not seen(driver, point), 'on foot the ordinary ghost sight cone still applies')
  ply.GetVelocity = function() return velocity end
  api.Vision = {PlayerCanSeePos = function() return true end}
  env.util.TraceLine = function(ray)
    check(ray.mask == MASK_VISIBLE and ray.filter == ply, 'on-foot cleanup uses visual cover')
    return {Hit = ray.endpos.z <= wall, HitPos = point * 0.5}
  end
  wall = 45
  check(api.CanSeeSpawnActor(ply, npc), 'a visible head protects an actor on foot')
  wall = 100
  check(not api.CanSeeSpawnActor(ply, npc), 'opaque cover hides the entire pedestrian')
  api.Vision.PlayerCanSeePos = function() return false end
  check(api:FindSpawnPosition() == point, 'fast movement outside vehicles also prioritizes the route')
  velocity = Vector(0, 200, 800)
  check(not api.SpawnTravelVelocity(ply), 'vertical speed does not trigger fast travel')
end)

bgNPC.Test.Add('spawner.reinforcement_stand_down', function(check)
  local callbacks = {}
  local function register(id, _, _, fn) callbacks[id] = fn end
  local tank = {isBgnVehicle = true, firing = true}
  function tank:GetDriver() return NULL end
  function tank:GetInputBool() return self.firing end
  function tank:SetInputBool(_, _, value) self.firing = value end
  function tank:Remove() self.removed = true end
  local api = {
    Tasks = {Add = function() end, Remove = function() end},
    Config = {GetWantedLevel = function(data) return data.wanted_level end, GetActor = function() return {wanted_level = 5} end},
    GetWantedSpawnCenter = function() return nil end
  }
  local env = setmetatable({
    bgNPC = api,
    CurTime = function() return 100 end,
    GetConVar = function() return {} end,
    timer = {Create = register},
    hook = {Add = function(_, id, fn) callbacks[id] = fn end},
    Glide = {},
    BGN_VEHICLE = {GetVehicleProvider = function() return {actor_type = 'tank_driver'} end},
    ents = {FindByClass = function() return {tank} end}
  }, {__index = _G})
  for _, path in ipairs({'spawner/sv_actor_remover', 'modules/dv/sv_glide_tank'}) do
    setfenv(assert(CompileFile('background_npcs_core/' .. path .. '.lua')), env)()
  end
  local actor = {__last_player_interaction = 1, HasTeam = function() return true end}
  function actor:GetData() return self end
  callbacks.BGN_ClearLevelOnlyNPCs(actor)
  check(actor.__last_player_interaction == 1, 'ordinary patrol keeps its previous timer')
  actor.wanted_level = 4
  callbacks.BGN_ClearLevelOnlyNPCs(actor)
  check(actor.__last_player_interaction == 100 and not actor.toRemove, 'reinforcement receives a fresh unseen interval')
  callbacks.BGN_GlideTankControl()
  check(not tank.firing and not tank.removed, 'the crew ceases fire and leaves removal to vehicle cleanup')
end)
