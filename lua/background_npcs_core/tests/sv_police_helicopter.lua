bgNPC.Test.Add('spawner.police_helicopter_lifecycle', function(check)
  local callbacks, tasks = {}, {}
  local now, blocked = 0, false
  local observer_pos = Vector(1200, 0, 10000)
  local observer = {Alive = function() return true end, GetPos = function() return observer_pos end}
  local npc = {bgn_npc_class = 'npc_apache_scp_sb', UpdateApacheRetreat = function() end}
  local submaterials = {}
  function npc:GetClass() return self.bgn_npc_class end
  function npc:GetMaterials()
    return {
      'models/combine_helicopter/combine_helicopter_new_bladeblur',
      'models/combine_helicopter/combine_helicopter01',
      'models/blackapache/veh_mi24_br',
      'models/blackapache/hunter',
      'models/blackapache/hunter3'
    }
  end
  function npc:SetSubMaterial(slot, material) submaterials[slot] = material end
  function npc:GetPos() return Vector() end
  function npc:SetPos(pos) self.pos = pos end
  function npc:IsNPC() return true end
  function npc:IsApacheCrashDescending() return self.crashing end
  function npc:Remove() self.removed = true end
  local actor = {data = {}}
  function actor:IsAlive() return true end
  function actor:InVehicle() return false end
  function actor:GetNPC() return npc end
  function actor:GetType() return 'police_helicopter' end
  function actor:Remove() self.removed = true end

  local api = {
    IsHiddenSpawnPosition = function() return true end,
    Actors = {GetAll = function() return {actor} end},
    Tasks = {Add = function(name, fn) tasks[name] = fn end, Remove = function() end}
  }
  local env = setmetatable({
    bgNPC = api,
    CurTime = function() return now end,
    hook = {Add = function(_, id, fn) callbacks[id] = fn end, Run = function() end},
    timer = {Create = function(id, _, _, fn) callbacks[id] = fn end},
    GetConVar = function() return {GetInt = function() return 0 end, GetBool = function() return false end} end,
    player = {GetAll = function() return {observer} end, GetHumans = function() return {observer} end},
    ents = {GetAll = function() return {npc} end},
    resource = {AddFile = function() end},
    util = {IsInWorld = function() return true end, TraceHull = function(data)
      check(data.start.z == 650, 'clearance uses the final spawn height')
      return {Hit = blocked}
    end}
  }, {__index = _G})
  for _, name in ipairs({'sv_police_helicopter_spawn_rules', 'sv_actor_remover'}) do
    setfenv(assert(CompileFile('background_npcs_core/spawner/' .. name .. '.lua')), env)()
  end

  local point = Vector()
  check(api.CanSpawnPoliceHelicopter(point), '1200 horizontal units are sufficient')
  observer_pos.x = 1199
  check(callbacks.BGN_CheckPoliceHelicopterSpawn(actor:GetType(), nil, nil, point), 'a moving player can invalidate a selected spot')
  observer_pos.x, blocked = 1200, true
  check(not api.CanSpawnPoliceHelicopter(point), 'the raised hull still needs clear space')

  callbacks.BGN_SetPoliceHelicopterUpperPosition(npc, actor:GetType(), {class = npc.bgn_npc_class})
  check(npc.BGNPoliceHelicopter and npc.pos.z == 500, 'the police Apache opts into entity-owned flight')
  callbacks.BGN_PoliceHelicopterLivery(actor)
  check(submaterials[3] == 'models/bgn/police_apache', 'the livery uses the main fuselage slot')
  submaterials[3] = nil
  check(next(submaterials) == nil, 'the livery leaves other Apache materials alone')

  local recycle = coroutine.wrap(tasks.bgn_actors_remover_process)
  recycle(coroutine.yield, coroutine.yield)
  recycle()
  recycle()
  check(not actor.removed, 'the population recycler leaves managed flight alone even when BGN is disabled')

  local cleanup = callbacks.BGN_RemoveOrphanBodies
  npc.crashing = true
  cleanup()
  now = 4
  cleanup()
  check(not npc.removed and npc.bgn_orphan_since == nil, 'an unregistered aircraft can finish descending')
  npc.crashing = false
  cleanup()
  now = 8
  cleanup()
  check(npc.removed, 'the orphan guard still removes an unmanaged body')
end)
