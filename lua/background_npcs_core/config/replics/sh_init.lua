bgNPC.cfg.replics = {}
local function GetFilePath(name)
  return 'background_npcs_core/config/replics/language/sh_' .. name .. '.lua'
end

local overrides = 'background_npcs_core/config/replics/language/subtitles.lua'
local function LoadOverrides(language)
  if not file.Exists(overrides, 'LUA') then return end
  for folder, lines in pairs(include(overrides)[language] or {}) do
    local original = bgNPC.cfg.replics[folder]
    if original then
      for index, text in pairs(lines) do
        if original[index] then original[index] = text end
      end
    end
  end
end

-- The server's "bgn_module_replics_language" forces one language, otherwise the player's "bgn_cl_voice_language";
-- "auto" follows the game language (not the menu's); unknown languages fall back to English
local function GetLanguagePath()
  local name = GetConVar('bgn_module_replics_language'):GetString()
  if name == 'auto' then name = GetConVar('bgn_cl_voice_language'):GetString() end
  if name == 'auto' then name = select(2, bgNPC.Util.LanguageCode(GetConVar('gmod_language'):GetString())) end
  local path = GetFilePath(name)
  return file.Exists(path, 'LUA') and path or GetFilePath('english')
end

if SERVER then
  AddCSLuaFile(GetFilePath('english'))
  AddCSLuaFile(GetFilePath('russian'))
  if file.Exists(overrides, 'LUA') then AddCSLuaFile(overrides) end
end

include(GetFilePath('english'))
LoadOverrides('english')
bgNPC.cfg.replics_language = 'english'
-- Only clients translate: the server keeps the English table, it picks phrase indexes from it.
if CLIENT then
  CreateClientConVar('bgn_cl_voice_language', 'auto', true, false, 'Language of the NPC phrases and voices: auto (the game language), english, russian.')
  local resolved = CreateClientConVar('bgn_cl_replics_language', 'english', false, true)
  local function Load()
    local path = GetLanguagePath()
    bgNPC.cfg.replics_language = path:match('sh_(%a+)%.lua$') -- voice clips folder (actor/cl_actor_voice.lua)
    resolved:SetString(bgNPC.cfg.replics_language)
    include(path)
    LoadOverrides(bgNPC.cfg.replics_language)
  end

  hook.Add('BGN_PostGamemodeLoaded', 'BGN_LoadConfig_Replics_SH_Init', Load)
  cvars.AddChangeCallback('bgn_module_replics_language', Load, 'BGN_Replics')
  cvars.AddChangeCallback('gmod_language', Load, 'BGN_Replics')
  cvars.AddChangeCallback('bgn_cl_voice_language', Load, 'BGN_Replics')
end
