from lupa.luajit21 import LuaRuntime

src = open('lua/background_npcs_core/systems/arrest/sv_surrender.lua', encoding='utf-8-sig').read()
# GLua 'continue' is not plain LuaJIT syntax; single-player loop makes break equivalent here.
src = src.replace('continue', 'break').replace('GetWalkSpeed() ^ 2', '(GetWalkSpeed()*GetWalkSpeed())')

lua = LuaRuntime(unpack_returned_tuples=True)
lua.execute('''
local stubs = {}
function hook.Add(name, id, fn) stubs[name] = stubs[name] or {}; stubs[name][id] = fn end
function timer.Create(id, _, _, fn) if id == 'BGN_Surrender' then _G.tick = fn end end
function CurTime() return 100 end

local offered = {}
local police = {
  IsAlive = function() return true end,
  HasEnemy = function(self, t) return self.hunts[t] end,
  InVehicle = function() return false end,
  ExitVehicle = function() end,
  RemoveEnemy = function(self, t) self.hunts[t] = nil end,
  AddTarget = function(self, t) self.targets[#self.targets+1] = t end,
  SetState = function(self, s) self.state = s end,
  Voice = function(self, line) offered[#offered+1] = line end,
}
police.hunts, police.targets = {}, {}

local ply = { Alive = true, WalkSpeed = 200, Speed = 0, Pitch = 0 }
function ply:Alive() return self.Alive end
function ply:GetWalkSpeed() return self.WalkSpeed end
function ply:GetVelocity() return {Length2DSqr = function(self) return self.Speed end} end
function ply:EyeAngles() return {x = self.Pitch} end

local arrest = {
  CanArrest = function() return false end,
  RemoveTarget = function() end,
  AddTarget = function(self, t, p) self.target = t end,
  GetTarget = function(self, t) return {surrender = nil} end,
}
bgNPC = {
  Modules = {Get = function(name)
    if name == 'player_arrest' then return arrest end
    return {GetWanted = function() return nil end}
  end},
  Actors = {GetByTeam = function(team) return team == 'police' and {police} or {} end, Get = function() return nil end},
  Combat = {ResolveVehicleAttacker = function(a) return a end},
  Util = {Chance = function() return false end},
}
player = {GetAll = function() return {ply} end}
local values = {bgn_arrest_mode = 1, bgn_arrest_surrender_retry = 1, bgn_arrest_surrender_delay = 10, bgn_arrest_time_limit = 20}
function GetConVar(name)
  return {GetString = function() return '' end, GetBool = function() return (values[name] or 0) ~= 0 end, GetFloat = function() return values[name] or 0 end}
end

''' + src + '''

local results = {}
function scenario(pitch, speed, retry)
  ply.Pitch, ply.Speed = pitch, speed
  values.bgn_arrest_surrender_retry = retry and 1 or 0
  local before = #offered
  tick()
  return #offered > before
end

results.not_looking = not scenario(0, 0, true)
results.running_down = not scenario(60, 300*300, true)
results.retry_off = not scenario(60, 0, false)
results.looking_down = scenario(60, 150*150, true)
return results
''')
print(lua.eval('results'))
