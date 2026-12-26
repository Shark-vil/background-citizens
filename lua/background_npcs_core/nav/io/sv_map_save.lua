local MapSave = {}
bgNPC.MapSave = MapSave

local function Paths(map)
  return {
    graph = bgNPC.Nav.CustomProvider.GraphPath(map),
    seats = 'background_npcs/seats/' .. map .. '.dat',
    dv = 'decentvehicle/' .. map .. '.txt',
    spawn_areas = bgNPC.SpawnAreaPath(map)
  }
end

-- Keep the component files in their native formats so each subsystem can read them.
function MapSave.Capture()
  local data = {}
  for key, path in pairs(Paths(game.GetMap())) do
    local bytes = file.Read(path, 'DATA')
    if key == 'graph' then
      local provider = bgNPC.Nav.GetProvider()
      if provider.GetGraph and provider:Count() > 0 then bytes = provider:GetGraph():Serialize() end
    end
    if bytes and #bytes > 0 then data[key] = util.Base64Encode(bytes, true) end
  end
  return data
end

-- Expand compact IDs and masks into the bidirectional arrays read by Legacy.
-- Keep the native graph alongside this projection for Core-only link bits.
local function LegacyRoute(encoded)
  local graph, err = bgNPC.NodeGraph.Deserialize(util.Base64Decode(encoded))
  if not graph then return nil, err end
  local nodes = {}
  for id = 1, graph:Count() do
    local node = {position = graph:GetPos(id), parents = {}, links = {}}
    for other, mask in SortedPairs(graph.links[id]) do
      table.insert(node.parents, other)
      for name, flag in pairs(bgNPC.NodeGraph.LINK_TYPES) do
        if bit.band(mask, flag) ~= 0 then
          node.links[name] = node.links[name] or {}
          table.insert(node.links[name], other)
        end
      end
    end
    -- Encoding the entire array at once can truncate wide graphs in GMod.
    nodes[id] = util.TableToJSON(node)
    if not nodes[id] then return nil, 'could not encode Legacy node ' .. id end
  end
  local json = '{"version":"1.2","bgn_wid_2341497926":true,"nodes":[' .. table.concat(nodes, ',') .. ']}'
  local bytes = util.Compress(json)
  if not bytes then return nil, 'could not compress Legacy nodes' end
  return bytes
end

-- A published pack carries the digest needed for the next release's previous table.
function MapSave.WorkshopScript(map, data)
  local lines = {
    '-- Background NPCs map pack',
    string.format('if game.GetMap() ~= %q then return end', map),
    'local files = {'
  }
  local paths = Paths(map)
  if data.graph then
    local bytes, err = LegacyRoute(data.graph)
    if not bytes then return nil, err end
    paths.nodes = 'background_npcs/nodes/' .. map .. '.dat'
    data = table.Copy(data)
    data.nodes = util.Base64Encode(bytes, true)
  end
  for key, path in SortedPairs(paths) do
    if data[key] then
      local bytes = util.Base64Decode(data[key])
      local content = bytes
      if key ~= 'spawn_areas' then content = util.Decompress(bytes) end
      if not content then return nil, 'could not decode ' .. path end
      lines[#lines + 1] = string.format('  %s = { -- SHA-256 %s', key, util.SHA256(content))
      lines[#lines + 1] = string.format('    path = %q, revision = 1,', path)
      lines[#lines + 1] = string.format('    data = util.Base64Decode(%q)', data[key])
      lines[#lines + 1] = '  },'
    end
  end
  lines[#lines + 1] = [[}
local installer = 'background_npcs_preset/sv_components.lua'
if file.Exists(installer, 'LUA') then
  local install = include(installer)
  install(files)
  return
end

-- Standalone fallback for older installations.
local function seed(path, bytes)
  if not file.Exists(path, 'DATA') or file.Size(path, 'DATA') == 0 then
    file.CreateDir(string.GetPathFromFilename(path))
    file.Write(path, bytes)
    if file.Read(path, 'DATA') ~= bytes then
      file.Delete(path)
      ErrorNoHalt('[Background NPCs] Could not install ' .. path .. '\n')
    end
  end
end
for key, entry in pairs(files) do
  if key == 'nodes' then
    local path = entry.path:gsub('%.dat$', '.json')
    local json = file.Read(path, 'DATA')
    if json and json ~= '' then
      seed(entry.path, util.Compress(json))
    elseif not json and file.Exists(path, 'DATA') then
      ErrorNoHalt('[Background NPCs] Could not read ' .. path .. '\n')
    else
      seed(entry.path, entry.data)
    end
  elseif key ~= 'graph' then
    seed(entry.path, entry.data)
  end
end
if files.graph and file.Read(files.nodes.path, 'DATA') == files.nodes.data then
  seed(files.graph.path, files.graph.data)
end
]]
  return table.concat(lines, '\n')
end

-- A duplication can preview its graph. Other files are installed only when
-- missing, and their destinations are always derived on the server.
function MapSave.InstallCompanions(data)
  local installed, failed = {}, {}
  for key, path in SortedPairs(Paths(game.GetMap())) do
    if key == 'graph' or data[key] == nil or file.Exists(path, 'DATA') then continue end
    local bytes = isstring(data[key]) and util.Base64Decode(data[key])
    if not bytes or bytes == '' then
      failed[#failed + 1] = key
      continue
    end

    file.CreateDir(string.GetPathFromFilename(path))
    file.Write(path, bytes)
    if file.Read(path, 'DATA') == bytes then
      installed[key] = true
    else
      file.Delete(path)
      failed[#failed + 1] = key
    end
  end
  return installed, failed
end
