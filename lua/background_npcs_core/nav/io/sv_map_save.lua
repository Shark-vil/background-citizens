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

-- Standalone Workshop script. Each installed file is a default for new servers.
function MapSave.WorkshopScript(map, data)
  local lines = {
    '-- Background NPCs map pack',
    string.format('if game.GetMap() ~= %q then return end', map),
    'local files = {'
  }
  for key, path in SortedPairs(Paths(map)) do
    if data[key] then lines[#lines + 1] = string.format('  [%q] = %q,', path, data[key]) end
  end
  lines[#lines + 1] = [[}
for path, encoded in pairs(files) do
  if not file.Exists(path, 'DATA') then
    file.CreateDir(string.GetPathFromFilename(path))
    file.Write(path, util.Base64Decode(encoded))
  end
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
