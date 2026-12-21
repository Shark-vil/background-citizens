local function PresetFixture(saved, revision)
  local nodes = 'background_npcs/nodes/test_map.dat'
  local graph = 'background_npcs/graph/test_map.dat'
  local roads = 'decentvehicle/test_map.txt'
  local marker = 'background_npcs/presets/test_map/revision.txt'
  local admin, guest = {IsAdmin = function() return true end}, {IsAdmin = function() return false end}
  local state = {saved = saved, sent = {}}
  local env = setmetatable({
    game = {GetMap = function() return 'test_map' end},
    file = {
      Read = function(path) return saved[path] end,
      Exists = function(path) return saved[path] ~= nil end,
      Delete = function(path) saved[path] = nil end,
      CreateDir = function(path) saved[path] = saved[path] or true end,
      Write = function(path, data)
        if path ~= state.fail then saved[path] = data end
      end,
    },
    util = {AddNetworkString = function() end},
    hook = {Add = function(_, _, callback) state.ready = callback end},
    player = {GetHumans = function() return {admin, guest} end},
    IsValid = function(ply) return ply ~= nil end,
    ErrorNoHalt = function() end,
    net = {
      Receive = function(_, callback) state.receive = callback end,
      Start = function() state.message = {} end,
      WriteUInt = function(value) table.insert(state.message, value) end,
      ReadUInt = function() return state.requested end,
      Send = function(ply) state.sent[ply] = state.message end,
    },
  }, {__index = _G})
  local load = CompileFile('background_npcs_preset/sv_migration.lua')
  setfenv(load, env)
  load()(revision, {[nodes] = 'new nodes', [roads] = 'new roads'})
  return state, admin, guest, nodes, graph, roads, marker
end

bgNPC.Test.Add('bundled preset seeds a fresh install and never downgrades', function(check)
  local state, admin, _, nodes, _, roads, marker = PresetFixture({}, 1)
  check(state.saved[nodes] == 'new nodes' and state.saved[roads] == 'new roads', 'both files seeded')
  check(state.saved[marker] == '1', 'initial revision persisted')
  state.ready(admin)
  check(not state.sent[admin], 'fresh install has no prompt')

  state.saved[marker] = '2'
  state.saved[roads] = 'future data'
  local old, old_admin = PresetFixture(state.saved, 1)
  old.ready(old_admin)
  check(old.saved[roads] == 'future data' and not old.sent[old_admin], 'older addon keeps newer data')
end)

bgNPC.Test.Add('bundled preset applies only for admins and retries a failed write', function(check)
  local saved = {
    ['background_npcs/nodes/test_map.dat'] = 'old nodes',
    ['background_npcs/graph/test_map.dat'] = 'edited graph',
    ['decentvehicle/test_map.txt'] = 'old roads',
  }
  local state, admin, guest, nodes, graph, roads, marker = PresetFixture(saved, 1)
  state.ready(guest)
  state.requested = 1
  state.receive(32, guest)
  check(not state.sent[guest] and saved[roads] == 'old roads', 'guest cannot see or apply update')
  state.ready(admin)
  check(state.sent[admin][1] == 1, 'admin receives pending revision')
  state.requested = 2
  state.receive(32, admin)
  check(saved[roads] == 'old roads', 'stale request leaves files unchanged')

  state.requested = 1
  state.fail = marker
  state.receive(32, admin)
  check(state.sent[admin][2] == 2 and not saved[marker], 'failed write leaves revision pending')
  check(saved[nodes] == 'old nodes' and saved[graph] == 'edited graph' and saved[roads] == 'old roads',
    'failed write restores previous files')

  state.fail = nil
  state.receive(32, admin)
  check(saved[nodes] == 'new nodes' and not saved[graph] and saved[roads] == 'new roads', 'new files installed')
  check(saved[marker] == '1' and state.sent[admin][1] == 0, 'successful update clears pending state')
  local backup
  for path, data in pairs(saved) do
    if path:find('/backups/', 1, true) and data == 'edited graph' then backup = path end
  end
  check(backup ~= nil, 'edited graph backed up')
end)

bgNPC.Test.Add('bundled road update preserves an unchanged BGN route', function(check)
  local saved = {
    ['background_npcs/nodes/test_map.dat'] = 'new nodes',
    ['background_npcs/graph/test_map.dat'] = 'edited graph',
    ['decentvehicle/test_map.txt'] = 'old roads',
    ['background_npcs/presets/test_map/revision.txt'] = '1',
  }
  local state, admin, _, _, graph, roads, marker = PresetFixture(saved, 2)
  state.requested = 2
  state.receive(32, admin)
  check(saved[graph] == 'edited graph', 'roads-only update preserves custom pedestrian graph')
  check(saved[roads] == 'new roads' and saved[marker] == '2', 'new road revision installed')
end)
