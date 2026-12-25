local nodes = 'background_npcs/nodes/test_map.dat'
local graph = 'background_npcs/graph/test_map.dat'
local roads = 'decentvehicle/test_map.txt'
local marker = 'background_npcs/presets/test_map/revision.txt'
local admin = {IsAdmin = function() return true end}
local guest = {IsAdmin = function() return false end}

local function PresetFixture(saved, loader)
  local state = {sent = {}}
  local env = setmetatable({
    BGN_LOADER = loader or 'core',
    game = {GetMap = function() return 'test_map' end},
    file = {
      Read = function(path) return saved[path] end,
      Exists = function(path) return saved[path] ~= nil end,
      Delete = function(path) saved[path] = nil end,
      CreateDir = function(path) saved[path] = true end,
      Write = function(path, data)
        if path ~= state.fail then saved[path] = data end
      end,
    },
    util = setmetatable({AddNetworkString = function() end}, {__index = util}),
    hook = {Add = function(_, _, callback) state.ready = callback end},
    player = {GetHumans = function() return {admin, guest} end},
    IsValid = function(ply) return ply ~= nil end,
    ErrorNoHalt = function() end,
    net = {
      Receive = function(_, callback) state.receive = callback end,
      Start = function() state.message = {} end,
      WriteUInt = function(value) table.insert(state.message, value) end,
      WriteString = function(value) table.insert(state.message, value) end,
      ReadUInt = function() return state.requested end,
      Send = function(ply) state.sent[ply] = state.message end,
    },
  }, {__index = _G})
  local load = CompileFile('background_npcs_preset/sv_components.lua')
  setfenv(load, env)
  load()({
    nodes = {path = nodes, revision = 2, data = util.Compress('new nodes'), previous = {[1] = util.SHA256('old nodes')}},
    dv = {path = roads, revision = 2, data = util.Compress('new roads'), previous = {[1] = util.SHA256('old roads')}}
  })
  if state.ready then state.ready(admin) end
  if state.sent[admin] then state.requested = state.sent[admin][1] end
  return state
end

bgNPC.Test.Add('bundled files recover independently across loaders', function(check)
  local saved = {}
  local state = PresetFixture(saved)
  check(util.Decompress(saved[nodes]) == 'new nodes' and util.Decompress(saved[roads]) == 'new roads', 'fresh install')
  check(not saved[marker] and not state.sent[admin], 'no marker or prompt')
  saved[marker], saved[graph] = '99', 'edited'
  saved[nodes], saved[roads] = nil, util.Compress('future roads')
  local legacy = PresetFixture(saved, 'legacy')
  check(util.Decompress(saved[nodes]) == 'new nodes' and not legacy.receive, 'Legacy recovers with a graph')
  check(util.Decompress(saved[roads]) == 'future roads' and saved[graph] == 'edited', 'unknown data preserved')
  saved[nodes], saved[roads] = util.Compress('custom'), ''
  state = PresetFixture(saved)
  check(util.Decompress(saved[roads]) == 'new roads' and not state.sent[admin], 'empty file repaired')
  check(util.Decompress(saved[nodes]) == 'custom', 'custom nodes preserved')
  saved[nodes], saved[roads] = nil, nil
  PresetFixture(saved)
  check(saved[nodes] and saved[roads] and saved[marker] == '99', 'marker cannot block recovery')
  saved[nodes] = nil
  saved['background_npcs/nodes/test_map.json'] = '{"version":"1.2","nodes":[]}'
  PresetFixture(saved)
  check(util.Decompress(saved[nodes]) == saved['background_npcs/nodes/test_map.json'], 'preserve JSON route')
end)

bgNPC.Test.Add('preset approval covers exact files and rolls back failed updates', function(check)
  local saved = {[nodes] = util.Compress('old nodes'), [roads] = util.Compress('old roads'), [graph] = 'edited'}
  local state = PresetFixture(saved)
  state.ready(guest)
  state.receive(32, guest)
  check(not state.sent[guest] and saved[graph] == 'edited', 'guests excluded')
  saved[graph] = 'changed'
  state.receive(32, admin)
  check(saved[graph] == 'changed' and state.sent[admin][1] ~= state.requested, 'stale approval rejected')
  state.requested = state.sent[admin][1]
  state.fail = nodes
  state.receive(32, admin)
  check(state.sent[admin][2] == 2 and saved[graph] == 'changed', 'failure reported')
  check(util.Decompress(saved[roads]) == 'old roads' and util.Decompress(saved[nodes]) == 'old nodes', 'rollback')
  state.fail = nil
  state.receive(32, admin)
  check(not saved[graph] and state.sent[admin][1] == 0, 'retry clears graph and pending status')
  check(util.Decompress(saved[nodes]) == 'new nodes' and util.Decompress(saved[roads]) == 'new roads', 'retry applied')
  local backup
  for path, data in pairs(saved) do
    if path:find('/backups/', 1, true) and data == 'changed' then backup = path end
  end
  check(backup ~= nil, 'edited graph backed up')
end)

bgNPC.Test.Add('road update preserves custom routes and rechecks edits', function(check)
  local saved = {[nodes] = util.Compress('custom'), [roads] = util.Compress('old roads'), [graph] = 'edited'}
  local state = PresetFixture(saved)
  check(state.sent[admin][3] == 1 and state.sent[admin][4] == 'dv', 'only roads offered')
  saved[roads] = util.Compress('edited roads')
  state.receive(32, admin)
  check(util.Decompress(saved[roads]) == 'edited roads', 'late edit preserved')
  saved[roads] = util.Compress('old roads')
  state = PresetFixture(saved)
  state.receive(32, admin)
  check(saved[graph] == 'edited' and util.Decompress(saved[nodes]) == 'custom', 'pedestrian edits preserved')
  check(util.Decompress(saved[roads]) == 'new roads', 'roads updated')
end)
