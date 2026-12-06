local function Load(w, path)
  setfenv(assert(CompileFile('background_npcs_core/' .. path)), w)()
end

local function GeneratorWorld()
  local w = setmetatable({}, {
    __index = _G
  })

  local graph = bgNPC.NodeGraph()
  w.provider = {
    name = 'custom',
    source = 'empty',
    graph = graph,
    GetGraph = function(self) return self.graph end
  }

  function w.provider:Save()
    self.saved = self.graph:Serialize()
    self.source = 'file'
    return true
  end

  w.players, w.tasks, w.timers = {}, {}, {}
  w.values = {
    bgn_enable = 1,
    bgn_dynamic_nodes = 1,
    bgn_dynamic_nodes_save_progress = 1,
    bgn_dynamic_nodes_radius = 200,
    bgn_runtime_generator_grid_offset = 200,
    bgn_nav_generator_max_nodes = 1000
  }

  w.GetConVar = function(name)
    return {
      GetBool = function() return w.values[name] ~= 0 end,
      GetFloat = function() return w.values[name] end,
      GetInt = function() return w.values[name] end
    }
  end

  w.CreateConVar = w.GetConVar
  w.player = {
    GetAll = function() return w.players end
  }

  w.timer = {
    Create = function(id, _, _, fn) w.timers[id] = fn end
  }

  w.hook = {
    Run = function() end
  }

  w.util = {
    PointContents = function() return 0 end,
    TraceHull = function(data)
      if data.start.z ~= data.endpos.z then
        return {
          Hit = true,
          StartSolid = false,
          HitNormal = Vector(0, 0, 1),
          HitPos = Vector(data.start.x, data.start.y, 0)
        }
      end
      return {
        Hit = w.wall and data.endpos.x > 200 or false,
        StartSolid = false
      }
    end
  }

  w.bgNPC = {
    NodeGraph = bgNPC.NodeGraph,
    Nav = {
      GetProvider = function() return w.provider end
    },
    Util = {
      Log = function() end
    },
    Net = {
      Send = function() end
    },
    Commands = {
      Register = function() end
    },
    Tasks = {
      Add = function(id, fn) w.tasks[id] = fn end,
      Remove = function(id) w.tasks[id] = nil end,
      Exists = function(id) return w.tasks[id] ~= nil end
    }
  }

  w.Run = function()
    local fn = assert(w.tasks.BGN_NavGenerator)
    fn(function() end, function() end, function() end)
    w.tasks.BGN_NavGenerator = nil
  end

  w.Tick = function() w.timers.BGN_NavGenerator_Runtime() end
  Load(w, 'nav/generator/sv_generator.lua')
  return w, graph
end

bgNPC.Test.Add('nav.generator_revisits_existing_nodes', function(check)
  local w, graph = GeneratorWorld()
  local a, b = graph:AddNode(Vector()), graph:AddNode(Vector(200, 0, 0))
  graph:Link(a, b, 'walk')
  w.wall = true
  w.bgNPC.NavGenerator.Start({
    seeds = {Vector()},
    center = Vector(),
    radius = 600
  })

  w.Run()
  check(graph:FindNearest(Vector(400, 0, 0), 10) == nil, 'a wall stops generation')
  w.wall = false
  w.bgNPC.NavGenerator.Start({
    seeds = {Vector()},
    center = Vector(),
    radius = 600
  })

  w.Run()
  check(graph:FindNearest(Vector(600, 0, 0), 10) ~= nil, 'traverse old nodes to extend the frontier after a wall opens')
  check(graph:GetPos(a) == Vector() and graph:GetPos(b) == Vector(200, 0, 0), 'authored nodes are preserved')
  w.values.bgn_nav_generator_max_nodes = graph:Count()
  local count = graph:Count()
  w.bgNPC.NavGenerator.Start({
    seeds = {Vector(5000, 0, 0)},
    center = Vector(5000, 0, 0),
    radius = 600
  })

  w.Run()
  check(graph:Count() == count, 'seeds also respect the node limit')
end)

bgNPC.Test.Add('nav.runtime_generation_stays_in_memory', function(check)
  local w, graph = GeneratorWorld()
  local first, second = {
    pos = Vector()
  }, {
    pos = Vector(5000, 0, 0)
  }

  for _, ply in ipairs({first, second}) do
    ply.Alive = function() return true end
    ply.GetPos = function(self) return self.pos end
  end

  w.players = {first, second}
  w.Tick()
  w.Run()
  check(w.provider.source == 'empty' and not w.provider.saved, 'automatic generation never saves a route file')
  check(graph:FindNearest(second.pos, 10) ~= nil, 'every player gets a region centred on that player')
  check(graph:FindNearest(Vector(5400, 0, 0), 10) ~= nil, 'the second region expands beyond its seed')
  first.pos = Vector(200, 0, 0)
  w.Tick()
  check(w.tasks.BGN_NavGenerator ~= nil, 'a nearby point does not stop the next pass')
  if w.tasks.BGN_NavGenerator then w.Run() end
  check(graph:FindNearest(Vector(600, 0, 0), 10) ~= nil, 'traverse existing nodes to extend the region')
  check(w.provider:GetGraph() == graph and not w.provider.saved, 'save progress retains the graph only in memory')
  first.pos, second.pos = Vector(10000, 0, 0), Vector(15000, 0, 0)
  w.values.bgn_dynamic_nodes_save_progress = 0
  w.Tick()
  w.Run()
  local replacement = w.provider:GetGraph()
  check(replacement ~= graph and not replacement:FindNearest(Vector(), 10), 'without save progress, rebuild only current player regions')
  check(replacement:FindNearest(first.pos, 10) and replacement:FindNearest(second.pos, 10), 'rebuilding keeps both player regions')
  check(not w.provider.saved, 'rebuilding also performs no file write')
  for _, source in ipairs({'file', 'dupe', 'legacy'}) do
    w.provider.source = source
    w.Tick()
    check(w.tasks.BGN_NavGenerator == nil, 'preserve authored ' .. source .. ' routes')
  end

  w.provider.source = 'empty'
  w.values.bgn_dynamic_nodes = 0
  w.Tick()
  check(w.tasks.BGN_NavGenerator == nil, 'the dynamic switch disables generation')
  w.values.bgn_dynamic_nodes, w.values.bgn_enable = 1, 0
  w.Tick()
  check(w.tasks.BGN_NavGenerator == nil, 'the addon switch disables generation')
  w.bgNPC.NavGenerator.Start({
    seeds = {first.pos},
    center = first.pos,
    radius = 200,
    save = true
  })

  w.Run()
  check(w.provider.saved ~= nil and w.provider.source == 'file', 'explicit manual generation still saves an authored route')
end)

bgNPC.Test.Add('spawner.stuck_uses_collision_not_prop_bounds', function(check)
  local w = setmetatable({}, {
    __index = _G
  })

  w.IsValid = function(ent) return istable(ent) end
  local function Entity(class)
    return {
      GetClass = function() return class end,
      IsPlayer = function() return class == 'player' end,
      IsNPC = function() return class == 'npc_citizen' end,
      IsNextBot = function() return class == 'bgn_nextbot' end,
      IsVehicle = function() return class == 'prop_vehicle_jeep' end,
      IsMarkedForDeletion = function(self) return self.removed or false end,
      IsWorld = function() return false end
    }
  end

  local npc, prop = Entity('bgn_nextbot'), Entity('prop_dynamic')
  npc.OBBMins = function() return Vector(-13, -13, 0) end
  npc.OBBMaxs = function() return Vector(13, 13, 72) end
  npc.GetPos = function() return Vector(100, 200, 300) end
  w.entities = {npc, prop}
  w.ents = {
    FindInBox = function() return w.entities end
  }

  w.GetConVar = function()
    return {
      GetFloat = function() return 3000 end
    }
  end

  w.util = {
    TraceHull = function(data)
      w.trace = data
      if w.brush then
        return {
          Hit = true
        }
      end

      for _, ent in ipairs(w.entities) do
        if ent.colliding and data.mask == MASK_NPCSOLID and data.filter(ent) then
          return {
            Hit = true
          }
        end
      end
      return {
        Hit = false
      }
    end
  }

  w.bgNPC = {
    Table = bgNPC.Table,
    Util = bgNPC.Util,
    Animator = {
      Stop = function() end
    }
  }

  Load(w, 'spawner/sv_spawner.lua')
  check(not w.bgNPC:NPCIsStuck(npc), 'a map prop bounding box alone cannot block a spawn')
  for _, class in ipairs({'prop_dynamic', 'prop_physics', 'func_brush', 'func_door', 'player', 'npc_citizen', 'bgn_nextbot', 'prop_vehicle_jeep'}) do
    local obstacle = Entity(class)
    obstacle.colliding = true
    w.entities = {npc, obstacle}
    check(w.bgNPC:NPCIsStuck(npc), class .. ' physical collision blocks spawning')
    obstacle.removed = true
    check(not w.bgNPC:NPCIsStuck(npc), 'ignore pending removal: ' .. class)
  end

  npc.colliding, w.entities = true, {npc}
  check(not w.bgNPC:NPCIsStuck(npc, Vector(400, 500, 600)), 'ignore the checked body itself')
  check(w.trace.start == Vector(400, 500, 600), 'respawn checks use the requested destination')
  w.brush = true
  check(w.bgNPC:NPCIsStuck(npc), 'world walls still block spawning')
  w.brush, w.entities = false, {Entity('trigger_hurt')}
  check(w.bgNPC:NPCIsStuck(npc), 'hurt trigger volumes remain forbidden')
end)
