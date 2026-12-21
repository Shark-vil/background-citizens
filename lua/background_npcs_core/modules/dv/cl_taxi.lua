local panel
local ink = Color(14, 22, 32, 247)
local slate = Color(41, 54, 69)
local muted = Color(186, 205, 217)
local gold = Color(255, 202, 71)
local mint = Color(84, 242, 217)
local function Text(key)
  return language.GetPhrase('bgn.taxi.' .. key)
end

surface.CreateFont('BGN_TaxiTitle', {font = 'Roboto', size = 27, weight = 800})
surface.CreateFont('BGN_TaxiLabel', {font = 'Roboto', size = 17, weight = 600})

local function Button(parent, label, x, y, width, action, primary)
  local button = vgui.Create('DButton', parent)
  button:SetPos(x, y)
  button:SetSize(width, 46)
  button:SetText(label)
  button:SetFont('BGN_TaxiLabel')
  button:SetTextColor(primary and ink or color_white)
  button.DoClick = action
  button.Paint = function(self, w, h)
    local fill = primary and gold or slate
    if self:IsHovered() or self:HasFocus() then fill = primary and mint or Color(65, 87, 108) end
    draw.RoundedBox(8, 0, 0, w, h, fill)
  end
  return button
end

local function OpenMenu(source, stops)
  if IsValid(panel) then panel:Remove() end
  table.sort(stops, function(a, b) return a.name < b.name end)
  local frame = vgui.Create('EditablePanel')
  panel = frame
  frame:SetSize(ScrW(), ScrH())
  frame:MakePopup()
  local width = math.min(ScrW() - 32, 580)
  local x, y = (ScrW() - width) / 2, ScrH() - 206
  local index, angle, changed = 1, 0, RealTime()
  local function ViewOffset(radians)
    return Vector(math.cos(radians) * 520, math.sin(radians) * 520, 245)
  end

  -- Choose an open view along the street before panning. A sign often faces a wall.
  local function Facing(stop)
    local focus = stop.pos + Vector(0, 0, 46)
    local best, longest = 0, 0
    for i = 0, 7 do
      local heading = i * math.pi / 4
      local offset = ViewOffset(heading)
      local camera = util.TraceLine({start = focus, endpos = focus + offset, mask = MASK_SOLID_BRUSHONLY})
      local street = util.TraceLine({
        start = focus, endpos = focus - Vector(offset.x, offset.y, 0) * 2, mask = MASK_SOLID_BRUSHONLY
      })
      local clearance = camera.Fraction * 2 + street.Fraction
      if clearance > longest then best, longest = heading, clearance end
    end
    return best
  end
  local called = false
  local function Select(step)
    if #stops == 0 then return end
    index = (index - 1 + step) % #stops + 1
    changed = RealTime()
    angle = 0
    local stop = stops[index]
    stop.heading = stop.heading or Facing(stop)
  end
  Select(0)

  local function Confirm()
    if not stops[index] or not IsValid(source) then return end
    net.Start('Decent Vehicle: Call a taxi')
    net.WriteString(stops[index].name)
    net.WriteEntity(source)
    net.SendToServer()
    called = true
    frame:Remove()
  end

  function frame:OnRemove()
    if called or not IsValid(source) or not source.IsDVTaxiDriver then return end
    net.Start('Decent Vehicle: Exit vehicle')
    net.WriteEntity(source)
    net.SendToServer()
  end

  function frame:Think()
    if not IsValid(source) or not LocalPlayer():Alive() or gui.IsGameUIVisible() then self:Remove() end
  end

  function frame:OnKeyCodePressed(key)
    if key == KEY_LEFT then Select(-1) end
    if key == KEY_RIGHT then Select(1) end
    if key == KEY_ENTER then Confirm() end
    if key == KEY_ESCAPE then self:Remove() end
  end

  -- A second world view leaves the player's origin, view entity and server PVS intact.
  -- Trace from the sign to keep the orbit on this side of nearby buildings.
  function frame:Paint(w, h)
    local stop = stops[index]
    if stop then
      angle = angle + RealFrameTime() * .16
      local focus = stop.pos + Vector(0, 0, 46)
      local offset = ViewOffset(stop.heading + math.sin(angle) * .55)
      local tr = util.TraceHull({
        start = focus, endpos = focus + offset, mask = MASK_SOLID_BRUSHONLY,
        mins = Vector(-8, -8, -8), maxs = Vector(8, 8, 8)
      })
      local view = (focus - tr.HitPos):Angle()
      view.p = view.p + 8
      render.RenderView({origin = tr.HitPos, angles = view, fov = 77, x = 0, y = 0,
        w = w, h = h, drawviewmodel = false, drawhud = false})
      -- The actual DV sign may be outside the networked area.
      local cx, cy = w / 2, h / 2 - math.tan(math.rad(8)) * w / (2 * math.tan(math.rad(77 / 2)))
      draw.RoundedBox(11, cx - 11, cy - 11, 22, 22, ink)
      draw.RoundedBox(6, cx - 6, cy - 6, 12, 12, gold)
      surface.SetDrawColor(12, 19, 29, 185 * math.Clamp(1 - (RealTime() - changed) * 4, 0, 1))
      surface.DrawRect(0, 0, w, h)
    end

    draw.RoundedBox(14, x, y, width, 180, ink)
    draw.SimpleText('TAXI   /   ' .. Text('destination'), 'BGN_TaxiLabel', x + 20, y + 22, gold, 0, 1)
    draw.SimpleText(string.format('%02d   /   %02d', stop and index or 0, #stops), 'BGN_TaxiLabel', x + width - 20, y + 22, muted, 2, 1)
    local title = stop and stop.name or Text('empty')
    surface.SetFont('BGN_TaxiTitle')
    local font = surface.GetTextSize(title) > width - 165 and 'BGN_TaxiLabel' or 'BGN_TaxiTitle'
    surface.SetFont(font)
    if surface.GetTextSize(title) > width - 165 then
      title = utf8.sub(title, 1, 24) .. '...'
    end
    draw.SimpleText(title, font, w / 2, y + 70, color_white, 1, 1)
  end

  Button(frame, '<', x + 16, y + 47, 48, function() Select(-1) end)
  Button(frame, '>', x + width - 64, y + 47, 48, function() Select(1) end)
  Button(frame, Text('cancel'), x + 16, y + 116, 105, function() frame:Remove() end)
  local action = source.IsDVTaxiStation and 'call' or 'go'
  Button(frame, Text(action), x + 130, y + 116, width - 146, Confirm, true):SetEnabled(#stops > 0)
end

net.Receive('BGN_TaxiStops', function()
  local source = net.ReadEntity()
  if not IsValid(source) then return end
  local stops = {}
  for i = 1, net.ReadUInt(8) do stops[i] = {name = net.ReadString(), pos = net.ReadVector()} end
  OpenMenu(source, stops)
end)

-- DV offers a single receiver for both signs and passengers. Install after autorun,
-- retaining its original menu when BGN's DV support is disabled.
local message = 'Decent Vehicle: Open a taxi menu'
local function InstallMenu()
  local original = net.Receivers[string.lower(message)]
  if not original or original == bgNPC.TaxiMenuReceiver then return end
  local function Receive(length)
    local enabled = GetConVar('bgn_enable_dv_support')
    if not enabled or not enabled:GetBool() then return original(length) end
    local source = net.ReadEntity()
    if not IsValid(source) then return end
    net.Start('BGN_TaxiStops')
    net.WriteEntity(source)
    net.SendToServer()
  end
  bgNPC.TaxiMenuReceiver = Receive
  net.Receive(message, Receive)
end
hook.Add('InitPostEntity', 'BGN_TaxiMenu', InstallMenu)
InstallMenu()
