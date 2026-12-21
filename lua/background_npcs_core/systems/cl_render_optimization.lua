--
local is_active = GetConVar('bgn_cl_field_view_optimization'):GetBool()
local min_range = GetConVar('bgn_cl_field_view_optimization_range'):GetFloat() ^ 2

local function ReleaseWeapon(npc, actor)
  local weapon = npc.bgn_hidden_weapon
  -- The engine owns visibility once it holsters the weapon or moves it to another owner.
  if IsValid(weapon) and (not IsValid(weapon:GetOwner()) or npc:GetActiveWeapon() == weapon) then
    weapon:SetNoDraw(actor and actor.carry_visual == 'newspaper' or false)
  end
  npc.bgn_hidden_weapon = nil
end

cvars.AddChangeCallback('bgn_cl_field_view_optimization', function(convar_name, value_old, value_new)
  local new_value = tobool(value_new)
  if is_active == new_value then return end
  is_active = new_value
  if not is_active then
    local entities = bgNPC.Actors.GetAllNPCs()
    for i = 1, #entities do
      local npc = entities[i]
      if IsValid(npc) and npc:Health() > 0 and npc.bgn_render_optimization then
        -- Knockdown still owns the hidden body.
        if not npc:GetNW2Bool('bgn_knocked_down', false) then
          npc:SetNoDraw(false)
          ReleaseWeapon(npc, bgNPC.Actors.Get(npc))
        end

        npc.bgn_render_optimization = false
        npc.bgn_hidden_weapon = nil
      end
    end
  end
end, 'ro_bgn_cl_field_view_optimization')

cvars.AddChangeCallback('bgn_cl_field_view_optimization_range', function(_, _, value_new)
  local new_value = tonumber(value_new) ^ 2
  if min_range == new_value then return end
  min_range = new_value
end, 'ro_bgn_cl_field_view_optimization_range')

bgNPC.Tasks.Add('bgn_client_render_optimization', function(yield, wait, budget)
  while true do
    if not is_active then
      wait(1)
      continue
    end

    local ply = LocalPlayer()
    local inspector = bgNPC.DebugInspector
    -- Vehicle cameras can face away from the aim vector used for culling.
    local watching = ply:InVehicle() or (inspector and inspector.IsWatching and inspector.IsWatching())
    local actors = bgNPC.Actors.GetAll()
    for i = 1, #actors do
      local actor = actors[i]
      if actor and actor:IsAlive() then
        local npc = actor:GetNPC()
        if not bgNPC.Animator.IsPlaying(npc) then
          local pos = npc:GetPos()
          local past_set_no_draw = npc.bgn_render_optimization or false
          -- After boarding, the actor body IS the visible DV occupant.
          local knocked_down = npc:GetNW2Bool('bgn_knocked_down', false)
          if knocked_down or (not actor:InVehicle() and not watching and ply:GetPos():DistToSqr(pos) > min_range and not bgNPC.Util.IsInView(ply, pos)) then
            if not npc:GetNoDraw() then
              npc:SetNoDraw(true)
              npc.bgn_render_optimization = true
            end

            -- A weapon can arrive after its owner or change while the body is culled.
            if npc.bgn_render_optimization and not knocked_down then
              local weapon = npc.GetActiveWeapon and npc:GetActiveWeapon()
              if weapon ~= npc.bgn_hidden_weapon then ReleaseWeapon(npc, actor) end
              if IsValid(weapon) and not weapon:GetNoDraw() then
                weapon:SetNoDraw(true)
                npc.bgn_hidden_weapon = weapon
              end
            end
          elseif past_set_no_draw then
            -- No GetNoDraw check: a server update may have cleared the NPC's flag already,
            -- the weapon would then stay hidden in its hands for good.
            npc:SetNoDraw(false)
            npc.bgn_render_optimization = false
            ReleaseWeapon(npc, actor)
          end

          budget()
        end
      end
    end

    yield()
  end
end)
