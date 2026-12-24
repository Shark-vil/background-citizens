bgNPC.cfg.arrest = {}
-- TEXT --
local translations = {
  ['default'] = {
    ['order_text'] = 'Put your head down!',
    ['warning_text'] = 'Stay in this position, don\'t move!',
    ['arrest_notify'] = 'Arrest after %time% sec.'
  },
  ['russian'] = {
    ['order_text'] = 'Опусти свою голову!',
    ['warning_text'] = 'Оставайтесь в этом положении, и не двигайтесь!',
    ['arrest_notify'] = 'Задержание через %time% сек.'
  }
}

local text = bgNPC.Util.Lang(translations)

-- Resolve stock orders for the recipient while keeping custom server text intact.
function bgNPC.cfg.arrest.GetText(ply, key)
  local configured = bgNPC.cfg.arrest[key]
  if configured ~= text[key] then return configured end
  return bgNPC.Util.Lang(translations, ply)[key]
end

bgNPC.cfg.arrest['order_text'] = text['order_text']
bgNPC.cfg.arrest['warning_text'] = text['warning_text']
bgNPC.cfg.arrest['arrest_notify'] = text['arrest_notify']
-- SOUND --
bgNPC.cfg.arrest['order_sound'] = 'npc/metropolice/vo/getdown.wav'
bgNPC.cfg.arrest['warning_sound'] = 'npc/metropolice/vo/dontmove.wav'
