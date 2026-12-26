--[[
	"bgn_compile": packs the map's BGN nodes, seats, DV waypoints and spawn zones for the Workshop.
	Output: data/background_npcs/compile/bgn_compile_<map>.txt -> rename to .lua and put into lua/autorun/server.
	The script writes the files only if the server does not have them yet.
--]]
local Net = bgNPC.Net
if CLIENT then
  Net.Receive('bgn_compile_result', function(_, map, code, count)
    local out = 'background_npcs/compile/bgn_compile_' .. map .. '.txt'
    file.CreateDir('background_npcs/compile')
    file.Write(out, code)
    if file.Read(out, 'DATA') ~= code then
      bgNPC.Util.Notify(nil, 'Could not save map pack: garrysmod/data/' .. out, NOTIFY_ERROR)
      return
    end

    local text = bgNPC.Util.Lang({
      default = 'Saved %d file(s) to your computer:\ngarrysmod/data/%s\n\nRename .txt to .lua and put it in your addon\'s lua/autorun/server folder to publish a map pack.',
      russian = 'Сохранено файлов: %d. Результат на вашем компьютере:\ngarrysmod/data/%s\n\nПереименуйте .txt в .lua и поместите в lua/autorun/server своего аддона для публикации пакета карты.',
    })

    text = string.format(text, count, out)
    MsgN('[Background NPCs] ' .. text)
    Derma_Message(text, 'Background NPCs', 'OK')
  end, {
    admin = true
  })
end

bgNPC.Commands.Register('bgn_compile', {
  admin = true,
  help = 'Packs BGN nodes, seats, DV waypoints and spawn zones into a Lua file for the Workshop.',
  server = function(ply)
    local map = game.GetMap()
    local data = bgNPC.MapSave.Capture()
    local count = table.Count(data)

    local text
    local failed = count == 0
    if count == 0 then
      text = 'Nothing to compile. Save BGN nodes, seats, DV waypoints or spawn zones first.'
    else
      local code, err = bgNPC.MapSave.WorkshopScript(map, data)
      if not code then
        text = '[Background NPCs] Could not compile map pack: ' .. tostring(err)
        MsgN(text)
        if IsValid(ply) then bgNPC.Util.Notify(ply, text, NOTIFY_ERROR) end
        return
      end
      local out = 'background_npcs/compile/bgn_compile_' .. map .. '.txt'
      file.CreateDir('background_npcs/compile')
      file.Write(out, code)
      if file.Read(out, 'DATA') ~= code then
        failed = true
        text = 'Could not save map pack: garrysmod/data/' .. out
      else
        text = 'Compiled ' .. count .. ' file(s) to garrysmod/data/' .. out .. ' - rename to .lua and put into lua/autorun/server'
        if IsValid(ply) then Net.Send('bgn_compile_result', ply, map, code, count) end
      end
    end

    text = '[Background NPCs] ' .. text
    MsgN(text)
    if IsValid(ply) then ply:ChatPrint(text) end
    if failed and IsValid(ply) then bgNPC.Util.Notify(ply, text, NOTIFY_ERROR) end
  end,
})
