bgNPC.Test.Add('loader.chat_switch', function(check)
  local function Load(mode)
    local state = {saved = mode, receivers = {}, restarts = 0}
    local env = setmetatable({
      SERVER = true, CLIENT = false,
      CreateConVar = function()
        return {SetString = function() end, GetString = function() return mode end}
      end,
      AddCSLuaFile = function() end,
      include = function() end,
      MsgN = function() end,
      ErrorNoHalt = function() state.failed = true end,
      IsValid = function(ply) return ply ~= nil end,
      file = {
        CreateDir = function() end,
        Read = function() return state.saved end,
        Write = function(_, value) if not state.readonly then state.saved = value end end,
      },
      util = {AddNetworkString = function() end},
      hook = {Add = function(_, _, callback) state.say = callback end},
      concommand = {Add = function(_, callback) state.console = callback end},
      net = {
        Receive = function(name, callback) state.receivers[name] = callback end,
        Start = function(name) state.message = name end,
        Send = function(ply) state.recipient = ply end,
      },
      RunConsoleCommand = function(command, map)
        check(command == 'changelevel' and map == game.GetMap(), 'only reload the current map')
        state.restarts = state.restarts + 1
      end,
    }, {__index = _G})
    local script = assert(CompileFile('autorun/!background_npcs.lua'))
    setfenv(script, env)()
    return state
  end

  local ply = {allowed = true, IsSuperAdmin = function(self) return self.allowed end}
  local core = Load('core')
  check(core.say(ply, '!bgn_classic') == nil, 'keep the preset alias separate')
  check(core.say(ply, '!bgnclassic') == '' and core.message == 'bgn_loader_switch' and core.recipient == ply,
    'only the caller sees the prompt')
  check(core.saved == 'core' and core.restarts == 0, 'opening the dialog has no effects')
  local confirm = core.receivers.bgn_loader_switch
  ply.allowed = false
  confirm(0, ply)
  check(core.saved == 'core' and core.restarts == 0, 'recheck rights after showing the prompt')
  ply.allowed = true
  core.readonly = true
  confirm(0, ply)
  check(core.failed and core.restarts == 0, 'failed storage must not restart the map')
  core.readonly = false
  confirm(0, ply)
  confirm(0, ply)
  check(core.saved == 'legacy' and core.restarts == 1, 'confirm once')

  local legacy = Load('legacy')
  ply.allowed = false
  legacy.say(ply, '!bgnv2')
  check(legacy.saved == 'legacy' and legacy.restarts == 0, 'reject unauthorized return')
  ply.allowed = true
  legacy.say(ply, '!bgnv2')
  check(legacy.saved == 'core' and legacy.restarts == 1 and not legacy.message, 'return directly')

  local manual = Load('core')
  manual.console(nil, 'bgn_loader', {'legacy'})
  check(manual.saved == 'legacy' and manual.restarts == 0, 'plain loader still waits for a map change')
end)
