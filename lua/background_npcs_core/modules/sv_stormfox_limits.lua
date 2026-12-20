local enabled = GetConVar('bgn_module_stormfox2')
-- Remove the old periodic scan on script reload. Recycle only while still over the limit.
timer.Remove('BGN_Stormfox_Humans_Limits')

local function WeatherLimit(npc_type)
  if not enabled:GetBool() or not StormFox2 then return end
  local weather, time = StormFox2.Weather, StormFox2.Time
  if (weather and weather.IsRaining and weather.IsRaining()) or (time and time.IsNight and time.IsNight()) then
    return math.Round(bgNPC.Config.GetTypeLimit(npc_type) / 2)
  end
end

function bgNPC.Config.GetPopulationLimit(npc_type)
  return WeatherLimit(npc_type) or bgNPC.Config.GetTypeLimit(npc_type)
end

hook.Add('BGN_OnValidSpawnActor', 'BGN_Stormfox_TimeLimit', function(npc_type)
  local limit = WeatherLimit(npc_type)
  if limit and bgNPC.Actors.Count(npc_type) >= limit then return true end
end)
