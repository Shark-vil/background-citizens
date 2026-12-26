-- The core choice lives in data/background_npcs/loader.txt ('core' or 'legacy'), set by the "bgn_loader" command
-- (autocomplete) and applied on map load. bgn_loader_active only tells clients what the server loaded.
local LOADER_FILE = 'background_npcs/loader.txt'
local active = CreateConVar('bgn_loader_active', 'core', FCVAR_REPLICATED, 'Core loaded by the server (set automatically)')
if SERVER then
  file.CreateDir('background_npcs')
  active:SetString(string.Trim(file.Read(LOADER_FILE, 'DATA') or '') == 'legacy' and 'legacy' or 'core')
end

BGN_LOADER = active:GetString() == 'legacy' and 'legacy' or 'core'
local function autocomplete(cmd, args)
  local typed = string.lower(string.Trim(args))
  local list = {}
  for _, name in ipairs({'core', 'legacy'}) do
    if string.StartWith(name, typed) then list[#list + 1] = cmd .. ' ' .. name end
  end
  return list
end

if SERVER then
  util.AddNetworkString('bgn_loader_set')
  util.AddNetworkString('bgn_loader_switch')
  util.AddNetworkString('bgn_loader_failed')
  local restarting = false

  -- Both chat shortcuts use the same validation and storage as bgn_loader.
  -- A normal console selection still waits for the next manual map load.
  local function set_loader(ply, value, restart)
    if restarting then return end
    if IsValid(ply) and not ply:IsSuperAdmin() then return end
    value = string.lower(value or '')
    if value == 'core' or value == 'legacy' then
      file.Write(LOADER_FILE, value)
      if file.Read(LOADER_FILE, 'DATA') ~= value then
        ErrorNoHalt('[Background NPCs] Could not save ' .. LOADER_FILE .. '\n')
        if IsValid(ply) then
          net.Start('bgn_loader_failed')
          net.Send(ply)
        end
        return
      end
      if restart then
        restarting = true
        RunConsoleCommand('changelevel', game.GetMap())
      else
        MsgN('[Background NPCs] Loader set to "' .. value .. '". Restart the map to apply.')
      end
    else
      MsgN('[Background NPCs] Loader: ' .. BGN_LOADER .. '. Usage: bgn_loader core|legacy')
    end
  end

  -- Only the active core's shortcut is consumed. Legacy returns immediately.
  hook.Add('PlayerSay', 'BGN_LoaderChat', function(ply, text)
    local command = string.lower(string.Trim(text))
    if BGN_LOADER == 'legacy' then
      if command ~= '!bgnv2' and command ~= '/bgnv2' then return end
      set_loader(ply, 'core', true)
    else
      if command ~= '!bgnclassic' and command ~= '/bgnclassic' then return end
      if ply:IsSuperAdmin() then
        net.Start('bgn_loader_switch')
        net.Send(ply)
      end
    end
    return ''
  end)

  -- Recheck permission on confirmation. The client supplies neither a map nor a target.
  net.Receive('bgn_loader_switch', function(_, ply)
    if BGN_LOADER == 'core' and IsValid(ply) then set_loader(ply, 'legacy', true) end
  end)

  concommand.Add('bgn_loader', function(ply, _, args) set_loader(ply, args[1]) end, autocomplete)
  net.Receive('bgn_loader_set', function(_, ply) set_loader(ply, net.ReadString()) end)
else
  -- Defined on the client for autocomplete; forwards to the server.
  concommand.Add('bgn_loader', function(_, _, args)
    net.Start('bgn_loader_set')
    net.WriteString(args[1] or '')
    net.SendToServer()
  end, autocomplete)
end

local init = 'background_npcs_' .. BGN_LOADER .. '/sh_init.lua'
if SERVER then AddCSLuaFile(init) end
include(init)

if CLIENT then
  local function Phrase(key)
    return bgNPC.Phrases and bgNPC.Phrases[key] or language.GetPhrase(key)
  end

  net.Receive('bgn_loader_failed', function()
    chat.AddText(Color(255, 100, 90), 'Background NPCs: ', Phrase('bgn.loader.failed'))
  end)

  -- Core calls this after its version check. Legacy has no version checker.
  function bgNPC.ShowLoaderTip()
    local ply = LocalPlayer()
    if not IsValid(ply) or not ply:IsSuperAdmin() then return end
    local legacy = BGN_LOADER == 'legacy'
    local tip = Phrase(legacy and 'bgn.loader.core_tip' or 'bgn.classic.tip')
    local before, after = tip:match('^(.*)%%s(.*)$')
    local orange = Color(255, 196, 0)
    chat.AddText(Color(255, 0, 0), '[ADMIN] ', Color(85, 180, 243), 'Background NPCs: ',
      orange, before or tip, Color(255, 235, 59), legacy and '!bgnv2' or '!bgnclassic', orange, after or '')
  end

  if BGN_LOADER == 'legacy' then
    hook.Add('InitPostEntity', 'BGN_LoaderTip', function()
      timer.Simple(2, bgNPC.ShowLoaderTip)
    end)
  end
end
