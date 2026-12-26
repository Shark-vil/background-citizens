-- Server autorun. A revision describes one published payload, never the state of DATA.
local CHANNEL = 'bgn_preset_components'
local function Read(path)
  return file.Read(path, 'DATA')
end

local function Write(path, data)
  if data == nil then
    if file.Exists(path, 'DATA') then file.Delete(path) end
    return not file.Exists(path, 'DATA')
  end

  file.CreateDir(string.GetPathFromFilename(path))
  file.Write(path, data)
  return Read(path) == data
end

local function Report(message, path)
  ErrorNoHalt('[Background NPCs] ' .. message .. ' ' .. path .. '\n')
end

-- A .dat takes priority over an existing user's .json in both loaders.
local function Seed(path, data)
  local existing = Read(path)
  if existing == nil and file.Exists(path, 'DATA') then
    Report('Could not read', path)
    return false
  end
  if existing and existing ~= '' then return false end

  local json = path:gsub('%.dat$', '.json')
  if path:find('background_npcs/nodes/', 1, true) and file.Exists(json, 'DATA') then
    local source = Read(json)
    if not source then
      Report('Could not read', json)
      return false
    end
    if source ~= '' then data = util.Compress(source) end
  end

  if not data or data == '' or not Write(path, data) then
    Report('Could not install', path)
    if not Write(path, existing) then Report('Could not restore', path) end
    return false
  end
  return true
end

local function Digest(bytes, raw)
  if not bytes then return end
  local content = bytes
  if not raw then content = util.Decompress(bytes) end
  if content then return util.SHA256(content) end
end

-- Only a known older release is replaceable. Unknown data may be edited or newer.
local function Pending(files, graph)
  local updates, signature = {}, {}
  for key, entry in SortedPairs(files) do
    if entry.previous then
      local bytes = Read(entry.path)
      local hash = Digest(bytes, key == 'spawn_areas')
      if hash and hash ~= entry.hash then
        for revision, previous in pairs(entry.previous) do
          if revision < entry.revision and hash == previous then
            updates[key] = revision
            signature[#signature + 1] = key .. hash .. entry.hash .. entry.revision
            if key == 'nodes' then
              signature[#signature + 1] = util.SHA256(Read(graph) or '')
            end
            break
          end
        end
      end
    end
  end
  if #signature == 0 then return updates, 0 end
  return updates, math.max(1, tonumber(util.CRC(table.concat(signature))))
end

-- Back up the entire approved change before the first write. The graph is
-- derived from nodes, but may also contain edits made only in Core.
local function Apply(files, updates, graph, directory)
  local paths, replacement, previous = {}, {}, {}
  for key in SortedPairs(updates) do
    local entry = files[key]
    paths[#paths + 1] = entry.path
    replacement[entry.path] = entry.data
  end
  if updates.nodes then paths[#paths + 1] = graph end

  local backup = directory .. 'backups/' .. os.time()
  while file.Exists(backup, 'DATA') do
    backup = backup .. '_retry'
  end
  for _, path in ipairs(paths) do
    previous[path] = Read(path)
    if not previous[path] and file.Exists(path, 'DATA') then
      Report('Could not read', path)
      return false
    end
    if previous[path] and not Write(backup .. '/' .. path, previous[path]) then
      Report('Could not back up', path)
      return false
    end
  end

  for index, path in ipairs(paths) do
    if not Write(path, replacement[path]) then
      Report('Could not update', path)
      for i = index, 1, -1 do
        if not Write(paths[i], previous[paths[i]]) then
          Report('Rollback failed. Backup:', backup .. '/' .. paths[i])
        end
      end
      return false
    end
  end
  return true
end

return function(files)
  local map = game.GetMap()
  local directory = 'background_npcs/presets/' .. map .. '/'
  local graph = 'background_npcs/graph/' .. map .. '.dat'
  local history = false
  for key, entry in pairs(files) do
    if key ~= 'graph' then Seed(entry.path, entry.data) end
    if key ~= 'graph' and entry.previous then
      entry.hash = Digest(entry.data, key == 'spawn_areas')
      if not entry.hash then
        Report('Invalid preset', entry.path)
        entry.previous = nil
      else
        history = true
      end
    end
  end
  -- The native snapshot belongs to the bundled nodes. A local route must
  -- remain the conversion source when the user has no Core graph yet.
  if files.graph and files.nodes and Read(files.nodes.path) == files.nodes.data then
    Seed(graph, files.graph.data)
  end
  if BGN_LOADER == 'legacy' or not history then return end

  local updates, token = Pending(files, graph)
  local function SendStatus(ply, result)
    net.Start(CHANNEL)
    net.WriteUInt(token, 32)
    net.WriteUInt(result or 0, 2)
    net.WriteUInt(table.Count(updates), 8)
    for key, revision in SortedPairs(updates) do
      net.WriteString(key)
      net.WriteUInt(revision, 32)
      net.WriteUInt(files[key].revision, 32)
    end
    net.Send(ply)
  end

  util.AddNetworkString(CHANNEL)
  hook.Add('BGN_PlayerReady', 'BGN_PresetUpdate', function(ply)
    if token ~= 0 and IsValid(ply) and ply:IsAdmin() then SendStatus(ply) end
  end)

  net.Receive(CHANNEL, function(bits, ply)
    if bits ~= 32 or not IsValid(ply) or not ply:IsAdmin() then return end
    local requested = net.ReadUInt(32)
    updates, token = Pending(files, graph)
    local result = 0
    if token ~= 0 and requested == token then
      result = Apply(files, updates, graph, directory) and 1 or 2
      updates, token = Pending(files, graph)
    end
    for _, admin in ipairs(player.GetHumans()) do
      if admin:IsAdmin() then SendStatus(admin, result) end
    end
  end)
end
