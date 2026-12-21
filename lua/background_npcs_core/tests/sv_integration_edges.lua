bgNPC.Test.Add('integrations.ulx_wanted_lifetime', function(check)
  local queued, pending, entry, level
  local wanted = {
    GetWanted = function() return entry end,
    AddWanted = function() end,
    RemoveWanted = function() entry = nil end,
    HasWanted = function() return entry ~= nil end
  }
  local command = {addParam = function() end, defaultAccess = function() end, help = function() end}
  local env = setmetatable({
    bgNPC = {Modules = {Get = function() return wanted end}},
    ulx = {command = function() return command end, fancyLogAdmin = function() end},
    ULib = {cmds = {}, queueFunctionCall = function(fn, ...) queued = {fn, ...} end},
    timer = {Simple = function(_, fn) pending = fn end},
    IsValid = istable
  }, {__index = _G})
  setfenv(assert(CompileFile('ulx/modules/sh/bgn_wanted_mode.lua')), env)()
  local function run(value)
    env.ulx.bgnsetwantedlevel({}, {}, value)
    queued[1](queued[2], queued[3])
  end
  run('3')
  check(not pending, 'ignored players have no wanted entry')
  entry = {SetLevel = function(_, n) level = n end}
  run('2')
  local stale = pending
  run('0')
  check(not entry, 'string zero clears wanted')
  entry = {SetLevel = function(_, n) level = n end}
  stale()
  check(not level, 'new wanted entry survives an old timer')
  run('2')
  pending()
  check(level == 2, 'active entry receives the numeric level')
end)

bgNPC.Test.Add('integrations.optional_hooks', function(check)
  local hooks = {}
  local env = setmetatable({
    hook = {Add = function(event, _, fn) hooks[event] = fn end},
    bgNPC = {Util = {GetHook = function() error('disabled DV queried its hook') end}},
    DecentVehicleDestination = {},
    HPZ_PoliceSystem = false,
    GetConVar = function(name) return {GetBool = function() return name ~= 'bgn_enable_dv_support' end} end
  }, {__index = _G})
  for _, name in ipairs({'dv/sv_fix_autoload_routes', 'sv_police_system', 'sv_followers_mod'}) do
    setfenv(assert(CompileFile('background_npcs_core/modules/' .. name .. '.lua')), env)()
  end
  hooks.InitPostEntity()
  local loads = 0
  env.bgNPC.Util.GetHook = function() return function() loads = loads + 1 end end
  env.timer = {Simple = function(_, fn) fn() end}
  env.GetConVar = function() return {GetBool = function() return true end} end
  env.DecentVehicleDestination.Waypoints = {{}}
  hooks.BGN_PostLoadRoutes()
  check(loads == 0, 'a loaded DV graph keeps its existing taxi stations')
  env.DecentVehicleDestination.Waypoints = {}
  hooks.PostCleanupMap()
  check(loads == 1, 'cleanup restores empty DV routes')
  check(hooks.BGN_PlayerArrest({}, {}) == nil, 'missing police API keeps default arrest')
  local actor = {IsAlive = function() return true end, GetNPC = function() return NULL end}
  hooks.BGN_PlayerArrestStop(actor, nil, {})
  local flags, mode = {}, 'darkrp'
  env.HPZ_PoliceSystem = {CreateArrestEntity = function() error('player sent to NPC handler') end, DownArrestEntity = function() end}
  env.IsValid = istable
  env.GetConVar = function(name) return {GetBool = function() return name == 'bgn_enable_police_system_support' end} end
  env.engine = {ActiveGamemode = function() return mode end}
  env.bgNPC.Util.GetHook = function() return function() flags.surrender2 = flags.surrender and flags.surrenderNPC end end
  local ply = {
    IsPlayer = function() return true end, Alive = function() return true end, GetPos = function() return Vector() end,
    SetNWBool = function(_, k, v) flags[k] = v end, GetNWBool = function(_, k) return flags[k] end
  }
  actor.GetStateData = function() return {} end
  check(not hooks.BGN_PlayerArrest(ply, actor) and not flags.surrender, 'DarkRP retains the player')
  mode = 'sandbox'
  check(hooks.BGN_PlayerArrest(ply, actor) and flags.surrender2, 'player follows NPC-initiated surrender')
  check(hooks.BGN_PreSetWalkPos(actor) == nil, 'missing body has no follower movement')
end)

bgNPC.Test.Add('integrations.dv_absent', function(check)
  local env = setmetatable({
    DecentVehicleDestination = false, AddCSLuaFile = function() end,
    ENT = {}
  }, {__index = _G})
  env.include = function(path)
    check(path == 'shared.lua', 'no optional DV include')
    setfenv(assert(CompileFile('entities/npc_decentvehicle_passenger/' .. path)), env)()
  end
  setfenv(assert(CompileFile('entities/npc_dvbgn_police.lua')), env)()
  check(env.ENT.Base == 'base_anim' and env.ENT.Type == 'anim', 'police registration without DV')
  env.ENT = {}
  setfenv(assert(CompileFile('entities/npc_decentvehicle_passenger/init.lua')), env)()
  check(env.ENT.Base == 'base_entity' and env.ENT.Type == 'anim', 'passenger registration without DV')
end)

bgNPC.Test.Add('integrations.signal_poles', function(check)
  local map = 'gm_flatgrass'
  local registered, resources = nil, 0
  local signal = {
    GetClass = function() return 'ent_dv_traffic_light' end,
    GetPos = function() return Vector(0, 0, 19) end
  }
  local env = setmetatable({
    game = {GetMap = function() return map end},
    resource = {AddFile = function() resources = resources + 1 end},
    hook = {Add = function(_, _, callback) registered = callback end},
    GetConVar = function() return {GetBool = function() return true end} end,
    util = {IsValidModel = function() return true end},
    IsValid = istable,
    ents = {Create = function() error('unexpected pole for a custom DV layout') end},
    DecentVehicleDestination = {Waypoints = {[3] = {TrafficLight = signal}}}
  }, {__index = _G})
  local loadModule = assert(CompileFile('background_npcs_core/modules/dv/sv_signal_poles.lua'))
  setfenv(loadModule, env)
  loadModule()
  check(not registered and resources == 0, 'unlisted maps leave DV alone')

  map = 'gm_bigcity_improved'
  loadModule()
  check(registered and resources > 0, 'configured maps register the mount hook and model')
  registered()
end)
