bgNPC.Test.Add('nextbot.runover_audio_follows_ragdoll_contact', function(check)
  local emitted, hooks = {}, {}
  local expire
  local env = setmetatable({
    ENT = {},
    CLIENT = false,
    AddCSLuaFile = function() end,
    IsValid = function(ent) return ent and ent.valid end,
    bgNPC = {
      Actor = {Helpers = bgNPC.Actor.Helpers},
      Combat = {IsTrafficHit = function(_, damage) return damage.runover end}
    },
    hook = {
      Add = function(name, _, callback) hooks[name] = callback end,
      Run = function() end
    },
    sound = {
      Play = function(clip, pos) emitted[#emitted + 1] = {clip = clip, pos = pos} end
    },
    timer = {
      Simple = function(_, callback) expire = callback end
    }
  }, {__index = _G})
  local function LoadBot()
    setfenv(assert(CompileFile('entities/bgn_nextbot.lua')), env)()
  end

  LoadBot()
  local body = {
    valid = true,
    AddCallback = function(self, _, callback)
      self.contact = callback
      return 1
    end,
    RemoveCallback = function(self) self.contact = nil end
  }
  local bot = setmetatable({
    valid = true,
    GetModel = function() return 'models/humans/group01/female_01.mdl' end,
    WorldSpaceCenter = function() return Vector(0, 0, 50) end,
    BGN_DropWeapon = function() end,
    SetRunoverDeath = function(self, value) self.runover = value end,
    GetRunoverDeath = function(self) return self.runover end,
    BecomeRagdoll = function() return body end
  }, {__index = env.ENT})
  local damage = {
    GetAttacker = function() end,
    GetInflictor = function() end
  }

  bot:OnKilled(damage)
  check(#emitted == 0 and not body.contact and not bot.runover, 'other deaths use the ordinary ragdoll audio')
  damage.runover = true
  bot:OnKilled(damage)
  check(#emitted == 1 and emitted[1].clip:find('vo/npc/female01/pain', 1, true), 'use the female HL2 voice during death')
  check(bot.runover and body.contact, 'mark the owner and listen on its server ragdoll')

  local collision = {
    HitEntity = body,
    HitPos = Vector(1, 2, 3),
    HitNormal = Vector(0, 0, -1),
    TheirOldVelocity = Vector(),
    OurOldVelocity = Vector(0, 0, -100)
  }
  body.contact(body, collision)
  collision.HitEntity = {}
  collision.OurOldVelocity = Vector(120, 0, -10)
  body.contact(body, collision)
  check(#emitted == 1, 'ignore self-contact and glancing contact')
  collision.OurOldVelocity = Vector(0, 0, -100)
  body.contact(body, collision)
  check(#emitted == 2 and emitted[2].pos == collision.HitPos and not body.contact,
    'play the first body impact at the point of contact and detach')

  env.CLIENT = true
  LoadBot()
  bot.runover = false
  hooks.CreateClientsideRagdoll(bot, body)
  check(not body.contact, 'leave other client ragdolls alone')
  bot.runover = true
  hooks.CreateClientsideRagdoll(bot, body)
  check(body.contact, 'listen on the client ragdoll when the owner was run over')
  expire()
  check(not body.contact and #emitted == 2, 'stop listening when the fall window ends')
end)
