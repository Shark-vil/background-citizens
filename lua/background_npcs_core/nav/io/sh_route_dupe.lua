-- Route duplications keep world coordinates, including old SLibrary BGN_NODES duplications.
local Editor = bgNPC.NavEditor
local Net = bgNPC.Net
local MAP_ENCODING = 'bgn_map_base64'

function Editor.GraphFromDupe(dupe)
  if not istable(dupe) or dupe.id ~= 'BGN_NODES' then return nil, 'not a route duplication' end
  if dupe.map and dupe.map ~= game.GetMap() then return nil, 'route belongs to another map' end
  local data = dupe.data
  if dupe.encoding == MAP_ENCODING then
    if dupe.map ~= game.GetMap() or not istable(data) then return nil, 'invalid map save' end
    if data.graph == nil then
      if isstring(data.seats) or isstring(data.dv) or isstring(data.spawn_areas) then return nil end
      return nil, 'empty map save'
    end
    return bgNPC.NodeGraph.Deserialize(isstring(data.graph) and util.Base64Decode(data.graph) or nil)
  end
  if dupe.encoding == 'bgn_graph_base64' then return bgNPC.NodeGraph.Deserialize(isstring(data) and util.Base64Decode(data) or nil) end
  if isstring(data) then data = util.JSONToTable(data, true) end
  if istable(data) and data.format == bgNPC.NodeGraph.FORMAT then return bgNPC.NodeGraph.FromTable(data) end
  return bgNPC.LegacyNodes.ToGraph(data)
end

if SERVER then
  local function LoadDupe(ply, dupe)
    if not IsValid(ply) or not (ply:IsAdmin() or ply:IsSuperAdmin()) then return end
    if hook.Run('CanArmDupe', ply) == false then return end
    local graph, err = Editor.GraphFromDupe(dupe)
    if err then
      bgNPC.Util.Notify(ply, 'Map save was not loaded: ' .. err, NOTIFY_ERROR)
      return
    end

    if dupe.encoding == MAP_ENCODING then
      local installed, failed = bgNPC.MapSave.InstallCompanions(dupe.data)
      if installed.spawn_areas then bgNPC:LoadSpawnAreas() end
      if installed.seats then BGN_SEAT:Initialize() end
      if #failed > 0 then
        bgNPC.Util.Notify(ply, 'Could not install map data: ' .. table.concat(failed, ', '), NOTIFY_ERROR)
      end
      if installed.dv then
        bgNPC.Util.Notify(ply, 'DV waypoints installed. Reload the map to apply them.', NOTIFY_GENERIC)
      end
      if not graph and #failed == 0 then
        local message = next(installed) and 'Map files installed' or 'All included map files already exist'
        bgNPC.Util.Notify(ply, message, NOTIFY_GENERIC)
      end
    end

    if graph then
      bgNPC.Nav.Load('custom', graph)
      Net.Send('bgn_nav_editor_graph', ply, util.Base64Encode(graph:Serialize(), true))
      bgNPC.Util.Notify(ply, 'Route loaded from duplication: ' .. graph:Count() .. ' points', NOTIFY_GENERIC)
    end
  end

  Net.Receive('bgn_route_dupe_load', LoadDupe, {
    admin = true
  })

  -- SLibrary may still be installed alongside other addons.
  hook.Add('OnLoadDuplicator', 'BGN_RouteDupe', function(ply, id, data)
    if id ~= 'BGN_NODES' then return end
    LoadDupe(ply, {
      id = id,
      data = data
    })
    return false
  end)

  bgNPC.Commands.Register('bgn_save_map', {
    admin = true,
    help = 'Saves BGN nodes, seats, DV waypoints and spawn zones to your duplications.',
    server = function(ply)
      if not IsValid(ply) then return end
      local data = bgNPC.MapSave.Capture()
      if not next(data) then
        bgNPC.Util.Notify(ply, 'No map data to save.', NOTIFY_ERROR)
        return
      end

      Net.Send('bgn_route_dupe_save', ply, {
        id = 'BGN_NODES',
        slibrary = true,
        map = game.GetMap(),
        encoding = MAP_ENCODING,
        data = data,
      })
    end,
  })
  return
end

-- Register the server command on clients too, for console and spawn menu forwarding.
bgNPC.Commands.Register('bgn_save_map', {
  admin = true
})

local pending
local MAX_DUPE_JSON_BYTES = 5 * 1024 * 1024
Net.Receive('bgn_route_dupe_save', function(_, dupe) pending = dupe end, {
  admin = true
})

hook.Add('PostRender', 'BGN_SaveRouteDupe', function()
  if not pending then return end
  local dupe = pending
  pending = nil
  local json = util.TableToJSON(dupe)
  if not json or #json > MAX_DUPE_JSON_BYTES then
    notification.AddLegacy('Map data is too large for a duplication. Use Save for the Workshop.', NOTIFY_ERROR, 6)
    return
  end

  local picture = render.Capture({
    format = 'jpg',
    x = 0,
    y = 0,
    w = 512,
    h = 512
  })

  if not picture then
    notification.AddLegacy('Could not capture duplication preview; try saving again', NOTIFY_ERROR, 4)
    return
  end

  local saved = engine.WriteDupe(util.Compress(json), picture)
  notification.AddLegacy(saved and 'Map data saved to duplications' or 'Could not save duplication', saved and NOTIFY_GENERIC or NOTIFY_ERROR, 4)
end)

local function LoadRouteDupe(ply, dupe)
  if not istable(dupe) or dupe.id ~= 'BGN_NODES' then return end
  if ply:IsAdmin() or ply:IsSuperAdmin() then Net.SendToServer('bgn_route_dupe_load', dupe) end
  return false
end

hook.Add('OnLoadDuplicator', 'BGN_RouteDupe', function(ply, id, data)
  return LoadRouteDupe(ply, {
    id = id,
    data = data
  })
end)

local function InstallDupeCommand()
  local original = concommand.GetTable().dupe_arm
  if not original or original == Editor.dupe_arm_wrapper then return end
  Editor.dupe_arm_wrapper = function(ply, cmd, args, ...)
    local dupe = args[1] and engine.OpenDupe(args[1])
    local json = dupe and util.Decompress(dupe.data, MAX_DUPE_JSON_BYTES)
    local data = json and util.JSONToTable(json, true)
    if istable(data) and data.id == 'BGN_NODES' then
      if hook.Run('CanArmDupe', ply) == false then return end
      LoadRouteDupe(ply, data)
      return
    end
    return original(ply, cmd, args, ...)
  end

  concommand.Add('dupe_arm', Editor.dupe_arm_wrapper)
end

hook.Add('InitPostEntity', 'BGN_RouteDupe', InstallDupeCommand)
hook.Add('OnReloaded', 'BGN_RouteDupe', InstallDupeCommand)
timer.Simple(0, InstallDupeCommand)
