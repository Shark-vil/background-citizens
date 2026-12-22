-- Engine-free world: shield, timeout, block and capability restoration.
local function World()
  local w = setmetatable({
    now = 100,
    said = {}
  }, {
    __index = _G
  })

  local actors, tick = {}, nil
  w.CurTime = function() return w.now end
  w.IsValid = function(ent) return istable(ent) and ent.valid == true end
  w.hook = {
    Add = function(event, _, fn)
      if event == 'PostEntityTakeDamage' then w.Damage = fn end
    end
  }

  w.timer = {
    Create = function(_, _, _, fn) tick = fn end
  }

  w.bgNPC = {
    Actors = {
      GetAll = function() return actors end,
      Get = function(ent) return ent and ent.actor end
    },
    Vision = {
      HasLineOfSight = function() return false, w.blocker end
    },
    Combat = {
      ResolveVehicleAttacker = function(ent) return ent end
    }
  }

  local function Actor(x, police, state)
    local a = {
      valid = true,
      pos = Vector(x, 0, 0),
      police = police,
      state = state,
      enemy = NULL
    }

    function a:GetPos()
      return self.pos
    end

    function a:IsAlive()
      return true
    end

    function a:HasTeam()
      return self.police
    end

    function a:HasState(list)
      return table.HasValue(list, self.state)
    end

    function a:GetEnemy()
      return self.enemy
    end

    local npc = {
      valid = true,
      actor = a,
      caps = CAP_USE_WEAPONS + CAP_AUTO_DOORS + CAP_OPEN_DOORS
    }

    function npc:IsNPC()
      return true
    end

    function npc:CapabilitiesGet()
      return self.caps
    end

    function npc:CapabilitiesRemove(mask)
      self.caps = bit.band(self.caps, bit.bnot(mask))
    end

    function npc:CapabilitiesAdd(mask)
      self.caps = bit.bor(self.caps, mask)
    end

    function a:GetNPC()
      return npc
    end

    function a:Voice(id)
      w.said[#w.said + 1] = id
    end

    actors[#actors + 1] = a
    return a
  end

  w.Actor = Actor
  w.Tick = function() tick() end
  setfenv(assert(CompileFile('background_npcs_core/core/sh_util.lua')), w)()
  setfenv(assert(CompileFile('background_npcs_core/systems/sv_negotiation.lua')), w)()
  return w
end

bgNPC.Test.Add('negotiation.shield_and_timeout', function(check)
  local w = World()
  local target = {
    valid = true,
    pos = Vector(500, 0, 0)
  }

  function target:GetPos()
    return self.pos
  end

  function target:IsPlayer()
    return true
  end

  function target:Alive()
    return true
  end

  local officer, hostage = w.Actor(0, true, 'defense'), w.Actor(400, false, 'fear')
  officer.enemy = target
  w.blocker = hostage:GetNPC()
  check(w.bgNPC.Negotiation.Hostage(officer, target) == hostage, 'a frightened actor in front of the target is a hostage')
  w.blocker = target
  hostage.pos = Vector(450, 60, 0)
  check(w.bgNPC.Negotiation.Hostage(officer, target) == nil, 'a frightened actor beside the target does not stop the officer')
  hostage.pos = Vector(600, 0, 0)
  check(w.bgNPC.Negotiation.Hostage(officer, target) == nil, 'a hostage behind the target does not stop the officer')
  w.blocker = hostage:GetNPC()
  hostage.pos = Vector(400, 0, 0)
  w.Tick()
  check(officer.hold_fire and w.said[1] == 'police_negotiate_offer', 'the officer holds fire and offers to talk')
  check(bit.band(officer:GetNPC():CapabilitiesGet(), CAP_USE_WEAPONS) == 0, 'negotiation removes actual weapon capabilities')
  w.now = 116
  w.Tick()
  check(w.said[2] == 'police_negotiate_warning', 'a last warning comes before the deadline')
  w.now = 121
  w.Tick()
  check(w.said[3] == 'police_negotiate_failed', 'the talks fail at the deadline')
  w.Tick()
  check(not officer.hold_fire, 'a failed negotiation releases the officers')
  check(officer:GetNPC():CapabilitiesGet() == CAP_USE_WEAPONS + CAP_AUTO_DOORS + CAP_OPEN_DOORS, 'ending negotiation restores weapons without changing door capabilities')
  w.now = 130
  w.Tick()
  check(not officer.hold_fire and #w.said == 3, 'a failed negotiation is not offered again before the block ends')
  w.now = 250
  w.Tick()
  check(officer.hold_fire, 'the block ends by itself')
end)

bgNPC.Test.Add('negotiation.player_death', function(check)
  local w = World()
  local officer, hostage = w.Actor(0, true, 'defense'), w.Actor(400, false, 'fear')
  local suspect = {
    valid = true,
    IsPlayer = function() return true end,
    Alive = function() return true end,
    GetPos = function() return Vector(500, 0, 0) end
  }
  officer.enemy, w.blocker = suspect, hostage:GetNPC()
  local victim = {
    valid = true, alive = true, hp = 0,
    IsPlayer = function() return true end,
    IsNPC = function() return false end,
    IsNextBot = function() return false end,
    Alive = function(self) return self.alive end,
    Health = function(self) return self.hp end
  }
  local damage = {GetAttacker = function() return suspect end, GetInflictor = function() return suspect end}
  w.Tick()
  w.Damage(victim, damage, true)
  w.Tick()
  check(officer.hold_fire and #w.said == 1, 'a surviving player at zero HP does not end negotiations')
  victim.alive, victim.hp = false, 100
  w.Damage(victim, damage, false)
  w.Tick()
  check(officer.hold_fire and #w.said == 1, 'a rejected hit did not kill the victim')
  w.Damage(victim, damage, true)
  w.Tick()
  w.Tick()
  check(not officer.hold_fire and w.said[2] == 'police_negotiate_failed', 'a kill ends negotiations regardless of residual HP')
end)
