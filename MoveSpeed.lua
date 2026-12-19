local BASE_SPEED = BASE_MOVEMENT_SPEED or 7
local SAMPLE_SECONDS = 0.3
local STALE_SECONDS = 1

local fs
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
  local current, run, fly, swim = GetUnitSpeed("player")

  if not issecretvalue(current) and not issecretvalue(run) then
    maxRun, maxFly, maxSwim = run, fly, swim
    fs:SetFormattedText("%.0f%%/%.0f%%", Percent(current), Percent(MaxFor(run, fly, swim)))
    return
  end

  -- Secret speeds can't be divided into a percent, so measure the speed from position instead.
  local speed, hasPosition = MeasureFromPosition()
  if not hasPosition then
    fs:SetText(string.format("%.1f/%.1f yd/s", current, MaxFor(run, fly, swim)))
  elseif speed then
    local max = MaxFor(maxRun, maxFly, maxSwim)
    if max then
      fs:SetFormattedText("~%.0f%%/%.0f%%", Percent(speed), Percent(max))
    else
      fs:SetFormattedText("~%.0f%%", Percent(speed))
    end
  end
end

local function Build()
  local bar = FindPlayerManaBar()
  local host = bar or UIParent
  local frame = CreateFrame("Frame", nil, host)
  frame:SetSize(100, 12)
  frame:SetFrameLevel(host:GetFrameLevel() + 7)
  if bar then
    frame:SetPoint("TOPLEFT", bar, "BOTTOMLEFT", 0, -4)
  else
    frame:SetPoint("CENTER", UIParent, "CENTER", 0, -175)
  end
  fs = frame:CreateFontString(nil, "OVERLAY", "GameFontHighlightSmall")
  fs:SetPoint("LEFT", frame, "LEFT", 0, 0)
end

local ev = CreateFrame("Frame")
ev:RegisterEvent("PLAYER_LOGIN")
ev:SetScript("OnEvent", function()
  Build()
  C_Timer.NewTicker(0.1, Update)
  Update()
end)
