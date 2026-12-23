-- Load the three integrations without changing live inventories, balances or hooks.
local function World(mode)
  local hooks = {}
  local env = setmetatable({
    engine = {ActiveGamemode = function() return mode end},
    hook = {Add = function(_, name, fn) hooks[name] = fn end},
    bgNPC = {Actors = {Get = function(ent) return ent.actor end}, Table = bgNPC.Table},
    IsValid = function(ent) return istable(ent) end,
    ents = {Create = function() end}
  }, {__index = _G})
  for _, name in ipairs({'sandbox', 'darkrp', 'n2money'}) do
    local chunk = assert(CompileFile('background_npcs_core/systems/steal_money/sv_' .. name .. '.lua'))
    setfenv(chunk, env)()
  end

  local thief = {bgn_is_stealer = true}
  function thief:GetNPC() return self end
  function thief:GetPos() return vector_origin end
  function thief:GetUp() return vector_up end
  function thief:GetForward() return Vector(1, 0, 0) end
  return hooks, thief, env
end

bgNPC.Test.Add('theft.unsupported_victims', function(check)
  local sandbox, thief = World('sandbox')
  local bot = {}
  function bot:IsPlayer() return false end
  function bot:GetActiveWeapon() return {} end
  function bot:GetNWString() return 'pending' end
  sandbox.BGN_Sandbox_StealMoney(thief, bot, true)
  sandbox.BGN_nMoney2_StealMoney(thief, bot, true)
  local darkrp = World('darkrp')
  darkrp.BGN_DarkRp_StealMoney(thief, bot, true)
  check(not thief.bgn_weaponStealData and not thief.bgn_nMoney2Steal and not thief.bgn_moneySteal, 'unsupported targets have nothing to transfer')
end)

bgNPC.Test.Add('theft.recovery', function(check)
  local hooks, thief, env = World('sandbox')
  local bot = {actor = {}}
  function bot:IsPlayer() return false end
  function bot:IsNPC() return false end
  function bot:IsNextBot() return true end
  function bot.actor:HasTeam(team) return self.team == team end

  local weapon = {}
  function weapon:SetPos() end
  function weapon:Spawn() self.clip = 18 end
  function weapon:SetClip1(value) self.clip = value end
  function weapon:SetClip2(value) self.secondary = value end
  thief.bgn_weaponStealData = {class = 'weapon_pistol', clip1 = 7, clip2 = 0}
  thief.bgn_nMoney2Steal = 10
  local recover = hooks.BGN_Sandbox_DropStealMoney
  recover(bot, thief)
  check(thief.bgn_weaponStealData, 'civilian hits do not release loot')
  bot.actor.team = 'police'
  recover(bot, thief)
  hooks.BGN_nMoney2_DropStealMoney(bot, thief)
  check(thief.bgn_weaponStealData and thief.bgn_nMoney2Steal == 10, 'failed creation must retain loot')
  env.ents.Create = function() return weapon end
  recover(bot, thief)
  check(not thief.bgn_weaponStealData and weapon.clip == 7 and weapon.secondary == 0, 'a police NextBot recovers the saved clips after spawn')
end)
