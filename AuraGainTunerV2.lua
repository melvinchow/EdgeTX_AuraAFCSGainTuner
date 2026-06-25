
-- Aura AFCS Gain Tuner
-- For Radiomaster TX16S MK2 (480x272) / MK3 (800x480), EdgeTX 2.10.6
-- Tool script: place at /SCRIPTS/TOOLS/AuraGainTuner.lua
--
-- Computes Effective Gain per axis = BaseGain x MasterMult x AxisMult
--   Master/Axis multiplier: channel -100% -> 0.00x, 0% -> 1.00x, +100% -> 2.00x
--   Effective Gain rounded UP to the nearest tenth.
-- Channel values are snapshotted on startup (paused). Toggle LIVE to update continuously.


-- SCRIPT VERSION 2 FIXES TOUCHSCREEN FUNCTIONS

-- ============================================================
-- Configuration / persistence
-- ============================================================
local CFG_DIR  = "/SCRIPTS/TOOLS/AuraGain" -- Currently not working.  Manually make your own folder.
local cfg = {
  chMaster = 8,   -- Master gain channel (shared by all axes)
  chPitch  = 11,  -- Pitch axis gain channel
  chRoll   = 12,  -- Roll axis gain channel
  chYaw    = 13,  -- Yaw axis gain channel
  basePitch = 45,
  baseRoll  = 22,
  baseYaw   = 25,
}

-- ============================================================
-- Palette (self-defined so we don't depend on theme constants)
-- ============================================================
local C_TITLEBG = lcd.RGB(0x14, 0x3C, 0x6E)  -- dark blue header
local C_TITLE   = lcd.RGB(0xFF, 0xFF, 0xFF)  -- header text
local C_SECOND  = lcd.RGB(0x9A, 0xA0, 0xA6)  -- muted grey (labels)
local C_FOCUS   = lcd.RGB(0x2E, 0x9E, 0xE6)  -- blue (re-read / selected)
local C_EDIT    = lcd.RGB(0xE6, 0x9A, 0x2E)  -- orange (edit mode)
local C_BAND    = lcd.RGB(0x20, 0x24, 0x2A)  -- subtle row band

local function modelKey()
  local info = model.getInfo()
  local name = info and info.name or "default"
  -- sanitize for filesystem
  name = string.gsub(name, "[^%w%-_]", "_")
  if name == "" then name = "default" end
  return name
end

local function cfgPath()
  return CFG_DIR .. "/" .. modelKey() .. ".cfg"
end

local function saveConfig()
  local f = io.open(cfgPath(), "w")
  if f == nil then return false end
  io.write(f,
    "chMaster="  .. cfg.chMaster  .. "\n" ..
    "chPitch="   .. cfg.chPitch   .. "\n" ..
    "chRoll="    .. cfg.chRoll    .. "\n" ..
    "chYaw="     .. cfg.chYaw      .. "\n" ..
    "basePitch=" .. cfg.basePitch .. "\n" ..
    "baseRoll="  .. cfg.baseRoll  .. "\n" ..
    "baseYaw="   .. cfg.baseYaw   .. "\n")
  io.close(f)
  return true
end

local function loadConfig()
  local f = io.open(cfgPath(), "r")
  if f == nil then
    -- no per-model config yet; write defaults
    saveConfig()
    return
  end
  local data = io.read(f, 4096)
  io.close(f)
  for key, val in string.gmatch(data, "(%w+)=([%-%d]+)") do
    local n = tonumber(val)
    if n ~= nil and cfg[key] ~= nil then
      cfg[key] = n
    end
  end
end

-- ============================================================
-- Math
-- ============================================================
-- Convert a channel number (1..32) to a multiplier in [0.00, 2.00]
local function chMultiplier(chNum)
  -- getValue("ch8") returns -1024..+1024 for -100%..+100%
  local raw = getValue("ch" .. chNum)
  if raw == nil then raw = 0 end
  local mult = raw / 1024 + 1   -- -1024 -> 0.0, 0 -> 1.0, +1024 -> 2.0
  if mult < 0 then mult = 0 end
  if mult > 2 then mult = 2 end
  return mult
end

-- round UP to nearest tenth
local function ceilTenth(v)
  return math.ceil(v * 10) / 10
end

-- ============================================================
-- State
-- ============================================================
local SCREEN_MAIN, SCREEN_CONFIG = 0, 1
local screen = SCREEN_MAIN
local live = false   -- false = paused (snapshot held), true = continuous

-- snapshot of multipliers (taken on startup and whenever paused refresh occurs)
local snap = { master = 1, pitch = 1, roll = 1, yaw = 1 }

local function takeSnapshot()
  snap.master = chMultiplier(cfg.chMaster)
  snap.pitch  = chMultiplier(cfg.chPitch)
  snap.roll   = chMultiplier(cfg.chRoll)
  snap.yaw    = chMultiplier(cfg.chYaw)
end

-- config editor field navigation
local cfgFields = {
  { label = "Master Ch", key = "chMaster",  min = 1,  max = 32  },
  { label = "Pitch Ch",  key = "chPitch",   min = 1,  max = 32  },
  { label = "Roll Ch",   key = "chRoll",    min = 1,  max = 32  },
  { label = "Yaw Ch",    key = "chYaw",     min = 1,  max = 32  },
  { label = "Pitch Base",key = "basePitch", min = 0,  max = 100 },
  { label = "Roll Base", key = "baseRoll",  min = 0,  max = 100 },
  { label = "Yaw Base",  key = "baseYaw",   min = 0,  max = 100 },
}
local cfgSel = 1
local cfgEdit = false

-- ============================================================
-- Layout (scales to LCD_W / LCD_H, so MK2 480x272 and MK3 800x480 both work)
-- ============================================================
local function S(v)
  -- scale factor relative to MK2 width
  return math.floor(v * LCD_W / 480 + 0.5)
end

-- touch hit-test
local function inRect(tx, ty, x, y, w, h)
  return tx ~= nil and ty ~= nil and tx >= x and tx <= x + w and ty >= y and ty <= y + h
end

-- Button rectangles (computed each draw, stored for hit-testing)
local btnToggle = {}
local btnSnap   = {}
local btnConfig = {}
local btnBack   = {}
local btnSave   = {}
local btnMinus  = {}
local btnPlus   = {}

-- ============================================================
-- Drawing: main table screen
-- ============================================================
local COL_TITLE = WHITE
local function drawMain()
  lcd.clear()
  lcd.drawFilledRectangle(0, 0, LCD_W, LCD_H, BLACK)

  -- Header
  lcd.drawFilledRectangle(0, 0, LCD_W, S(28), C_TITLEBG)
  lcd.drawText(S(8), S(6), "Aura AFCS Gain Tuner", C_TITLE)
  -- status pill
  local stTxt = live and "LIVE" or "PAUSED"
  local stCol = live and GREEN or YELLOW
  lcd.drawText(LCD_W - S(8), S(6), stTxt, stCol + RIGHT)

  -- Column headers
  local cols = { "Axis", "Base", "Master", "Axis x", "Effective" }
  -- column x positions (left edges), proportioned across width
  local cx = { S(8), S(96), S(168), S(258), S(348) }
  local headY = S(36)
  for i = 1, #cols do
    lcd.drawText(cx[i], headY, cols[i], C_SECOND + SMLSIZE)
  end
  lcd.drawLine(S(4), S(52), LCD_W - S(4), S(52), SOLID, C_SECOND)

  -- Rows
  local rows = {
    { name = "Pitch", base = cfg.basePitch, m = snap.master, a = snap.pitch },
    { name = "Roll",  base = cfg.baseRoll,  m = snap.master, a = snap.roll  },
    { name = "Yaw",   base = cfg.baseYaw,   m = snap.master, a = snap.yaw   },
  }
  local rowY = S(58)
  local rowH = S(34)
  for r = 1, #rows do
    local row = rows[r]
    local y = rowY + (r - 1) * rowH
    if r % 2 == 0 then
      lcd.drawFilledRectangle(S(4), y - S(2), LCD_W - S(8), rowH - S(2), C_BAND) -- subtle band
    end
    local eff = ceilTenth(row.base * row.m * row.a)
    lcd.drawText(cx[1], y + S(6), row.name, WHITE)
    lcd.drawText(cx[2], y + S(6), string.format("%d", row.base), WHITE)
    lcd.drawText(cx[3], y + S(6), string.format("%.2f", row.m), WHITE)
    lcd.drawText(cx[4], y + S(6), string.format("%.2f", row.a), WHITE)
    lcd.drawText(cx[5], y + S(6), string.format("%.1f", eff), GREEN + MIDSIZE)
  end

  -- Buttons row
  local by = LCD_H - S(34)
  local bh = S(28)
  btnToggle = { x = S(8),   y = by, w = S(120), h = bh }
  btnSnap   = { x = S(140), y = by, w = S(120), h = bh }
  btnConfig = { x = S(272), y = by, w = S(120), h = bh }

  local function drawBtn(b, label, col)
    lcd.drawFilledRectangle(b.x, b.y, b.w, b.h, col)
    lcd.drawText(b.x + b.w / 2, b.y + S(6), label, BLACK + CENTER)
  end
  drawBtn(btnToggle, live and "Pause" or "Go Live", live and YELLOW or GREEN)
  drawBtn(btnSnap, "Re-Read", C_FOCUS)
  drawBtn(btnConfig, "Config", C_SECOND)
end

-- ============================================================
-- Drawing: config screen
-- ============================================================
local function drawConfig()
  lcd.clear()
  lcd.drawFilledRectangle(0, 0, LCD_W, LCD_H, BLACK)
  lcd.drawFilledRectangle(0, 0, LCD_W, S(28), C_TITLEBG)
  lcd.drawText(S(8), S(6), "Config - " .. modelKey(), C_TITLE)

  local y0 = S(40)
  local lh = S(26)
  for i = 1, #cfgFields do
    local fld = cfgFields[i]
    local y = y0 + (i - 1) * lh
    local selected = (i == cfgSel)
    if selected then
      lcd.drawFilledRectangle(S(4), y - S(2), LCD_W - S(8), lh - S(2),
        cfgEdit and C_EDIT or C_FOCUS)
    end
    local txtCol = selected and BLACK or WHITE
    lcd.drawText(S(12), y + S(2), fld.label, txtCol)
    lcd.drawText(S(220), y + S(2), string.format("%d", cfg[fld.key]), txtCol)
  end

  -- +/- steppers on the selected row
  do
    local y = y0 + (cfgSel - 1) * lh
    local bw, bh2 = S(28), S(22)
    btnMinus = { x = S(290), y = y - S(2), w = bw, h = bh2 }
    btnPlus  = { x = S(330), y = y - S(2), w = bw, h = bh2 }
    lcd.drawFilledRectangle(btnMinus.x, btnMinus.y, btnMinus.w, btnMinus.h, C_FOCUS)
    lcd.drawText(btnMinus.x + btnMinus.w / 2, btnMinus.y + S(3), "-", BLACK + CENTER)
    lcd.drawFilledRectangle(btnPlus.x, btnPlus.y, btnPlus.w, btnPlus.h, C_FOCUS)
    lcd.drawText(btnPlus.x + btnPlus.w / 2, btnPlus.y + S(3), "+", BLACK + CENTER)
  end

  local by = LCD_H - S(34)
  local bh = S(28)
  btnSave = { x = S(8),   y = by, w = S(120), h = bh }
  btnBack = { x = S(140), y = by, w = S(120), h = bh }
  lcd.drawFilledRectangle(btnSave.x, btnSave.y, btnSave.w, btnSave.h, GREEN)
  lcd.drawText(btnSave.x + btnSave.w / 2, btnSave.y + S(6), "Save", BLACK + CENTER)
  lcd.drawFilledRectangle(btnBack.x, btnBack.y, btnBack.w, btnBack.h, C_SECOND)
  lcd.drawText(btnBack.x + btnBack.w / 2, btnBack.y + S(6), "Back", BLACK + CENTER)

  lcd.drawText(S(8), LCD_H - S(56),
    "Tap row to select.  +/- or scroll to change.  MDL=Save  RTN=Cancel", C_SECOND + SMLSIZE)
end

-- ============================================================
-- Input handling
-- ============================================================
local function clampField(i)
  local fld = cfgFields[i]
  if cfg[fld.key] < fld.min then cfg[fld.key] = fld.max end
  if cfg[fld.key] > fld.max then cfg[fld.key] = fld.min end
end

local function handleMain(event, tx, ty)
  -- touch buttons
  if inRect(tx, ty, btnToggle.x, btnToggle.y, btnToggle.w, btnToggle.h) then
    live = not live
    if not live then takeSnapshot() end  -- freeze current values when pausing
    return
  end
  if inRect(tx, ty, btnSnap.x, btnSnap.y, btnSnap.w, btnSnap.h) then
    takeSnapshot()
    return
  end
  if inRect(tx, ty, btnConfig.x, btnConfig.y, btnConfig.w, btnConfig.h) then
    screen = SCREEN_CONFIG
    return
  end
  -- key fallbacks
  if event == EVT_VIRTUAL_ENTER then
    live = not live
    if not live then takeSnapshot() end
  elseif event == EVT_VIRTUAL_MENU then
    screen = SCREEN_CONFIG
  end
end

local function handleConfig(event, tx, ty)
  -- touch handling
  if tx ~= nil then
    -- tap a field row: select only (do not toggle edit)
    local y0, lh = S(40), S(26)
    for i = 1, #cfgFields do
      local y = y0 + (i - 1) * lh
      if inRect(tx, ty, S(4), y - S(2), LCD_W - S(8), lh - S(2)) then
        cfgSel = i
      end
    end
    -- +/- steppers act on the currently selected field
    if inRect(tx, ty, btnMinus.x, btnMinus.y, btnMinus.w, btnMinus.h) then
      cfg[cfgFields[cfgSel].key] = cfg[cfgFields[cfgSel].key] - 1
      clampField(cfgSel)
    end
    if inRect(tx, ty, btnPlus.x, btnPlus.y, btnPlus.w, btnPlus.h) then
      cfg[cfgFields[cfgSel].key] = cfg[cfgFields[cfgSel].key] + 1
      clampField(cfgSel)
    end
    -- Save / Back
    if inRect(tx, ty, btnSave.x, btnSave.y, btnSave.w, btnSave.h) then
      saveConfig()
      takeSnapshot()
      screen = SCREEN_MAIN
      return
    end
    if inRect(tx, ty, btnBack.x, btnBack.y, btnBack.w, btnBack.h) then
      loadConfig()
      screen = SCREEN_MAIN
      return
    end
  end

  -- encoder / key navigation (unchanged)
  if event == EVT_VIRTUAL_NEXT then
    if cfgEdit then cfg[cfgFields[cfgSel].key] = cfg[cfgFields[cfgSel].key] + 1; clampField(cfgSel)
    else cfgSel = (cfgSel % #cfgFields) + 1 end
  elseif event == EVT_VIRTUAL_PREV then
    if cfgEdit then cfg[cfgFields[cfgSel].key] = cfg[cfgFields[cfgSel].key] - 1; clampField(cfgSel)
    else cfgSel = ((cfgSel - 2) % #cfgFields) + 1 end
  elseif event == EVT_VIRTUAL_ENTER then
    cfgEdit = not cfgEdit
  elseif event == EVT_VIRTUAL_MENU then
    saveConfig()
    takeSnapshot()
    screen = SCREEN_MAIN
  elseif event == EVT_VIRTUAL_EXIT then
    loadConfig()
    screen = SCREEN_MAIN
  end
end

-- ============================================================
-- Lifecycle
-- ============================================================
local function init()
  loadConfig()
  takeSnapshot()   -- auto-snapshot on startup, paused
  live = false
end

local function run(event, touchState)
  local startScreen = screen   -- snapshot screen before handlers run

  -- live mode keeps refreshing the snapshot every frame
  if live then takeSnapshot() end

  -- Touch coordinates come from touchState (passed in by the system),
  -- and only on a TAP event. touchState is nil for key events.
  local tx, ty
  if touchState ~= nil and event == EVT_TOUCH_TAP then
    tx, ty = touchState.x, touchState.y
  end

  if screen == SCREEN_MAIN then
    handleMain(event, tx, ty)
    drawMain()
  else
    handleConfig(event, tx, ty)
    drawConfig()
  end

  -- Only exit the tool if we STARTED this pass on the main screen.
  -- (Prevents RTN-in-config from cascading into a tool exit.)
  -- EXIT from main screen closes the tool
  if startScreen == SCREEN_MAIN and event == EVT_VIRTUAL_EXIT then
    saveConfig()
    return 2  -- exit tool
  end
  return 0
end

return { init = init, run = run }