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
