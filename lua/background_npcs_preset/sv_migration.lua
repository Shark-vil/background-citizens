-- Included by a bundled preset during server autorun, before navigation providers load.
local CHANNEL = 'bgn_preset_update'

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

return function(revision, files)
  local map = game.GetMap()
  local directory = 'background_npcs/presets/' .. map .. '/'
  local marker = directory .. 'revision.txt'
  local graph = 'background_npcs/graph/' .. map .. '.dat'
  local nodes = 'background_npcs/nodes/' .. map .. '.dat'

  local function Pending()
    -- Later installs never downgrade a save when an older Workshop build is mounted.
    return (tonumber(Read(marker)) or 0) < revision
  end

  -- A first install can seed missing files. An unversioned save can be stamped
  -- only when its files match, and an existing converted graph stays authoritative.
  if Pending() and not file.Exists(marker, 'DATA') then
    local matches = not files[nodes] or file.Exists(nodes, 'DATA') or not file.Exists(graph, 'DATA')
    for path, data in pairs(files) do
      if file.Exists(path, 'DATA') and Read(path) ~= data then matches = false end
    end

    if matches then
      for path, data in pairs(files) do
        if not file.Exists(path, 'DATA') and not Write(path, data) then
          ErrorNoHalt('[Background NPCs] Could not seed preset file ' .. path .. '\n')
          matches = false
        end
      end

      if matches then Write(marker, tostring(revision)) end
    end
  end

  local function Apply()
    local paths = {marker}
    for path, data in pairs(files) do
      if Read(path) ~= data then paths[#paths + 1] = path end
    end
    local replace_graph = files[nodes] and Read(nodes) ~= files[nodes]
    if replace_graph then paths[#paths + 1] = graph end

    -- Keep duplicates in separate directories so a retry never overwrites a backup.
    local backup = directory .. 'backups/' .. revision .. '_' .. os.time()
    while file.Exists(backup, 'DATA') do
      backup = backup .. '_retry'
    end

    local previous = {}
    for _, path in ipairs(paths) do
      previous[path] = Read(path)
      if file.Exists(path, 'DATA') and previous[path] == nil then
        ErrorNoHalt('[Background NPCs] Could not read preset file ' .. path .. '\n')
        return false
      end

      if previous[path] and not Write(backup .. '/' .. path, previous[path]) then
        ErrorNoHalt('[Background NPCs] Could not back up preset file ' .. path .. '\n')
        return false
      end
    end

    local function Restore(failed_path)
      ErrorNoHalt('[Background NPCs] Could not update preset file ' .. failed_path .. '\n')
      for _, path in ipairs(paths) do
        if not Write(path, previous[path]) then
          ErrorNoHalt('[Background NPCs] Preset rollback failed for ' .. path .. '. Backup: ' .. backup .. '\n')
        end
      end
      return false
    end

    for _, path in ipairs(paths) do
      if files[path] and not Write(path, files[path]) then return Restore(path) end
    end

    -- The custom provider prefers its cached conversion over the bundled 1.x nodes.
    if replace_graph and not Write(graph, nil) then return Restore(graph) end
    if not Write(marker, tostring(revision)) then return Restore(marker) end
    return true
  end

  local function SendStatus(ply, result)
    net.Start(CHANNEL)
    net.WriteUInt(Pending() and revision or 0, 32)
    net.WriteUInt(result or 0, 2)
    net.Send(ply)
  end

  util.AddNetworkString(CHANNEL)
  hook.Add('BGN_PlayerReady', 'BGN_PresetUpdate', function(ply)
    if IsValid(ply) and ply:IsAdmin() and Pending() then SendStatus(ply) end
  end)

  net.Receive(CHANNEL, function(bits, ply)
    if bits ~= 32 or not IsValid(ply) or not ply:IsAdmin() then return end
    local requested = net.ReadUInt(32)
    if requested ~= revision or not Pending() then
      SendStatus(ply)
      return
    end

    if not Apply() then
      SendStatus(ply, 2)
      return
    end

    for _, admin in ipairs(player.GetHumans()) do
      if admin:IsAdmin() then SendStatus(admin, 1) end
    end
  end)
end
