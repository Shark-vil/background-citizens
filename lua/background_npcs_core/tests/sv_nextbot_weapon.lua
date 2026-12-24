bgNPC.Test.Add('nextbot.weapon_drop_outside_physics_callback', function(check)
  local finishDrop
  local env = setmetatable({
    ENT = {},
    CLIENT = false,
    AddCSLuaFile = function() end,
    IsValid = function(ent) return ent and ent.valid end,
    hook = {
      Add = function() end
    },
    timer = {
      Simple = function(_, callback) finishDrop = callback end
    }
  }, {
    __index = _G
  })
  setfenv(assert(CompileFile('entities/bgn_nextbot.lua')), env)()

  local hand = {Pos = Vector(1, 2, 3), Ang = Angle(4, 5, 6)}
  for _, removed in ipairs({false, true}) do
    finishDrop = nil
    local physicsCalls = 0
    local weapon = {
      valid = true,
      bgn_nextbot_weapon = true,
      SetParent = function(self, parent) self.parent = parent end,
      RemoveEffects = function() end,
      SetOwner = function(self, owner) self.owner = owner end,
      SetPos = function(self, pos) self.pos = pos end,
      SetAngles = function() end,
      PhysicsInit = function() physicsCalls = physicsCalls + 1 end,
      SetMoveType = function() end,
      SetSolid = function() end,
      SetCollisionGroup = function() end,
      GetPhysicsObject = function() return NULL end
    }
    local bot = setmetatable({
      weapon = weapon,
      BGN_Hand = function() return hand end,
      SetNW2Entity = function() end
    }, {
      __index = env.ENT
    })
    weapon.parent, weapon.owner = bot, bot

    bot:BGN_DropWeapon()
    check(physicsCalls == 0, 'weapon physics must stay untouched during the drop request')
    check(bot.weapon == nil and weapon.parent == NULL and weapon.owner == NULL and weapon.pos == hand.Pos,
      'detach at the hand before the bot is removed')
    check(weapon.bgn_nextbot_weapon, 'keep the pickup guard until the drop finishes')
    bot:OnRemove()
    weapon.valid = not removed
    assert(finishDrop, 'weapon physics must be deferred')()
    check(physicsCalls == (removed and 0 or 1), 'initialize physics only if the dropped weapon still exists')
    if not removed then check(not weapon.bgn_nextbot_weapon, 'the world weapon can be picked up') end
  end
end)
