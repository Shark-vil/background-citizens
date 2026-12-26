-- Exercise the real disk codec and combat hook without changing map data.
bgNPC.Test.Add('spawner.zone_rules', function(check)
  local saved, hit
  local now = 10
  local api = {
    Actors = { GetByType = function() return {} end }
  }
  local env = setmetatable({
    bgNPC = api,
    file = {
      Exists = function() return saved ~= nil end,
      CreateDir = function() end,
      Write = function(_, data) saved = data end,
      Read = function() return saved end
    },
    hook = { Add = function(event, _, callback) if event == 'PostEntityTakeDamage' then hit = callback end end },
    CurTime = function() return now end,
    IsValid = function(ent) return ent ~= nil end
  }, { __index = _G })
  setfenv(assert(CompileFile('background_npcs_core/spawner/sv_zone_spawner.lua')), env)()

  local first, last = Vector(20, -20, 20), Vector(-20, 20, -20)
  local actors = { police = { mode = 'allowed' }, citizen = false }
  api:SetSpawnArea('42', first, last, actors, {
    restricted = true, tags = 'office', color = Color(5, 6, 7), combat = 'pause'
  })
  api:LoadSpawnAreas()
  local area = api:GetSpawnArea('42')
  check(area.tags == 'office' and area.color.b == 7, 'numeric name and metadata round trip')
  check(api:IsValidSpawnArea('police', Vector()), 'allow exception')
  check(not api:IsValidSpawnArea('unknown', Vector()), 'new types inherit restricted default')
  check(api:IsValidSpawnArea('unknown', Vector(21, 0, 0)), 'outside the box')
  api:SetSpawnArea('closed', first, last, {}, { restricted = true })
  check(not api:IsValidSpawnArea('police', Vector()), 'overlapping block wins')
  api:RemoveSpawnArea('closed')

  actors.police = { mode = 'boosted', count = 1 }
  check(not api:GetPatrolFilter('citizen', Vector(50, 0, 0)), 'spawn-only box permits passage')
  api:SetSpawnArea('42', first, last, actors, { restricted = true })
  local street = Vector(50, 0, 0)
  local visitor = api:GetPatrolFilter('citizen', street)
  local patrol = api:GetPatrolFilter('police', Vector())
  check(visitor(street) and not visitor(Vector()), 'blocked visitor stays outside')
  check(patrol(Vector()) and not patrol(street), 'patrol stays inside')
  check(not api:GetPatrolFilter('police', street), 'police can enter')
  check(not api:GetPatrolFilter('citizen', Vector()), 'visitor can leave')
  check(api:IsPatrollingArea('police', Vector()), 'keep unseen patrol on foot')
  api:SetSpawnArea('42', first, last, actors, { combat = 'pause' })
  function api:FindSpawnPositionAsync(settings)
    check(not settings.accept(Vector(21, 0, 0)), 'reject candidates beyond the box')
    if settings.accept(Vector()) then return Vector() end
  end
  check(api:FindZoneSpawnPosition('police') == Vector(), 'underfilled zone has priority')
  api.Actors.GetByType = function()
    return { { IsAlive = function() return true end, GetNPC = function() return area end } }
  end
  area.GetPos = function() return Vector() end
  check(not api:IsValidSpawnArea('police', Vector()), 'target caps ordinary spawning')
  api.Actors.GetByType = function() return {} end

  local function Body()
    return { IsPlayer = function() return true end, GetPos = function() return Vector() end }
  end
  hit(Body(), { GetAttacker = Body }, true)
  check(not api:IsValidSpawnArea('police', Vector()), 'combat pause')
  now = now + 30
  check(api:IsValidSpawnArea('police', Vector()), 'quiet period elapsed')
  api:SetSpawnArea('42', first, last, actors, { combat = 'stop' })
  hit(Body(), { GetAttacker = Body }, true)
  now = now + 60
  check(not api:IsValidSpawnArea('police', Vector()), 'stop persists')
  api:LoadSpawnAreas()
  check(api:IsValidSpawnArea('police', Vector()), 'reload resets combat')
  check(not api:IsValidSpawnArea('citizen', Vector()), 'old false entry blocks')
end)

bgNPC.Test.Add('spawner.zone_editor_create', function(check)
  local receivers, messages = {}, {}
  local zones = { ['Zone 1'] = {} }
  local tool = {}
  local owner = { GetTool = function() return tool end }
  tool.GetOwner = function() return owner end
  local env = setmetatable({
    TOOL = {},
    hook = { Add = function() end },
    bgNPC = {
      Net = {
        Receive = function(name, callback) receivers[name] = callback end,
        Send = function(name, _, ...) messages[name] = { ... } end
      },
      GetSpawnAreas = function() return zones end,
      GetSpawnArea = function(_, name) return zones[name] end,
      SetSpawnArea = function(_, name, first, last)
        local area = { name = name, startPoint = first, endPoint = last }
        zones[name] = area
        return area
      end,
      Util = { Notify = function() end }
    }
  }, { __index = _G })
  setfenv(assert(CompileFile('weapons/gmod_tool/stools/bgn_spawn_area.lua')), env)()

  local first, last = Vector(0, 0, 0), Vector(100, 100, 128)
  local save = receivers.sv_tool_bgn_spawn_area_save
  save(owner, '', {}, first, last, {})
  local created = zones['Zone 2']
  local loaded = messages.cl_tool_bgn_spawn_area_load
  check(created and loaded and loaded[1] == created and loaded[2] == true, 'create assigns a free name and confirms the save')
  check(tool.StartPoint == first and tool.EndPoint == last, 'creation keeps the selected corners')
  local sync = messages.cl_tool_bgn_spawn_area_sync_areas
  local listed = {}
  for _, area in ipairs(sync and sync[1] or {}) do
    listed[area.name] = true
  end
  check(listed['Zone 1'] and listed['Zone 2'], 'creation refreshes the saved list')

  save(owner, 'Zone 1', {}, first, last, {})
  check(zones['Zone 1'].name == nil and tool.AreaName == 'Zone 2', 'a name collision preserves both zones and the selection')
  receivers.sv_tool_bgn_spawn_area_clear(owner)
  check(tool.StartPoint == nil and tool.AreaName == nil and zones['Zone 2'] == created, 'clear selection keeps the saved area')
end)
