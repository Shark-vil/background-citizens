local CATEGORY_NAME = 'Background NPCs'
function ulx.bgnsetwantedlevel(calling_ply, target_ply, wanted_level)
  wanted_level = tonumber(wanted_level)
  if not wanted_level or wanted_level < 0 or wanted_level % 1 ~= 0 then return end
  if wanted_level == 0 then
    ulx.fancyLogAdmin(calling_ply, '#A remove wanted level for #T', target_ply)
    ULib.queueFunctionCall(function(target)
      local ASSET = bgNPC.Modules.Get('wanted')
      if ASSET:HasWanted(target) then ASSET:RemoveWanted(target) end
    end, target_ply)
  else
    ulx.fancyLogAdmin(calling_ply, '#A set wanted level for #T (#s)', target_ply, wanted_level)
    ULib.queueFunctionCall(function(target, wanted_level)
      if not IsValid(target) then return end
      local wanted = bgNPC.Modules.Get('wanted')
      -- AddWanted can decline an ignored or arrested player.
      local current = wanted:GetWanted(target)
      local entry = current or wanted:AddWanted(target)
      if not entry then return end
      timer.Simple(current and 0 or 1, function()
        if IsValid(target) and wanted:GetWanted(target) == entry then entry:SetLevel(wanted_level) end
      end)
    end, target_ply, wanted_level)
  end
end

local set_wanted_level = ulx.command(CATEGORY_NAME, 'ulx bgnsetwantedlevel', ulx.bgnsetwantedlevel, '!bgnsetwantedlevel')
set_wanted_level:addParam{
  type = ULib.cmds.PlayerArg
}

set_wanted_level:addParam{
  type = ULib.cmds.StringArg,
  hint = 'wanted level',
  ULib.cmds.optional,
  ULib.cmds.takeRestOfLine,
  completes = {0, 1, 2, 3, 4, 5}
}

set_wanted_level:defaultAccess(ULib.ACCESS_ADMIN)
set_wanted_level:help('Set wanted level for target.')
