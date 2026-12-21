TOOL.AddToMenu = BGN_LOADER ~= 'legacy'
if not TOOL.AddToMenu then return end
TOOL.Category = 'Background NPCs Editor'
TOOL.Name = '#tool.bgn_spawn_area.name'
TOOL.StartPoint = nil
TOOL.EndPoint = nil
--[[
	This tool only places the two corner points of a zone (world clicks or
	//pos1 //pos2 chat commands) and lets the player save/load/remove named
	zones. All the actual "what spawns here, how much, what's blocked" logic
	and storage lives server-side in bgNPC:GetSpawnAreas()/SetSpawnArea()/etc.
	(background_npcs_core/spawner/sv_zone_spawner.lua) - this
	file is just the editor.
--]]
local ACTOR_MODE_DEFAULT = 'default'
local ACTOR_MODE_BLOCKED = 'blocked'
local ACTOR_MODE_BOOSTED = 'boosted'
local function ResetSpawnArea(tool)
  if not tool then return end
  tool.StartPoint = nil
  tool.EndPoint = nil
  tool.AreaName = nil
  bgNPC.Net.Send('cl_tool_bgn_spawn_area_reset', tool:GetOwner())
end

local SendAreaListTo
if SERVER then
  hook.Add('PlayerButtonDown', 'BGN_StartKeyPadDivide', function(ply, button)
    if (button ~= 60 and button ~= 47) or not IsFirstTimePredicted() then return end
    bgNPC.Net.Send('BGN_ClientOpenCommandChat', ply)
  end)

  hook.Add('PlayerSay', 'BGN_Tool_SpawnArea', function(ply, text)
    local tool = bgNPC.Util.GetActivePlayerTool('bgn_spawn_area', ply)
    if not tool then return end
    local isPosOne = string.StartWith(text, '//pos1')
    local isPosTwo = string.StartWith(text, '//pos2')
    if not isPosOne and not isPosTwo then return end
    if isPosOne then
      tool.StartPoint = ply:GetPos()
    elseif isPosTwo then
      tool.EndPoint = ply:GetPos()
    end

    bgNPC.Net.Send('cl_tool_bgn_spawn_area_update_points', ply, tool.StartPoint, tool.EndPoint)
    return false
  end)

  function SendAreaListTo(ply)
    local list = {}
    for areaName, area in pairs(bgNPC:GetSpawnAreas()) do
      table.insert(list, {
        name = areaName,
        startPoint = area.startPoint,
        endPoint = area.endPoint,
        color = area.color,
        tags = area.tags
      })
    end

    bgNPC.Net.Send('cl_tool_bgn_spawn_area_sync_areas', ply, list)
  end

  bgNPC.Net.Receive('sv_tool_bgn_spawn_area_clear', function(ply) ResetSpawnArea(ply:GetTool('bgn_spawn_area')) end, {
    admin = true
  })

  bgNPC.Net.Receive('sv_tool_bgn_spawn_area_list', function(ply) SendAreaListTo(ply) end, {
    admin = true
  })

  bgNPC.Net.Receive('sv_tool_bgn_spawn_area_get', function(ply, areaName)
    local area = bgNPC:GetSpawnArea(areaName)
    if not area then return end
    local tool = ply:GetTool('bgn_spawn_area')
    if not tool then return end
    tool.StartPoint = area.startPoint
    tool.EndPoint = area.endPoint
    tool.AreaName = area.name
    bgNPC.Net.Send('cl_tool_bgn_spawn_area_load', ply, area)
  end, {
    admin = true
  })

  bgNPC.Net.Receive('sv_tool_bgn_spawn_area_remove', function(ply, areaName)
    if not isstring(areaName) or #areaName == 0 then return end
    if bgNPC:RemoveSpawnArea(areaName) then
      ResetSpawnArea(ply:GetTool('bgn_spawn_area'))
      SendAreaListTo(ply)
    end
  end, {
    admin = true
  })

  bgNPC.Net.Receive('sv_tool_bgn_spawn_area_save', function(ply, areaName, actors, startPoint, endPoint, options)
    local tool = ply:GetTool('bgn_spawn_area')
    if not tool or not isstring(areaName) then return end
    if not isvector(startPoint) or not isvector(endPoint) then return end
    if startPoint.x == endPoint.x or startPoint.y == endPoint.y then return end

    -- Choose a name on the server so simultaneous unnamed saves stay distinct.
    areaName = string.Trim(areaName)
    if areaName == '' then
      areaName = tool.AreaName or ''
      local index = 1
      while areaName == '' do
        local candidate = 'Zone ' .. index
        if not bgNPC:GetSpawnArea(candidate) then areaName = candidate end
        index = index + 1
      end
    end

    if bgNPC:GetSpawnArea(areaName) and areaName ~= tool.AreaName then
      bgNPC.Util.Notify(ply, 'Name in use. Select that zone to edit it.', NOTIFY_ERROR)
      SendAreaListTo(ply)
      return
    end
    local area = bgNPC:SetSpawnArea(areaName, startPoint, endPoint, actors, options)
    if not area then
      bgNPC.Util.Notify(ply, 'Could not save this zone. Check its corners.', NOTIFY_ERROR)
      return
    end

    tool.StartPoint = area.startPoint
    tool.EndPoint = area.endPoint
    tool.AreaName = area.name
    bgNPC.Net.Send('cl_tool_bgn_spawn_area_load', ply, area, true)
    SendAreaListTo(ply)
  end, {
    admin = true
  })
end

function TOOL:Think()
  if self.FirstLoad then return end
  if SERVER then SendAreaListTo(self:GetOwner()) end
  self.FirstLoad = true
end

function TOOL:LeftClick(tr)
  if SERVER then
    if not self.StartPoint then
      self.StartPoint = tr.HitPos
    else
      self.EndPoint = tr.HitPos
    end

    bgNPC.Net.Send('cl_tool_bgn_spawn_area_update_points', self:GetOwner(), self.StartPoint, self.EndPoint)
  end
  return true
end

function TOOL:RightClick()
  if SERVER then
    ResetSpawnArea(self)
    return true
  end
  return false
end

if CLIENT then
  bgNPC.Net.Receive('BGN_ClientOpenCommandChat', function() chat.Open(1) end)
  local function AddLanguage(name, text)
    language.Add('tool.bgn_spawn_area.' .. name, text)
  end

  AddLanguage('name', 'Spawn Area')
  AddLanguage('desc', 'Creates NPC spawn/no-spawn zones on the map')
  AddLanguage('left', 'Left-click opposite corners, then click Create zone. Right-click clears the selection. Use the Zone Manager to configure spawning rules.')
  -- Client-side cache of the tool's current editing state. This is the single
  -- source of truth used by both the CPanel and the standalone Zone Manager
  -- frame below, kept in sync with the server via snet callbacks.
  local defaultColor = Color(90, 170, 255)
  local tagFilter = ''
  local state = {
    options = {},
    startPoint = nil,
    endPoint = nil,
    areaName = '',
    actors = {}, -- [actorType] = { mode = ..., count = ... }
    areaList = {} -- [areaName] = { startPoint = Vector, endPoint = Vector }
  }

  local mode_labels = {
    [ACTOR_MODE_DEFAULT] = 'Zone default',
    allowed = 'Allowed',
    [ACTOR_MODE_BLOCKED] = 'Blocked',
    [ACTOR_MODE_BOOSTED] = 'Maintain'
  }

  local mode_order = {ACTOR_MODE_DEFAULT, 'allowed', ACTOR_MODE_BLOCKED, ACTOR_MODE_BOOSTED}
  local on_state_updated = {}
  local function NotifyStateUpdated(change)
    for _, callback in pairs(on_state_updated) do
      callback(change)
    end
  end

  local function MatchesTagFilter(area)
    return tagFilter == '' or string.find(string.lower(area.tags), tagFilter, 1, true) ~= nil
  end

  local function ApplyFilter()
    for _, area in pairs(state.areaList) do
      area.visible = MatchesTagFilter(area)
    end
    NotifyStateUpdated('list')
  end

  -- Fired on plain corner-point placement (world click / //pos1 //pos2) - only
  -- ever touches the two points, never the loaded zone's name/actor rules, so
  -- nudging a corner doesn't wipe out whatever's already configured for it.
  bgNPC.Net.Receive('cl_tool_bgn_spawn_area_update_points', function(_, startPoint, endPoint)
    state.startPoint = startPoint
    state.endPoint = endPoint
    if startPoint and endPoint and math.abs(startPoint.z - endPoint.z) < 1 then
      state.endPoint = endPoint + Vector(0, 0, 128)
    end
    NotifyStateUpdated('points')
  end)

  -- The server confirms both loads and saves with normalized zone data.
  bgNPC.Net.Receive('cl_tool_bgn_spawn_area_load', function(_, area, saved)
    state.options = area
    state.startPoint = area.startPoint
    state.endPoint = area.endPoint
    state.areaName = area.name
    state.actors = area.actors
    if saved and not MatchesTagFilter(area) then
      tagFilter = ''
      ApplyFilter()
    end
    NotifyStateUpdated()
  end)

  -- Clear corners and editor settings on an explicit reset.
  bgNPC.Net.Receive('cl_tool_bgn_spawn_area_reset', function()
    state.startPoint = nil
    state.endPoint = nil
    state.options = {}
    state.areaName = ''
    state.actors = {}
    NotifyStateUpdated()
  end)

  bgNPC.Net.Receive('cl_tool_bgn_spawn_area_sync_areas', function(_, list)
    state.areaList = {}
    for _, area in ipairs(list or {}) do
      state.areaList[area.name] = area
    end
    ApplyFilter()
  end)

  local function AddFilter(panel)
    local filter = vgui.Create('DTextEntry', panel)
    filter:Dock(TOP)
    filter:DockMargin(5, 5, 5, 0)
    filter:SetPlaceholderText('Filter tags (empty shows all)')
    filter:SetValue(tagFilter)
    filter.OnChange = function()
      tagFilter = string.lower(string.Trim(filter:GetValue()))
      ApplyFilter()
    end
    return filter
  end

  local function RequestClearSelection()
    bgNPC.Net.SendToServer('sv_tool_bgn_spawn_area_clear')
  end

  local function RequestLoadArea(areaName)
    bgNPC.Net.SendToServer('sv_tool_bgn_spawn_area_get', areaName)
  end

  local function RequestRemoveArea(areaName)
    Derma_Query('Delete ' .. areaName .. '?', 'Spawn Area', 'Delete', function()
      bgNPC.Net.SendToServer('sv_tool_bgn_spawn_area_remove', areaName)
    end, 'Cancel')
  end

  local function RequestSaveArea(areaName, actors, options)
    local first, last = state.startPoint, state.endPoint
    if not first or not last or first.x == last.x or first.y == last.y then
      notification.AddLegacy('Pick opposite corners with width and depth.', NOTIFY_ERROR, 4)
      return
    end
    if state.areaList[areaName] and areaName ~= state.areaName then
      notification.AddLegacy('Name in use. Select that zone to edit it.', NOTIFY_ERROR, 4)
      return
    end

    local settings = options or state.options
    local metadata = {
      tags = settings.tags,
      color = settings.color,
      restricted = settings.restricted,
      combat = settings.combat
    }
    bgNPC.Net.SendToServer('sv_tool_bgn_spawn_area_save', areaName, actors, first, last, metadata)
  end

  local function RefreshAreaList(list)
    local names = {}
    for areaName, area in pairs(state.areaList) do
      if not area.visible then continue end
      table.insert(names, areaName)
    end

    table.sort(names)
    list:Clear()
    for _, areaName in ipairs(names) do
      local row = list:AddLine(areaName, state.areaList[areaName].tags)
      -- SelectItem would fire OnRowSelected and reload the editor.
      row:SetSelected(areaName == state.areaName)
    end
  end

  local function SetSaveButtonText(button)
    button:SetText(state.areaName == '' and 'Create zone' or 'Save changes')
  end

  ----------------------------------------------------------------------
  -- Standalone Zone Manager - full per-actor-type editor for the zone
  -- currently loaded into the tool (state.areaName/actors).
  ----------------------------------------------------------------------
  local ManagerFrame
  local function OpenZoneManager()
    if IsValid(ManagerFrame) then ManagerFrame:Close() end
    local frame = vgui.Create('DFrame')
    frame:SetSize(math.min(840, ScrW()), math.min(680, ScrH()))
    frame:SetMinWidth(620)
    frame:SetMinHeight(490)
    frame:SetTitle('Background NPCs - Zone Manager')
    frame:SetSizable(true)
    frame:Center()
    frame:MakePopup()
    ManagerFrame = frame
    local left = vgui.Create('DPanel', frame)
    left:Dock(LEFT)
    left:SetWide(200)
    left:DockMargin(0, 0, 4, 0)
    left.Paint = function(_, w, h)
      surface.SetDrawColor(40, 40, 40, 255)
      surface.DrawRect(0, 0, w, h)
    end

    local filter = AddFilter(left)
    local zoneList = vgui.Create('DListView', left)
    zoneList:Dock(FILL)
    zoneList:DockMargin(4, 4, 4, 4)
    zoneList:SetMultiSelect(false)
    zoneList:AddColumn('Saved zones')
    zoneList:AddColumn('Tags')
    local clearButton = vgui.Create('DButton', left)
    clearButton:Dock(BOTTOM)
    clearButton:DockMargin(4, 0, 4, 4)
    clearButton:SetText('Clear selection')
    clearButton.DoClick = RequestClearSelection
    local removeButton = vgui.Create('DButton', left)
    removeButton:Dock(BOTTOM)
    removeButton:DockMargin(4, 0, 4, 4)
    removeButton:SetText('Delete selected zone')
    removeButton.DoClick = function()
      if not state.areaName or #state.areaName == 0 then return end
      RequestRemoveArea(state.areaName)
    end

    local right = vgui.Create('DPanel', frame)
    right:Dock(FILL)
    right.Paint = function(_, w, h)
      surface.SetDrawColor(30, 30, 30, 255)
      surface.DrawRect(0, 0, w, h)
    end

    local nameEntry = vgui.Create('DTextEntry', right)
    nameEntry:Dock(TOP)
    nameEntry:DockMargin(6, 6, 6, 4)
    nameEntry:SetPlaceholderText('Zone name (optional)')
    local pointsLabel = vgui.Create('DLabel', right)
    pointsLabel:Dock(TOP)
    pointsLabel:DockMargin(8, 0, 6, 6)
    pointsLabel:SetTall(20)
    pointsLabel:SetTextColor(color_white)
    local helpLabel = vgui.Create('DLabel', right)
    helpLabel:Dock(TOP)
    helpLabel:DockMargin(8, 0, 6, 6)
    helpLabel:SetTall(32)
    helpLabel:SetWrap(true)
    helpLabel:SetAutoStretchVertical(true)
    helpLabel:SetTextColor(Color(190, 190, 190))
    helpLabel:SetText('Block by default for a no-spawn zone. Choose Allowed or Maintain for exceptions. Maintain targets a live count within global limits.')
    local tags = vgui.Create('DTextEntry', right)
    tags:Dock(TOP)
    tags:DockMargin(6, 0, 6, 4)
    tags:SetPlaceholderText('Tags, separated by commas (e.g. police, downtown)')
    local color = vgui.Create('DColorMixer', right)
    color:Dock(TOP)
    color:DockMargin(6, 0, 6, 6)
    color:SetTall(88)
    color:SetAlphaBar(false)
    color:SetPalette(false)
    local restricted = vgui.Create('DCheckBoxLabel', right)
    restricted:Dock(TOP)
    restricted:DockMargin(8, 0, 6, 6)
    restricted:SetText('Block spawning by default (including new actor types)')
    local combat = vgui.Create('DComboBox', right)
    combat:Dock(TOP)
    combat:DockMargin(6, 0, 6, 6)
    combat:SetSortItems(false)
    combat:AddChoice('Combat: keep spawning', 'continue')
    combat:AddChoice('Combat: pause for 30 seconds after each hit', 'pause')
    combat:AddChoice('Combat: stop after first hit until saved again or map reloads', 'stop')
    local scroll = vgui.Create('DScrollPanel', right)
    scroll:Dock(FILL)
    scroll:DockMargin(4, 0, 4, 4)
    local rows = {}
    local function BuildRows()
      scroll:Clear()
      rows = {}
      for actorType, actorData in SortedPairs(bgNPC.cfg.actors) do
        local entry = state.actors[actorType]
        local initialMode = entry and entry.mode or ACTOR_MODE_DEFAULT
        local initialCount = entry and entry.count or 1
        local row = vgui.Create('DPanel', scroll)
        row:Dock(TOP)
        row:SetTall(28)
        row:DockMargin(2, 2, 2, 0)
        row.Paint = function(_, w, h)
          surface.SetDrawColor(45, 45, 45, 255)
          surface.DrawRect(0, 0, w, h)
        end

        local label = vgui.Create('DLabel', row)
        label:Dock(LEFT)
        label:SetWide(155)
        label:SetContentAlignment(4)
        label:DockMargin(6, 0, 0, 0)
        label:SetTextColor(color_white)
        label:SetText(actorData.name or actorType)
        label:SetTooltip(actorType)
        local slider = vgui.Create('DNumSlider', row)
        slider:Dock(FILL)
        slider:DockMargin(6, 0, 6, 0)
        slider:SetText('Count')
        slider:SetMin(1)
        slider:SetMax(200)
        slider:SetDecimals(0)
        slider:SetValue(initialCount)
        slider:SetEnabled(initialMode == ACTOR_MODE_BOOSTED)
        local combo = vgui.Create('DComboBox', row)
        combo:Dock(RIGHT)
        combo:SetWide(110)
        combo:DockMargin(0, 3, 6, 3)
        for _, mode in ipairs(mode_order) do
          combo:AddChoice(mode_labels[mode], mode)
        end

        combo.OnSelect = function(_, _, _, data) slider:SetEnabled(data == ACTOR_MODE_BOOSTED) end
        for id = 1, #mode_order do
          if mode_order[id] == initialMode then
            combo:ChooseOptionID(id)
            break
          end
        end

        rows[actorType] = {
          combo = combo,
          slider = slider
        }
      end
    end

    zoneList.OnRowSelected = function(_, _, pnl) RequestLoadArea(pnl:GetColumnText(1)) end
    local buttons = vgui.Create('DPanel', right)
    buttons:Dock(BOTTOM)
    buttons:SetTall(34)
    buttons.Paint = nil
    local saveButton = vgui.Create('DButton', buttons)
    saveButton:Dock(FILL)
    saveButton:DockMargin(6, 4, 6, 4)
    saveButton.DoClick = function()
      local areaName = string.Trim(nameEntry:GetValue())
      local actors = table.Copy(state.actors)
      for actorType, widgets in pairs(rows) do
        local mode = widgets.combo:GetOptionData(widgets.combo:GetSelectedID()) or ACTOR_MODE_DEFAULT
        actors[actorType] = {
          mode = mode,
          count = math.Round(widgets.slider:GetValue())
        }
      end

      RequestSaveArea(areaName, actors, {
        tags = tags:GetValue(),
        restricted = restricted:GetChecked(),
        color = color:GetColor(),
        combat = combat:GetOptionData(combat:GetSelectedID())
      })
    end

    local function Refresh(change)
      if change ~= 'points' then
        if not filter:HasFocus() then filter:SetValue(tagFilter) end
        RefreshAreaList(zoneList)
      end
      if change == 'list' then return end
      if state.startPoint and state.endPoint then
        pointsLabel:SetText('Points: ' .. tostring(state.startPoint) .. '  ->  ' .. tostring(state.endPoint))
      else
        pointsLabel:SetText('Pick two opposite corners in the world with the Spawn Area tool.')
      end
      if change == 'points' then return end

      local options = state.options
      tags:SetValue(options.tags or '')
      color:SetColor(options.color or defaultColor)
      restricted:SetChecked(options.restricted == true)
      local choice = { pause = 2, stop = 3 }
      combat:ChooseOptionID(choice[options.combat] or 1)
      nameEntry:SetText(state.areaName)
      SetSaveButtonText(saveButton)
      BuildRows()
    end

    on_state_updated['manager'] = Refresh
    frame.OnClose = function() on_state_updated['manager'] = nil end
    Refresh()
    bgNPC.Net.SendToServer('sv_tool_bgn_spawn_area_list')
  end

  ----------------------------------------------------------------------
  -- CPanel (Q menu) - quick zone list + entry point to the full manager.
  ----------------------------------------------------------------------
  function TOOL.BuildCPanel(CPanel)
    local panel = controlpanel.Get('bgn_spawn_area')
    panel:ClearControls()
    local helpLabel = vgui.Create('DLabel', panel)
    helpLabel:Dock(TOP)
    helpLabel:DockMargin(5, 5, 5, 5)
    helpLabel:SetWrap(true)
    helpLabel:SetAutoStretchVertical(true)
    helpLabel:SetText(language.GetPhrase('tool.bgn_spawn_area.left'))
    local pointsLabel = vgui.Create('DLabel', panel)
    pointsLabel:Dock(TOP)
    pointsLabel:DockMargin(5, 0, 5, 5)
    pointsLabel:SetWrap(true)
    pointsLabel:SetAutoStretchVertical(true)
    local filter = AddFilter(panel)
    local areaList = vgui.Create('DListView', panel)
    areaList:SetSize(0, 220)
    areaList:Dock(TOP)
    areaList:DockMargin(5, 5, 5, 5)
    areaList:SetMultiSelect(false)
    areaList:AddColumn('Saved zones')
    areaList:AddColumn('Tags')
    areaList.OnRowSelected = function(_, _, pnl) RequestLoadArea(pnl:GetColumnText(1)) end
    local clearButton = vgui.Create('DButton', panel)
    clearButton:Dock(TOP)
    clearButton:DockMargin(5, 0, 5, 5)
    clearButton:SetText('Clear selection')
    clearButton.DoClick = RequestClearSelection
    local removeButton = vgui.Create('DButton', panel)
    removeButton:Dock(TOP)
    removeButton:DockMargin(5, 0, 5, 5)
    removeButton:SetText('Delete selected zone')
    removeButton.DoClick = function()
      if not state.areaName or #state.areaName == 0 then return end
      RequestRemoveArea(state.areaName)
    end

    local nameEntry = vgui.Create('DTextEntry', panel)
    nameEntry:Dock(TOP)
    nameEntry:DockMargin(5, 5, 5, 0)
    nameEntry:SetPlaceholderText('Zone name (optional)')
    local resaveButton = vgui.Create('DButton', panel)
    resaveButton:Dock(TOP)
    resaveButton:DockMargin(5, 5, 5, 5)
    resaveButton.DoClick = function()
      local areaName = string.Trim(nameEntry:GetValue())
      RequestSaveArea(areaName, state.actors)
    end

    local managerButton = vgui.Create('DButton', panel)
    managerButton:Dock(TOP)
    managerButton:DockMargin(5, 10, 5, 5)
    managerButton:SetText('Open Zone Manager (configure actors)')
    managerButton.DoClick = OpenZoneManager
    local function Refresh(change)
      if not IsValid(areaList) then return end
      if change ~= 'points' then
        if not filter:HasFocus() then filter:SetValue(tagFilter) end
        RefreshAreaList(areaList)
      end
      if change == 'list' then return end

      if change ~= 'points' then
        nameEntry:SetText(state.areaName)
        SetSaveButtonText(resaveButton)
      end

      if state.startPoint and state.endPoint then
        pointsLabel:SetText('Current zone: ' .. (state.areaName ~= '' and state.areaName or '(unsaved)'))
      else
        pointsLabel:SetText('No points placed yet.')
      end
    end

    on_state_updated['cpanel'] = Refresh
    Refresh()
    bgNPC.Net.SendToServer('sv_tool_bgn_spawn_area_list')
  end

  ----------------------------------------------------------------------
  -- World overlay - draws the two picked points, the box being edited,
  -- and every saved zone (label + faint box) so admins can see what's
  -- already placed on the map while equipping the tool.
  ----------------------------------------------------------------------
  local function InitDrawArea()
    local colorMaterial = Material('color')
    local colorFirstPoint = Color(51, 255, 0, 200)
    local colorSecondPoint = Color(255, 0, 0, 200)
    local colorArea = Color(214, 214, 214, 22)
    local colorAreaWireframe = Color(255, 255, 255, 218)

    hook.Add('PostDrawOpaqueRenderables', 'BGN_InitDrawArea', function()
      local tool = bgNPC.Util.GetActivePlayerTool('bgn_spawn_area', LocalPlayer())
      if not tool then return end
      render.SetColorMaterial()
      for areaName, area in pairs(state.areaList) do
        if not area.visible or areaName == state.areaName then continue end
        local center = (area.startPoint + area.endPoint) / 2
        local mins = area.startPoint - center
        local maxs = area.endPoint - center
        local rotation = Angle()
        render.SetMaterial(colorMaterial)
        render.DrawWireframeBox(center, rotation, mins, maxs, area.color)
      end

      local selected = state.areaList[state.areaName]
      if selected and not selected.visible then return end
      if state.startPoint then render.DrawSphere(state.startPoint, 15, 10, 10, colorFirstPoint) end
      if state.endPoint then render.DrawSphere(state.endPoint, 15, 10, 10, colorSecondPoint) end
      if state.startPoint and state.endPoint then
        local center = (state.startPoint + state.endPoint) / 2
        local mins = state.startPoint - center
        local maxs = state.endPoint - center
        OrderVectors(mins, maxs)
        local rotation = Angle()
        render.SetMaterial(colorMaterial)
        render.DrawWireframeBox(center, rotation, mins, maxs, state.options.color or colorAreaWireframe)
        render.DrawBox(center, rotation, mins, maxs, colorArea)
      end
    end)

    hook.Add('HUDPaint', 'BGN_DrawAreaLabels', function()
      local tool = bgNPC.Util.GetActivePlayerTool('bgn_spawn_area', LocalPlayer())
      if not tool then return end
      for areaName, area in pairs(state.areaList) do
        if not area.visible then continue end
        local center = (area.startPoint + area.endPoint) / 2
        local screenPos = center:ToScreen()
        if screenPos.visible then draw.SimpleTextOutlined(areaName, 'DermaDefaultBold', screenPos.x, screenPos.y, area.color, TEXT_ALIGN_CENTER, TEXT_ALIGN_CENTER, 1, color_black) end
      end
    end)
  end

  InitDrawArea()
end
