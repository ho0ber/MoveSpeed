local ADDON = ...

local BASE_SPEED = BASE_MOVEMENT_SPEED or 7
local SAMPLE_SECONDS = 0.3
local STALE_SECONDS = 1

local DEFAULTS = {
  show = true,
  showMax = true, -- "current/max" instead of just the current speed
  size = 10,      -- font size
  x = 0,          -- offset from the default spot under the mana bar
  y = 0,
}
local MIN_SIZE, MAX_SIZE = 8, 24
local MAX_OFFSET = 200

local db
local bar, frame, fs
local fontFile, fontFlags
local maxRun, maxFly, maxSwim
local anchorX, anchorY, anchorMap, anchorTime
local measured

local function FindPlayerManaBar()
  if PlayerFrame then
    if PlayerFrame.manabar then return PlayerFrame.manabar end
    local c = PlayerFrame.PlayerFrameContent
    local area = c and c.PlayerFrameContentMain and c.PlayerFrameContentMain.ManaBarArea
    if area and area.ManaBar then return area.ManaBar end
  end
  return _G.PlayerFrameManaBar
end

-- Returns yards per second (nil until the first sample is in) and whether a position is available at all.
-- UnitPosition gives nothing in instances, and has no height, so slopes read slightly low.
local function MeasureFromPosition()
  local y, x, _, map = UnitPosition("player")
  if issecretvalue(x) or issecretvalue(map) or not x then
    anchorTime, measured = nil, nil
    return nil, false
  end
  local now = GetTime()
  if not anchorTime or map ~= anchorMap or now - anchorTime > STALE_SECONDS then
    anchorX, anchorY, anchorMap, anchorTime, measured = x, y, map, now, nil
  elseif now - anchorTime >= SAMPLE_SECONDS then
    local dx, dy = x - anchorX, y - anchorY
    measured = math.sqrt(dx * dx + dy * dy) / (now - anchorTime)
    anchorX, anchorY, anchorTime = x, y, now
  end
  return measured, true
end

local function Percent(speed)
  return speed / BASE_SPEED * 100
end

local function MaxFor(run, fly, swim)
  if IsSwimming() then return swim end
  if IsFlying and IsFlying() then return fly end
  return run
end

local function Update()
  if not fs or not db.show then return end
  local current, run, fly, swim = GetUnitSpeed("player")

  if not issecretvalue(current) and not issecretvalue(run) then
    maxRun, maxFly, maxSwim = run, fly, swim
    if db.showMax then
      fs:SetFormattedText("%.0f%%/%.0f%%", Percent(current), Percent(MaxFor(run, fly, swim)))
    else
      fs:SetFormattedText("%.0f%%", Percent(current))
    end
    return
  end

  -- Secret speeds can't be divided into a percent, so measure the speed from position instead.
  local speed, hasPosition = MeasureFromPosition()
  if not hasPosition then
    if db.showMax then
      fs:SetText(string.format("%.1f/%.1f yd/s", current, MaxFor(run, fly, swim)))
    else
      fs:SetText(string.format("%.1f yd/s", current))
    end
  elseif speed then
    local max = db.showMax and MaxFor(maxRun, maxFly, maxSwim)
    if max then
      fs:SetFormattedText("~%.0f%%/%.0f%%", Percent(speed), Percent(max))
    else
      fs:SetFormattedText("~%.0f%%", Percent(speed))
    end
  end
end

local function Refresh()
  if not frame then return end
  frame:ClearAllPoints()
  if bar then
    frame:SetPoint("TOPLEFT", bar, "BOTTOMLEFT", db.x, -4 + db.y)
  else
    frame:SetPoint("CENTER", UIParent, "CENTER", db.x, -175 + db.y)
  end
  if fontFile then fs:SetFont(fontFile, db.size, fontFlags) end
  frame:SetShown(db.show)
  Update()
end

local function Build()
  bar = FindPlayerManaBar()
  local host = bar or UIParent
  frame = CreateFrame("Frame", nil, host)
  frame:SetSize(100, 12)
  frame:SetFrameLevel(host:GetFrameLevel() + 7)
  fs = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  fs:SetPoint("LEFT", frame, "LEFT", 0, 0)
  local file, _, flags = fs:GetFont()
  fontFile, fontFlags = file, flags
end

------------------------------------------------------------------------------------------------
-- Settings panel (Esc > Options > AddOns > MoveSpeed)
------------------------------------------------------------------------------------------------
local function RegisterSettings()
  if not (Settings and Settings.RegisterVerticalLayoutCategory) then return end
  local category = Settings.RegisterVerticalLayoutCategory("MoveSpeed")

  local function Add(key, name)
    local setting = Settings.RegisterAddOnSetting(category, "MoveSpeed_" .. key, key, MoveSpeedDB,
      type(DEFAULTS[key]), name, DEFAULTS[key])
    setting:SetValueChangedCallback(Refresh)
    return setting
  end
  local function Slider(key, name, min, max, tooltip)
    if not (Settings.CreateSlider and Settings.CreateSliderOptions) then return end
    local options = Settings.CreateSliderOptions(min, max, 1)
    if MinimalSliderWithSteppersMixin then
      options:SetLabelFormatter(MinimalSliderWithSteppersMixin.Label.Right)
    end
    Settings.CreateSlider(category, Add(key, name), options, tooltip)
  end

  Settings.CreateCheckbox(category, Add("show", "Show movement speed"),
    "Show the readout under your mana bar.")
  Settings.CreateCheckbox(category, Add("showMax", "Show maximum speed"),
    "Show your current speed over your maximum speed, such as 100%/160%. When off, only the current speed is shown.")
  Slider("size", "Text size", MIN_SIZE, MAX_SIZE, "Font size of the readout.")
  Slider("x", "Horizontal offset", -MAX_OFFSET, MAX_OFFSET,
    "Moves the readout left (negative) or right of its usual spot under the mana bar.")
  Slider("y", "Vertical offset", -MAX_OFFSET, MAX_OFFSET,
    "Moves the readout down (negative) or up from its usual spot under the mana bar.")

  Settings.RegisterAddOnCategory(category)
end

local function Clamp(v, min, max)
  return math.max(min, math.min(max, math.floor(v + 0.5)))
end

local function CleanSettings()
  for k, v in pairs(DEFAULTS) do
    if type(db[k]) ~= type(v) then db[k] = v end
  end
  db.size = Clamp(db.size, MIN_SIZE, MAX_SIZE)
  db.x = Clamp(db.x, -MAX_OFFSET, MAX_OFFSET)
  db.y = Clamp(db.y, -MAX_OFFSET, MAX_OFFSET)
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("ADDON_LOADED")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function(self, event, arg1)
  if event == "ADDON_LOADED" then
    if arg1 ~= ADDON then return end
    self:UnregisterEvent("ADDON_LOADED")
    MoveSpeedDB = MoveSpeedDB or {}
    db = MoveSpeedDB
    CleanSettings()
    RegisterSettings()
    return
  end
  Build()
  Refresh()
  C_Timer.NewTicker(0.1, Update)
end)
