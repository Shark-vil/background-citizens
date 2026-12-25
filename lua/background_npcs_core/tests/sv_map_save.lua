bgNPC.Test.Add('nav.map_save_round_trip', function(check)
  local map = game.GetMap()
  local paths = {
    graph = bgNPC.Nav.CustomProvider.GraphPath(map),
    seats = 'background_npcs/seats/' .. map .. '.dat',
    dv = 'decentvehicle/' .. map .. '.txt',
    spawn_areas = bgNPC.SpawnAreaPath(map)
  }
  local graph = bgNPC.NodeGraph()
  graph:AddNode(Vector(55, 10, 0))
  graph:AddNode(Vector(75, 10, 0))
  graph:AddNode(Vector(90, 10, 0))
  graph:Link(1, 2, 'walk')
  graph:Link(2, 3)
  local graphBytes = graph:Serialize()
  local files = {
    [paths.graph] = 'older saved graph',
    [paths.seats] = util.Compress('[{"position":"[1 2 3]"}]'),
    [paths.dv] = util.Compress('{"Waypoints":[]}'),
    [paths.spawn_areas] = '{"Station":{"startPoint":"[0 0 0]","endPoint":"[64 64 64]","combat":"pause"}}'
  }
  local api = {
    NodeGraph = bgNPC.NodeGraph,
    Nav = {
      CustomProvider = bgNPC.Nav.CustomProvider,
      GetProvider = function()
        return {
          Count = function() return graph:Count() end,
          GetGraph = function() return graph end
        }
      end
    },
    SpawnAreaPath = bgNPC.SpawnAreaPath
  }
  local env = setmetatable({
    bgNPC = api,
    file = {
      Read = function(path) return files[path] end,
      Exists = function(path) return files[path] ~= nil end,
      Size = function(path) return #files[path] end,
      CreateDir = function() end,
      Write = function(path, bytes) files[path] = bytes end
    }
  }, { __index = _G })
  setfenv(assert(CompileFile('background_npcs_core/nav/io/sv_map_save.lua')), env)()
  local data = api.MapSave.Capture()
  check(table.Count(data) == 4, 'one snapshot carries all four datasets')
  local dupe = { id = 'BGN_NODES', map = map, encoding = 'bgn_map_base64', data = data }
  local copy = bgNPC.NavEditor.GraphFromDupe(dupe)
  check(copy and copy:GetPos(1) == Vector(55, 10, 0), 'duplication uses active graph')
  local original = files
  local script = api.MapSave.WorkshopScript(map, data)
  local run = setfenv(CompileString(script, 'Workshop map pack test', false), env)
  files = {}
  env.game = { GetMap = function() return 'wrong_map' end }
  run()
  check(not next(files), 'Workshop script only installs on its map')
  env.game = game
  run()
  check(files[paths.graph] == graphBytes, 'Workshop pack installs active graph')
  local nodes = 'background_npcs/nodes/' .. map .. '.dat'
  local route = util.JSONToTable(util.Decompress(files[nodes]), true)
  check(route.version == '1.2' and #route.nodes == 3, 'Legacy route installed')
  check(route.nodes[1].links.walk[1] == 2 and route.nodes[2].links.walk[1] == 1, 'bidirectional walk')
  check(route.nodes[3].parents[1] == 2 and not route.nodes[3].links.walk, 'untyped neighbour preserved')
  files = {[nodes] = 'local route'}
  run()
  check(not files[paths.graph] and files[nodes] == 'local route', 'local route keeps conversion priority')
  for _, key in ipairs({ 'seats', 'dv', 'spawn_areas' }) do
    check(files[paths[key]] == original[paths[key]], key .. ' survives Workshop export byte for byte')
  end

  -- Run the same generated script with the component installer mounted.
  local installer = 'background_npcs_preset/sv_components.lua'
  env.include = function(path)
    check(path == installer, 'uses the component installer')
    return setfenv(assert(CompileFile(path)), env)()
  end
  files = {[installer] = true}
  run()
  check(files[paths.graph] == graphBytes and files[nodes], 'both route formats seeded')
  files[paths.graph], files[nodes] = 'edited graph', nil
  run()
  check(files[paths.graph] == 'edited graph' and files[nodes], 'Legacy repair preserves edited graph')

  files = { [paths.seats] = 'local seats' }
  local installed = api.MapSave.InstallCompanions(data)
  check(installed.dv and installed.spawn_areas, 'duplication installs missing companions')
  check(files[paths.dv] == original[paths.dv] and files[paths.spawn_areas] == original[paths.spawn_areas], 'duplication restores both datasets')
  check(files[paths.seats] == 'local seats' and files[paths.graph] == nil, 'duplication preserves local files and previews graph')
  run()
  check(files[paths.seats] == 'local seats', 'Workshop pack preserves local files')
  dupe.data = { spawn_areas = data.spawn_areas }
  local _, err = bgNPC.NavEditor.GraphFromDupe(dupe)
  check(err == nil, 'a zone-only duplication can load')
end)
