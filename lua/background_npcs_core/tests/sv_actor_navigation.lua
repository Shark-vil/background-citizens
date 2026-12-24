local function NavigationWorld()
  local world = setmetatable({
    bgNPC = {
      Class = bgNPC.Class,
      NodeGraph = bgNPC.NodeGraph,
      Points = {},
      Actor = {},
      Assert = {Arg = function() end},
      Commands = {Register = function() end},
      Util = {Warning = function(message) error(message) end}
    },
    mode = 'auto',
    body_type = 'npc',
    mesh_available = true,
    nodes_available = true,
    now = 0,
    game = {GetMap = function() return 'test' end},
    cvars = {AddChangeCallback = function() end},
    hook = {Add = function() end, Run = function() end},
    util = {TraceLine = function() return {Hit = false} end},
    MsgN = function() end
  }, {__index = _G})

  function world.CreateConVar()
    return {GetString = function() return world.mode end}
  end

  function world.GetConVar()
    return {GetString = function() return world.body_type end}
  end

  function world.CurTime()
    return world.now
  end

  function world.IsValid(value)
    return value == world.actor.npc or value == world.target
  end

  world.navmesh = {IsLoaded = function() return world.mesh_available end}
  for _, path in ipairs({'nav/sv_nav.lua', 'nav/providers/sv_graph_provider.lua', 'api/sh_points.lua', 'actor/components/sh_movement.lua'}) do
    setfenv(assert(CompileFile('background_npcs_core/' .. path)), world)()
  end

  local nav = world.bgNPC.Nav
  local start, corner, goal = Vector(0, 0, 0), Vector(0, 250, 0), Vector(250, 0, 0)
  local graph = bgNPC.NodeGraph()
  local a, b, c = graph:AddNode(start), graph:AddNode(corner), graph:AddNode(goal)
  graph:Link(a, b, 'walk')
  graph:Link(b, c, 'walk')
  graph:Link(a, c)

  local custom = bgNPC.Class('TestCustom', nav.GraphProvider)
  function custom.IsAvailable() return true end
  function custom.HasSavedRoute() return world.saved end
  function custom:Load()
    self.graph = graph
    return true
  end
  nav.RegisterProvider('custom', custom)

  for _, name in ipairs({'navmesh', 'nodegraph'}) do
    local provider = bgNPC.Class('TestMapProvider', nav.Provider)
    function provider.IsAvailable()
      if name == 'navmesh' then return world.mesh_available end
      return world.nodes_available
    end
    function provider:Count() return 1 end
    function provider:FindPath()
      world.used = self.name
      return {world.goal}
    end
    nav.RegisterProvider(name, provider)
  end

  world.actor = setmetatable({
    npc = {GetPos = function() return world.pos end},
    body = {
      IsNextBot = function() return world.nextbot end,
      IsThinkEnabled = function() return true end,
      IsBusyInCombat = function() return false end,
      IsMoving = function() return world.command ~= nil end,
      ClearSchedule = function() world.command = nil end,
      StopMoving = function() world.command = nil end,
      MoveTo = function(_, pos, _, mesh) world.command, world.command_mesh = pos, mesh end
    },
    mechanics = {movement_controller = true},
    walkPath = {},
    walkUpdatePathDelay = 0,
    waitUpdateMovementDelay = 0,
    GetPos = function() return world.pos end,
    InVehicle = function() return false end,
    GetVehicleAI = function() return NULL end,
    IsAlive = function() return true end,
    IsAnimationPlayed = function() return false end,
    IsSequenceFinished = function() return true end,
    AvoidDVVehicle = function() return false end,
    GetStateGroupName = function() return world.group or 'calm' end,
    HasNoEnemies = function() return not world.enemy end,
    GetTarget = function() return NULL end
  }, {__index = world.bgNPC.Actor})
  world.start, world.corner, world.goal, world.pos = start, corner, goal, start
  world.target = {GetPos = function() return world.goal end}
  world.graph = graph
  world.unlink_walk = function() graph:Unlink(b, c, 'walk') end
  return world, nav, world.bgNPC.Points, world.actor
end

bgNPC.Test.Add('navigation: calm actors keep BGN walk links and waypoints', function(check)
  local world, nav, points, actor = NavigationWorld()
  world.saved, world.nextbot = true, true
  check(nav.Load() and nav.GetName() == 'custom', 'saved BGN wins in auto')
  local path = points.FindPath(world.start, world.goal, nil, nil, actor)
  check(path[2] == world.corner, 'the clear 250-unit shortcut must not replace the red route')
  actor:WalkToPos(world.goal)
  actor:UpdateMovement()
  check(world.command == world.corner and world.command_mesh == false, 'NextBot approaches the graph waypoint')

  world.group, world.enemy = 'danger', true
  actor:UpdateMovement()
  check(world.command == world.goal and world.command_mesh == true, 'active NextBot pursuit switches to NavMesh')
  world.group = 'calm'
  actor:UpdateMovement()
  check(world.command == world.corner and world.command_mesh == false, 'calm movement returns to the graph')
  world.mesh_available, world.group = false, 'danger'
  nav.Load()
  actor:UpdateMovement()
  check(world.command == world.goal and world.command_mesh == false, 'NextBots can use all BGN links without a NavMesh')
end)

bgNPC.Test.Add('navigation: NPC pursuit checks BGN connectivity before nodegraph', function(check)
  local world, nav, points, actor = NavigationWorld()
  world.mode = 'custom'
  check(nav.Load(), 'load the custom graph')
  world.unlink_walk()
  actor:WalkToTarget(world.target)
  actor:UpdateMovement()
  check(#actor.walkPath == 0 and not world.command, 'a failed calm follow cannot take an untyped shortcut')
  world.group = 'danger'
  local path = points.FindPath(world.start, world.goal, nil, 'walk', actor)
  check(path[2] == world.goal and not world.used, 'danger uses all BGN links before trying another provider')
  world.goal = Vector(1500, 0, 0)
  points.FindPath(world.start, world.goal, nil, nil, actor)
  check(world.used == 'nodegraph', 'unreachable pursuits can use the map nodegraph')
  world.command, world.target = world.goal, {}
  actor:UpdateMovement()
  check(not world.command and not actor.walkProvider, 'removed targets cancel the old movement')
end)

bgNPC.Test.Add('navigation: repeated NPC orders respect the graph search interval', function(check)
  local world, nav, _, actor = NavigationWorld()
  world.mode = 'custom'
  nav.Load()
  world.unlink_walk()
  -- Both endpoints must have walk links, otherwise the provider rejects the goal before A*.
  local island = world.graph:AddNode(world.goal + Vector(100, 0, 0))
  world.graph:Link(world.graph:FindNearest(world.goal, 1), island, 'walk')
  local searches = 0
  local find = world.graph.FindPath
  function world.graph:FindPath(...)
    searches = searches + 1
    return find(self, ...)
  end

  for i = 0, 209 do
    world.now = i / 10
    actor:WalkToTarget(world.target)
    actor:UpdateMovement()
  end
  check(searches == 3 and #actor.walkPath == 0, 'unreachable follow retries only at 0, 10 and 20 seconds')
  for i = 210, 419 do
    world.now = i / 10
    actor:WalkToPos(world.goal)
    actor:UpdateMovement()
  end
  check(searches == 4, 'an unchanged fixed destination is planned only once')
  actor:WalkToPos(world.corner)
  check(searches == 5 and #actor.walkPath > 0, 'a different destination is planned immediately')
end)

bgNPC.Test.Add('navigation: NextBot follows graph segments without computing a NavMesh path', function(check)
  local world = NavigationWorld()
  local computed, approached = 0, nil
  local path = {
    SetMinLookAheadDistance = function() end,
    SetGoalTolerance = function() end,
    GetCurrentGoal = function() end,
    IsValid = function() return true end,
    Invalidate = function() end,
    Update = function() end,
    Compute = function() computed = computed + 1 end
  }
  world.Path = function() return path end
  world.AddCSLuaFile = function() end
  world.ENT = {}
  setfenv(assert(CompileFile('entities/bgn_nextbot.lua')), world)()
  local bot = setmetatable({
    GetParent = function() return NULL end,
    GetNW2Bool = function() return false end,
    GetPos = function() return world.start end,
    AimWhileMoving = function() end,
    CheckProgress = function() end,
    OpenDoorsAhead = function() end,
    loco = {
      Approach = function(_, pos) approached = pos end,
      SetDesiredSpeed = function() end,
      FaceTowards = function() end,
      ClearStuck = function() end,
      IsStuck = function() return false end
    }
  }, {__index = world.ENT})
  local tick = coroutine.wrap(function() bot:RunBehaviour() end)
  bot:BGN_MoveTo(world.corner, false, false)
  tick()
  check(approached == world.corner and computed == 0, 'graph mode approaches the segment directly')
  bot:BGN_MoveTo(world.corner, true, true)
  tick()
  check(computed == 1, 'source switches invalidate the path even when the goal stays the same')
end)

bgNPC.Test.Add('navigation: explicit sources and body-specific auto selection', function(check)
  local world, nav, points, actor = NavigationWorld()
  check(nav.Load() and nav.GetName() == 'nodegraph', 'NPC auto prefers nodegraph with no saved BGN')
  world.nextbot = true
  local _, mesh = points.FindPath(world.start, world.goal, nil, nil, actor)
  check(mesh == true, 'NextBot auto prefers NavMesh even on a mixed-body map')
  world.mode = 'nodegraph'
  local _, forced_mesh = points.FindPath(world.start, world.goal, nil, nil, actor)
  check(world.used == 'nodegraph' and forced_mesh == false, 'explicit nodegraph overrides NextBot NavMesh')
  world.mode, world.nextbot = 'navmesh', false
  points.FindPath(world.start, world.goal, nil, nil, actor)
  check(world.used == 'navmesh', 'explicit NavMesh overrides NPC nodegraph')
end)
