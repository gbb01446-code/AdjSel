-- AdjSel 0.2.5
-- Rotorflight adjustment-target selector, lever-switch version.
--
-- Division of responsibility (fixed 2026-12-22/23, lever version 2026-12-24):
--   Widget / EdgeTX side: up to CH9 output. The Edit/Select lever switches
--   are shared with TX-set_RF2 (which edits headspeed/collective on T2/T3):
--     Edit back   = adjustment disabled (any Select)
--     Edit middle = P/F/D adjustable, Select back/middle/front = P/F/D
--     Edit front  = MasterGain adjustable (any Select)
--   The confirmed selection is written to a GV (-60/-20/+20/+60,
--   -100 = disabled); the CH9 mixer outputs that GV while Edit is not back,
--   MAX -100 otherwise.
--   FC side: splits the item group by Adjustment Enable Range and the axis
--   by the trim channels (T1=CH10 Cyclic/Roll, T4=CH12 Yaw/Pitch).
--
-- Edit/Select are SOURCE options (same style as TX-set_RF2's EditSwitch),
-- read with getValue(); no transmitter-internal channels are needed.
-- CH9 mixer is a single line, Source GV3 Weight 100, failsafe -100:
-- GV3 itself carries the disabled state (-100), so no gating switch or
-- second mixer line is needed.
-- A new Edit/Select position must stay stable for SettleDelay before it
-- confirms, so passing through Edit middle on the way to MasterGain does
-- not enable P/F/D or announce it.
-- Display: AdjF converted to an item name plus AdjV, latched because
-- AdjF/AdjV return to 0 about 3 s after a change.
-- Voice: item name when adjustment becomes enabled (wav in sounds/,
-- silent if the file is absent), value when AdjF/AdjV changes (including to 0),
-- latest value only after AnnounceDelay.

local VERSION = "0.2.5"

local GROUPS = {
  { name = "MasterGain", gv = -60, wav = "mastergain.wav" },
  { name = "P",          gv = -20, wav = "p.wav" },
  { name = "F",          gv =  20, wav = "f.wav" },
  { name = "D",          gv =  60, wav = "d.wav" },
}
-- Select back/middle/front -> group index (P/F/D); Edit front -> MasterGain
local SELECT_GROUP = { 2, 3, 4 }

local ADJF_NAMES = {
  [14] = "Pitch P", [16] = "Pitch D", [17] = "Pitch F",
  [18] = "Roll P",  [20] = "Roll D",  [21] = "Roll F",
  [83] = "Cyclic MG", [84] = "Yaw MG",
}

local TRIM_CH = { 10, 12 }       -- T1, T4
local TRIM_THRESHOLD = 200       -- of +/-1024

local S = {
  guard = false,
  selected = nil,     -- group index from Edit/Select state
  candidate = nil, candidateSince = 0, -- settle-delay tracking
  confirmed = nil,    -- group index confirmed while guard ON, trims centred
  gvWritten = nil,
  latchF = nil, latchV = nil,   -- last non-zero AdjF/AdjV
  lastF = nil, lastV = nil,     -- last reported AdjF/AdjV (voice compare)
  pendingValue = nil, pendingAt = nil,
  adjFId = nil, adjVId = nil, sensorRetryAt = 0,
  wavOk = {},
  display = "AdjSel " .. VERSION,
  error = nil,
  fm = nil,
}

local function nowTicks()
  return (getTime and getTime()) or 0
end

local function chValue(ch)
  local info = getFieldInfo and getFieldInfo("ch" .. ch)
  if info and info.id then return getValue(info.id) or 0 end
  return getValue("ch" .. ch) or 0
end

-- lever position from a SOURCE option value: 1 = back, 2 = middle, 3 = front
local function leverPos(sourceValue)
  local v = sourceValue or 0
  if v < -200 then return 1 end
  if v > 200 then return 3 end
  return 2
end

local function trimsCentred()
  for _, ch in ipairs(TRIM_CH) do
    if math.abs(chValue(ch)) > TRIM_THRESHOLD then return false end
  end
  return true
end

local function writeGv(widget, value)
  if S.gvWritten == value then return end
  local gvNo = (widget.options and widget.options.GvNo) or 3
  if model and model.setGlobalVariable then
    model.setGlobalVariable(gvNo - 1, 0, value)
  end
  S.gvWritten = value
end

local function checkWavs()
  S.wavOk = {}
  for i, g in ipairs(GROUPS) do
    local path = "/WIDGETS/AdjSel/sounds/" .. g.wav
    local ok = false
    if io and io.open then
      local f = io.open(path, "r")
      if f then ok = true; io.close(f) end
    end
    S.wavOk[i] = ok
  end
end

local function announceItem(widget, groupIdx)
  if not (widget.options and widget.options.VoiceItem == 1) then return end
  if S.wavOk[groupIdx] and playFile then
    playFile("/WIDGETS/AdjSel/sounds/" .. GROUPS[groupIdx].wav)
  end
end

local function sensorId(name)
  local info = getFieldInfo and getFieldInfo(name)
  return info and info.id or nil
end

local function readAdj()
  -- Re-resolve the sensor ids every second instead of caching them
  -- forever: if the model's telemetry sensors are deleted and
  -- rediscovered, a cached id can end up pointing at another sensor
  -- (e.g. AdjV reading EscT) and announce its value as an adjustment.
  if nowTicks() >= S.sensorRetryAt then
    S.sensorRetryAt = nowTicks() + 100 -- re-resolve every 1 s
    S.adjFId = sensorId("AdjF")
    S.adjVId = sensorId("AdjV")
  end
  if not S.adjFId or not S.adjVId then return nil, nil end
  return getValue(S.adjFId), getValue(S.adjVId)
end

local function tick(widget)
  local opts = widget.options or {}
  local editPos = leverPos(getValue(opts.EditSwitch or 0))
  local selectPos = leverPos(getValue(opts.SelectSwitch or 0))

  local target = nil
  if editPos == 2 then target = SELECT_GROUP[selectPos]
  elseif editPos == 3 then target = 1 end -- MasterGain, any Select
  -- Unset SOURCE options read 0 = middle; never enable adjustment then.
  if (opts.EditSwitch or 0) == 0 or (opts.SelectSwitch or 0) == 0 then
    target = nil
  end
  S.selected = target

  -- FM0/1/2 map to Rotorflight Profiles/Rates 1/2/3. GV3 inherits FM0 so
  -- the selection itself is FM-independent, but an FM change switches the
  -- profile being adjusted: drop the latch and re-confirm (with item
  -- announcement) once the trims are centred.
  local fm = getFlightMode and getFlightMode() or 0
  if S.fm ~= nil and fm ~= S.fm then
    S.confirmed = nil
    S.latchF, S.latchV = nil, nil
    S.pendingValue, S.pendingAt = nil, nil
    -- lastF/lastV kept: AdjF/AdjV may still hold the pre-switch report
    -- for ~3 s; clearing them would re-announce it as the new profile's.
  end
  S.fm = fm

  -- Settle delay: a changed target must hold still before it can confirm.
  if target ~= S.candidate then
    S.candidate = target
    S.candidateSince = nowTicks()
  end
  local settleTicks = math.floor((opts.SettleDelay or 250) / 10)
  local settled = (nowTicks() - S.candidateSince) >= settleTicks

  if not target then
    S.guard = false
    S.confirmed = nil
    S.latchF, S.latchV = nil, nil
    S.pendingValue, S.pendingAt = nil, nil
    writeGv(widget, -100)
  else
    S.guard = true
    -- Confirm (or re-confirm) only when settled and trims centred, so a
    -- held trim cannot start stepping the newly selected target and a
    -- pass through Edit middle enables nothing.
    if target ~= S.confirmed and settled and trimsCentred() then
      S.confirmed = target
      S.latchF, S.latchV = nil, nil
      S.pendingValue, S.pendingAt = nil, nil
      announceItem(widget, target)
    end
    writeGv(widget,
      (S.confirmed == target) and GROUPS[target].gv or -100)
  end

  -- AdjF/AdjV feedback
  local adjF, adjV = readAdj()
  if adjF and adjV then
    local changed = adjF ~= S.lastF or adjV ~= S.lastV
    S.lastF, S.lastV = adjF, adjV
    -- Any adjustment function is reported while a selection is
    -- confirmed; while disabled (Edit back / unconfirmed) nothing is.
    if changed and S.confirmed and adjF ~= 0 then
      S.latchF, S.latchV = adjF, adjV
      if widget.options and widget.options.VoiceValue == 1 then
        S.pendingValue = adjV
        local delayMs = widget.options.AnnounceDelay or 150
        S.pendingAt = nowTicks() + math.floor(delayMs / 10)
      end
    end
  end

  if S.pendingValue ~= nil and nowTicks() >= S.pendingAt then
    if playNumber then playNumber(S.pendingValue, 0) end
    S.pendingValue, S.pendingAt = nil, nil
  end

  -- One-line display, sized to become TX-set_RF2's third row.
  if S.guard and S.latchF then
    S.display = (ADJF_NAMES[S.latchF] or ("AdjF " .. S.latchF))
      .. "  " .. S.latchV
  elseif S.guard and S.confirmed then
    S.display = GROUPS[S.confirmed].name .. "  --"
  elseif S.guard then
    S.display = "Adj  --"
  else
    S.display = "Adj " .. GROUPS[SELECT_GROUP[selectPos]].name
  end
end

local function create(zone, options)
  checkWavs()
  return { zone = zone, options = options }
end

local function update(widget, options)
  widget.options = options
  S.gvWritten = nil -- force GV rewrite under the new options
  checkWavs()
end

local function background(widget)
  local ok, err = pcall(tick, widget)
  if not ok then
    S.error = tostring(err)
    S.display = "AdjSel ERR"
    pcall(writeGv, widget, -100)
  end
end

local function refresh(widget, event, touchState)
  background(widget)
  local zone = widget.zone or { x = 0, y = 0, w = 200, h = 40 }
  if lcd and lcd.drawText then
    local color = (widget.options and widget.options.TxtColor) or WHITE or 0
    if S.guard and widget.options and widget.options.ActColor then
      color = widget.options.ActColor
    end
    local flags = color
    if zone.h >= 28 and MIDSIZE then flags = flags + MIDSIZE end
    lcd.drawText(zone.x + 4, zone.y + 4, S.display, flags)
  end
end

return {
  name = "AdjSel",
  options = {
    { "VoiceItem",     BOOL,  1 },
    { "VoiceValue",    BOOL,  1 },
    { "AnnounceDelay", VALUE, 150, 0, 2000 },
    { "EditSwitch",    SOURCE, 0 },
    { "SelectSwitch",  SOURCE, 0 },
    { "SettleDelay",   VALUE, 250, 0, 1000 },
    { "GvNo",          VALUE, 3, 1, 9 },
    { "TxtColor",      COLOR, WHITE },
    { "ActColor",      COLOR, GREEN },
  },
  create = create,
  update = update,
  refresh = refresh,
  background = background,
  -- exposed for the desktop test harness only
  _state = function() return S end,
  _tick = tick,
}
