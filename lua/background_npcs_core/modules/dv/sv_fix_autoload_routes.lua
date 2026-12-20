local function init_dv_waypoints()
  if not DecentVehicleDestination or not GetConVar('bgn_enable_dv_support'):GetBool() then return end
  local hook_function = bgNPC.Util.GetHook('InitPostEntity', 'Decent Vehicle: Load waypoints')
  if hook_function then
    if not GetConVar('decentvehicle_autoload'):GetBool() then RunConsoleCommand('decentvehicle_autoload', '1') end
    timer.Simple(0, function() hook_function() end)
  else
    MsgN('[Background NPCs] Failed to call the function of loading the waypoints of DV')
  end
end

hook.Add('PostCleanupMap', 'BGN_DV_FixRoutesAutoLoadPostCleanupMap', init_dv_waypoints)
hook.Add('InitPostEntity', 'BGN_DV_RoutesAutoLoadAfterInitEntities', init_dv_waypoints)
hook.Add('BGN_PostLoadRoutes', 'BGN_DV_RoutesAutoLoadAfterInitEntities', init_dv_waypoints)
