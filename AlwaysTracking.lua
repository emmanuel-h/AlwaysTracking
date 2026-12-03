local addonName = ...

-- Gathering tracking by kind. The Forever client lists two ranks for herbs and ore, so a kind
-- groups the ranks. Any other tracking spell (hunter tracks, Sense Undead, ...) is chosen by its
-- spell ID, as the key "spell:<id>". Only one tracking can be on at a time.
local KINDS = {
  herbs    = { label = "Find Herbs",    spells = { [2383] = true, [8387] = true } },
  minerals = { label = "Find Minerals", spells = { [2580] = true, [8388] = true } },
  treasure = { label = "Find Treasure", spells = { [2481] = true } },
  fish     = { label = "Find Fish",     spells = { [43308] = true } },
}
local KIND_ORDER = { "herbs", "minerals", "treasure", "fish" }

local KIND_BY_SPELL, KIND_RANK = {}, {}
for rank, kind in ipairs(KIND_ORDER) do
  KIND_RANK[kind] = rank
  for spellID in pairs(KINDS[kind].spells) do KIND_BY_SPELL[spellID] = kind end
end

-- Account-wide settings. The tracking choice is per character, in AlwaysTrackingCharDB.
local DEFAULTS = {
  enabled = true,
  interval = 5,      -- minutes between checks
  rezDelay = 10,     -- seconds to wait after resurrection, time to buff up
  override = false,  -- also replace another tracking that is on
  verbose = true,    -- say so in chat when tracking is turned back on
  unlearned = false, -- also offer gathering tracking the character hasn't learned yet
  alternateEvery = 3,       -- seconds between switches when alternating two trackings
  alternateMounted = true,  -- alternate only while mounted or in a travel form
}

-- Druid travel forms count as mounted for alternating: Travel Form, Swift Flight Form, Flight Form.
local TRAVEL_FORMS = { [3] = true, [27] = true, [29] = true }

local RETRY = 2            -- seconds between retries while a check waits (combat, casting, cooldown)
local VERIFY = 1.5         -- seconds after SetTracking before checking that it took
local MISSES_TO_INPUT = 2  -- timed attempts that silently fail before moving to key press mode
local LOGIN_DELAY = 3
local FALLBACK_KEY = "herbs"

-- Blizzard's movement and click bindings. If the client refuses SetTracking from a timer, the
-- attempt waits for the next of these, where the player's own key press or click allows it.
local INPUT_FUNCTIONS = {
  "MoveForwardStart", "MoveBackwardStart", "StrafeLeftStart", "StrafeRightStart",
  "MoveAndSteerStart", "TurnLeftStart", "TurnRightStart", "JumpOrAscendStart",
  "TurnOrActionStart", "CameraOrSelectOrMoveStart",
}

local db, charDB
local ticker, retryTicker, alternateTicker
local pending = false    -- tracking is off and should be turned on as soon as nothing stops it
local applying = false   -- inside our own SetTracking call
local verifying = false  -- waiting to see whether the last call took
local inputMode = false  -- timed calls are refused: act on the player's next key press
local blocked = false    -- refused on key presses too: give up until /reload
local switching = false  -- the player just chose a tracking: replace the one that is on
local appliedKey         -- the choice the last SetTracking call was for
local waitingToLearn = false  -- the chosen tracking isn't known yet: check when spells change
local misses = 0
local resurrectedAt = -math.huge
local status = "starting"

local function Print(msg)
  DEFAULT_CHAT_FRAME:AddMessage("|cff33ff99Always Tracking|r: " .. msg)
end

local function IsSecret(value)
  return issecretvalue ~= nil and issecretvalue(value)
end

local function KeyForSpell(spellID)
  return KIND_BY_SPELL[spellID] or ("spell:" .. spellID)
end

local function SpellOf(key)
  return tonumber(key:match("^spell:(%d+)$"))
end

local function IsValidKey(key)
  return type(key) == "string" and (KINDS[key] ~= nil or SpellOf(key) ~= nil)
end

local function Label(key)
  if KINDS[key] then return KINDS[key].label end
  local spellID = SpellOf(key)
  local name = spellID and C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(spellID)
  return name or ("spell " .. tostring(spellID))
end

local function Matches(key, info)
  local kind = KINDS[key]
  if kind then return kind.spells[info.spellID] or info.name == kind.label end
  return info.spellID ~= nil and info.spellID == SpellOf(key)
end

-- Until a character picks a tracking, it keeps the first gathering kind it knows, so a miner
-- starts on Find Minerals. Hunter tracks and the like are only ever kept on by choice.
local function AutoKey()
  local best
  for index = 1, C_Minimap.GetNumTrackingTypes() do
    local info = C_Minimap.GetTrackingInfo(index)
    local kind = info and info.type == "spell" and KIND_BY_SPELL[info.spellID]
    if kind and (not best or KIND_RANK[kind] < KIND_RANK[best]) then best = kind end
  end
  return best or FALLBACK_KEY
end

local function CurrentKey()
  return charDB.tracker or AutoKey()
end

-- The second tracking when alternating: the character's choice, else the first gathering kind it
-- knows besides the main one, so a herbalist miner alternates herbs and ore without picking.
local function AlternateChoice()
  if charDB.alternateWith then return charDB.alternateWith end
  local main, best = CurrentKey(), nil
  for index = 1, C_Minimap.GetNumTrackingTypes() do
    local info = C_Minimap.GetTrackingInfo(index)
    local kind = info and info.type == "spell" and KIND_BY_SPELL[info.spellID]
    if kind and kind ~= main and (not best or KIND_RANK[kind] < KIND_RANK[best]) then best = kind end
  end
  return best
end

-- The tracking to alternate with, or nil when alternating is off or has no second tracking.
local function AlternateKey()
  if not charDB.alternate then return nil end
  local key = AlternateChoice()
  if key ~= CurrentKey() then return key end
end

-- Indices shift when the player learns or forgets a tracking spell, so every look starts afresh.
-- Returns the tracking for key (the main choice by default) and the one that is on.
local function ReadTracking(key)
  key = key or CurrentKey()
  local wanted, active
  for index = 1, C_Minimap.GetNumTrackingTypes() do
    local info = C_Minimap.GetTrackingInfo(index)
    if info and info.type == "spell" then
      info.index = index
      if not wanted and Matches(key, info) then wanted = info end
      if info.active then active = info end
    end
  end
  return wanted, active
end

-- The tracking a character can choose, one entry per key: the gathering kinds, then the other
-- tracking spells it knows, by name. With the unlearned option, every gathering kind is offered,
-- so a character can pick one before learning it.
local function TrackerChoices()
  local list, byKey = {}, {}
  for _, kind in ipairs(KIND_ORDER) do
    local choice = { key = kind, label = KINDS[kind].label, known = false }
    list[#list + 1], byKey[kind] = choice, choice
  end
  for index = 1, C_Minimap.GetNumTrackingTypes() do
    local info = C_Minimap.GetTrackingInfo(index)
    if info and info.type == "spell" and info.spellID then
      local key = KeyForSpell(info.spellID)
      if byKey[key] then
        byKey[key].known = true
      else
        local choice = { key = key, label = info.name or Label(key), known = true }
        list[#list + 1], byKey[key] = choice, choice
      end
    end
  end
  if not db.unlearned then
    for i = #list, 1, -1 do
      if not list[i].known then table.remove(list, i) end
    end
  end
  table.sort(list, function(a, b)
    local rankA, rankB = KIND_RANK[a.key] or math.huge, KIND_RANK[b.key] or math.huge
    if rankA ~= rankB then return rankA < rankB end
    return a.label < b.label
  end)
  return list
end

-- Some tracking only casts in a form, such as a druid's Track Humanoids in Cat Form.
local function IsUnusable(spellID)
  if not (C_Spell and C_Spell.IsSpellUsable) then return false end
  local usable, noMana = C_Spell.IsSpellUsable(spellID)
  if IsSecret(usable) then return false end
  return usable == false and not noMana
end

local function IsCasting()
  local casting, channeling = UnitCastingInfo("player"), UnitChannelInfo("player")
  return IsSecret(casting) or IsSecret(channeling) or casting ~= nil or channeling ~= nil
end

local function OnCooldown(spellID)
  if not (C_Spell and C_Spell.GetSpellCooldown) then return false end
  local cooldown = C_Spell.GetSpellCooldown(spellID)
  return cooldown and cooldown.isActive
end

local function InPvPInstance()
  local _, instanceType = IsInInstance()
  return instanceType == "pvp" or instanceType == "arena"
end

local function IsTravelling()
  if IsMounted() then return true end
  local form = GetShapeshiftFormID and GetShapeshiftFormID()
  return form ~= nil and TRAVEL_FORMS[form] == true
end

-- Why a tracking spell can't be cast right now. A lasting reason needs the player to change
-- something, or an event (zoning, resurrection) checks again; a passing one is retried until it
-- clears.
local function CastReason(info)
  if blocked then return "Blizzard blocks it until you /reload", true end
  if InPvPInstance() then return "in a battleground or arena", true end
  if UnitIsDeadOrGhost("player") then return "dead", true end
  if IsUnusable(info.spellID) then return (info.name or "it") .. " can't be cast right now", true end
  if GetTime() - resurrectedAt < db.rezDelay then return "just resurrected" end
  if InCombatLockdown() or UnitAffectingCombat("player") then return "in combat" end
  if UnitOnTaxi("player") then return "on a flight" end
  if IsCasting() then return "casting" end
  if OnCooldown(info.spellID) then return "on cooldown" end
end

-- Why the main tracking can't be turned on right now: CastReason, plus a tracking the player
-- doesn't know or another one that is on.
local function WaitReason(wanted, active)
  if not wanted then return "this character doesn't know " .. Label(CurrentKey()) .. " yet", true end
  if active and not db.override and not switching then return (active.name or "another tracking") .. " is on", true end
  return CastReason(wanted)
end

local function StopRetry()
  if retryTicker then retryTicker:Cancel() end
  retryTicker = nil
end

local Check

-- A choice made in the panel or with /at track takes effect at once, replacing the tracking
-- that is on. nil goes back to the automatic choice.
local function Choose(key)
  charDB.tracker = key
  switching = true
  Check("manual")
end

local function StartRetry()
  if not retryTicker and not inputMode then
    retryTicker = C_Timer.NewTicker(RETRY, function() Check("retry") end)
  end
end

local function OnInput()
  if pending then Check("input") end
end

local function EnterInputMode(line)
  inputMode = true
  StopRetry()
  for _, name in ipairs(INPUT_FUNCTIONS) do
    if _G[name] then hooksecurefunc(name, OnInput) end
  end
  Print(line)
end

local function Verify()
  verifying = false
  -- The player chose another tracking meanwhile: try that one, without counting a miss.
  if appliedKey ~= CurrentKey() then
    Check("retry")
    return
  end
  local wanted = ReadTracking()
  if wanted and wanted.active then
    if db.verbose then Print(Label(CurrentKey()) .. (switching and " turned on." or " turned back on.")) end
    pending, misses, switching = false, 0, false
    StopRetry()
    status = Label(CurrentKey()) .. " is on"
    return
  end
  if not inputMode and not blocked then
    misses = misses + 1
    if misses >= MISSES_TO_INPUT then
      EnterInputMode("Timed attempts don't take, so tracking now turns on with your next movement key or click.")
    else
      StartRetry()
    end
  end
end

-- The one place that calls SetTracking, so ADDON_ACTION_BLOCKED knows the call was ours.
local function SetTrackingTo(info)
  applying = true
  local ok, err = pcall(C_Minimap.SetTracking, info.index, true)
  applying = false
  if not ok then status = "error: " .. tostring(err) end
end

local function Apply(wanted)
  appliedKey = CurrentKey()
  SetTrackingTo(wanted)
  verifying = true
  C_Timer.After(VERIFY, Verify)
end

function Check(source)
  if applying or verifying then return end
  if not db.enabled then
    pending, switching = false, false
    StopRetry()
    status = "disabled"
    return
  end

  local wanted, active = ReadTracking()
  waitingToLearn = wanted == nil
  if wanted and wanted.active then
    pending, switching = false, false
    StopRetry()
    status = Label(CurrentKey()) .. " is on"
    return
  end

  -- The second tracking of an alternation is on: the alternation ticker switches back itself.
  local alternateKey = AlternateKey()
  if alternateKey and active and not switching and Matches(alternateKey, active) then
    pending = false
    StopRetry()
    status = "alternating with " .. Label(alternateKey)
    return
  end

  local reason, lasting = WaitReason(wanted, active)
  if lasting then
    -- A choice made before learning it still switches over once it is learned.
    pending, switching = false, switching and wanted == nil
    StopRetry()
    status = reason
    return
  end

  pending = true
  if reason then
    status = "waiting: " .. reason
    StartRetry()
    return
  end
  if inputMode and source ~= "input" and source ~= "manual" then
    status = "waiting for your next key press"
    return
  end

  status = "turning on " .. Label(CurrentKey())
  Apply(wanted)
end

local function StartTicker()
  if ticker then ticker:Cancel() end
  ticker = C_Timer.NewTicker(db.interval * 60, function() Check("timer") end)
end

-- Alternating: every few seconds while travelling, switch between the main tracking and the
-- second one. Once travelling stops, switch back to the main tracking and stay there. Leaves
-- things alone when no tracking is on (the regular check handles that) or when the player took
-- another tracking.
local function AlternateTick()
  if applying or verifying or not db.enabled or inputMode or blocked then return end
  local alternateKey = AlternateKey()
  if not alternateKey then return end
  local main, active = ReadTracking()
  local second = ReadTracking(alternateKey)
  if not (main and second and active) then return end
  local onMain, onSecond = Matches(CurrentKey(), active), Matches(alternateKey, active)
  if not (onMain or onSecond) then return end

  local travelling = IsTravelling() or not db.alternateMounted
  local target
  if travelling then
    target = onMain and second or main
  elseif onSecond then
    target = main
  else
    status = Label(CurrentKey()) .. " is on, alternating once mounted"
    return
  end
  local reason = CastReason(target)
  if reason then
    status = "alternating paused: " .. reason
    return
  end
  status = "alternating " .. Label(CurrentKey()) .. " and " .. Label(alternateKey)
  SetTrackingTo(target)
end

local function StartAlternating()
  if alternateTicker then alternateTicker:Cancel() end
  alternateTicker = nil
  if charDB.alternate then
    alternateTicker = C_Timer.NewTicker(db.alternateEvery, AlternateTick)
  end
end

-- Turning alternating off, or changing the second tracking, puts the main tracking back on
-- right away, even if the old second one is on.
local function ChangeAlternate()
  StartAlternating()
  switching = true
  Check("manual")
end

-- ADDON_ACTION_BLOCKED and ADDON_ACTION_FORBIDDEN fire inside the call they block.
local function OnBlocked(event, blockedAddon)
  if not applying or blockedAddon ~= addonName then return end
  local hint = event == "ADDON_ACTION_FORBIDDEN" and " Choose Ignore in Blizzard's warning." or ""
  if not inputMode then
    EnterInputMode("Blizzard blocked the timed check, so tracking now turns on with your next movement key or click." .. hint)
  elseif not blocked then
    blocked, pending = true, false
    StopRetry()
    Print("Blizzard blocks it on key presses too, so it stays off until you /reload." .. hint)
  end
end

local function InitDB()
  AlwaysTrackingDB = AlwaysTrackingDB or {}
  db = AlwaysTrackingDB
  for key, value in pairs(DEFAULTS) do
    if db[key] == nil then db[key] = value end
  end

  AlwaysTrackingCharDB = AlwaysTrackingCharDB or {}
  charDB = AlwaysTrackingCharDB
  -- Before 1.1 the choice was account-wide in db.tracker. A character with no choice of its own
  -- inherits it, unless it was the old default, which AutoKey now improves on.
  if charDB.tracker == nil and db.tracker ~= FALLBACK_KEY and IsValidKey(db.tracker) then
    charDB.tracker = db.tracker
  end
  if charDB.tracker ~= nil and not IsValidKey(charDB.tracker) then charDB.tracker = nil end
  if charDB.alternateWith ~= nil and not IsValidKey(charDB.alternateWith) then charDB.alternateWith = nil end
  charDB.alternate = charDB.alternate == true
end

-- Options panel, in the game's Options > AddOns. It is a frame of our own (a canvas category),
-- not a list of Blizzard settings: in this client, clicking an action button looks up one of
-- Blizzard's settings by walking every registered setting, and reading an addon's setting there
-- taints the click, so the game blocks the action (UseAction). The controls read and write db and
-- charDB directly, so the panel and the slash commands change the same saved values.
local settingsCategory, panel
local refreshers = {}  -- each redraws one control's value

local LEFT, CONTROL_X, ROW = 16, 260, 30
local y = 0

local function OnRefresh(fn)
  refreshers[#refreshers + 1] = fn
end

local function RefreshPanel()
  if not (panel and panel:IsShown()) then return end
  for _, fn in ipairs(refreshers) do fn() end
end

local function AddTooltip(region, name, tooltip)
  region:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(name)
    GameTooltip:AddLine(tooltip, 1, 1, 1, true)
    GameTooltip:Show()
  end)
  region:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

-- A row: its name on the left, its control at CONTROL_X. Hovering the row shows the tooltip.
local function AddRow(name, tooltip)
  local row = CreateFrame("Frame", nil, panel)
  row:SetPoint("TOPLEFT", LEFT, y)
  row:SetPoint("RIGHT", panel, "RIGHT", -LEFT, 0)
  row:SetHeight(ROW - 2)
  row:EnableMouse(true)
  local label = row:CreateFontString(nil, "ARTWORK", "GameFontNormal")
  label:SetPoint("LEFT", 16, 0)
  label:SetWidth(CONTROL_X - LEFT - 24)
  label:SetJustifyH("LEFT")
  label:SetText(name)
  AddTooltip(row, name, tooltip)
  y = y - ROW
  return row
end

local function AddCheckbox(name, tooltip, get, set)
  local row = AddRow(name, tooltip)
  local box = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
  box:SetSize(26, 26)
  box:SetPoint("LEFT", row, "LEFT", CONTROL_X - LEFT, 0)
  box:SetScript("OnClick", function(self)
    set(self:GetChecked() and true or false)
    RefreshPanel()
  end)
  AddTooltip(box, name, tooltip)
  OnRefresh(function() box:SetChecked(get() == true) end)
end

-- options() returns the choices as { value = ..., text = ... }, built each time the list opens.
local function AddDropdown(name, tooltip, options, get, set)
  local row = AddRow(name, tooltip)
  local dropdown = CreateFrame("DropdownButton", nil, row, "WowStyle1DropdownTemplate")
  dropdown:SetWidth(220)
  dropdown:SetPoint("LEFT", row, "LEFT", CONTROL_X - LEFT, 0)
  dropdown:SetupMenu(function(_, root)
    for _, option in ipairs(options()) do
      root:CreateRadio(option.text,
        function() return get() == option.value end,
        function()
          set(option.value)
          C_Timer.After(0, RefreshPanel)
        end)
    end
  end)
  OnRefresh(function() dropdown:GenerateMenu() end)
end

-- Whole steps of 1; unit is shown after the value, such as "min".
local function AddSlider(name, tooltip, minimum, maximum, unit, key, onChange)
  local row = AddRow(name, tooltip)
  local slider = CreateFrame("Frame", nil, row, "MinimalSliderWithSteppersTemplate")
  slider:SetWidth(220)
  slider:SetPoint("LEFT", row, "LEFT", CONTROL_X - LEFT, 0)
  local formatters = {
    [MinimalSliderWithSteppersMixin.Label.Right] = function(value) return value .. " " .. unit end,
  }
  local updating = false
  slider:RegisterCallback(MinimalSliderWithSteppersMixin.Event.OnValueChanged, function(_, value)
    if updating then return end
    value = math.floor(value + 0.5)
    if db[key] ~= value then
      db[key] = value
      if onChange then onChange() end
    end
  end, slider)
  OnRefresh(function()
    updating = true
    slider:Init(db[key], minimum, maximum, maximum - minimum, formatters)
    updating = false
  end)
end

-- Dropdown contents, built each time the dropdown opens, from the spells this character knows.
-- A current choice that isn't listed (a spell it forgot) is added, so the dropdown never shows a
-- blank.
local function ChoiceOptions(getCurrent)
  return function()
    local options, current, listed = {}, getCurrent(), false
    for _, choice in ipairs(TrackerChoices()) do
      options[#options + 1] = { value = choice.key, text = choice.known and choice.label or (choice.label .. " (not known)") }
      if choice.key == current then listed = true end
    end
    if current and not listed then
      options[#options + 1] = { value = current, text = Label(current) .. " (not known)" }
    end
    return options
  end
end

local function RegisterOptions()
  if not (Settings and Settings.RegisterCanvasLayoutCategory) then return end
  panel = CreateFrame("Frame")
  panel:Hide()

  local title = panel:CreateFontString(nil, "ARTWORK", "GameFontHighlightHuge")
  title:SetPoint("TOPLEFT", LEFT, -12)
  title:SetText("Always Tracking")
  y = -48

  local function Recheck() Check("manual") end

  AddCheckbox("Enabled", "Keep the chosen tracking on.",
    function() return db.enabled end,
    function(value) db.enabled = value; Recheck() end)
  AddDropdown("Tracking (This Character)",
    "Which tracking to keep on. Each character keeps its own choice; until you pick one, it keeps the first gathering tracking it knows.",
    ChoiceOptions(CurrentKey), CurrentKey, Choose)
  AddCheckbox("Offer Unlearned Tracking",
    "Also list Find Herbs, Find Minerals, Find Treasure and Find Fish when this character hasn't learned them. A choice it hasn't learned turns on as soon as it learns it.",
    function() return db.unlearned end,
    function(value) db.unlearned = value end)

  AddCheckbox("Alternate Tracking (This Character)",
    "Switch between this tracking and a second one every few seconds, so both show on the minimap, such as herbs and ore. Each switch is a spell cast and takes the global cooldown.",
    function() return charDB.alternate end,
    function(value) charDB.alternate = value; ChangeAlternate() end)
  AddDropdown("Alternate With",
    "The second tracking. Until you pick one, it is the next gathering tracking this character knows.",
    ChoiceOptions(AlternateChoice), AlternateChoice,
    function(value) charDB.alternateWith = value; ChangeAlternate() end)
  AddSlider("Switch Every", "Seconds between switches when alternating.", 2, 30, "sec", "alternateEvery", StartAlternating)
  AddCheckbox("Alternate Only While Mounted",
    "Alternate only while mounted or in a druid travel form. Otherwise the main tracking stays on.",
    function() return db.alternateMounted end,
    function(value) db.alternateMounted = value end)
  AddSlider("Check Every", "How often to check that the tracking is still on.", 1, 60, "min", "interval", StartTicker)
  AddSlider("Wait After Resurrection",
    "Time to buff up after a resurrection before the tracking cast takes the global cooldown.", 0, 120, "sec", "rezDelay")
  AddCheckbox("Replace Other Tracking", "Also turn the chosen tracking on when you picked another one yourself.",
    function() return db.override end,
    function(value) db.override = value; Recheck() end)
  AddCheckbox("Chat Message", "Say so in chat when the tracking is turned back on.",
    function() return db.verbose end,
    function(value) db.verbose = value end)

  panel:SetScript("OnShow", RefreshPanel)
  settingsCategory = Settings.RegisterCanvasLayoutCategory(panel, "Always Tracking")
  Settings.RegisterAddOnCategory(settingsCategory)
end

local waitingForCombat = false

-- The settings panel can't open in combat, so a request made then waits for it to end.
local function OpenOptions()
  if not settingsCategory then return end
  if InCombatLockdown() then
    Print("the options open after combat.")
    if not waitingForCombat then
      waitingForCombat = true
      EventUtil.RegisterOnceFrameEventAndCallback("PLAYER_REGEN_ENABLED", function()
        waitingForCombat = false
        OpenOptions()
      end)
    end
    return
  end
  Settings.OpenToCategory(settingsCategory:GetID())
end

-- Entry in the addon compartment at the top of the minimap, listed in the toc.
function AlwaysTracking_OnAddonCompartmentClick()
  OpenOptions()
end

function AlwaysTracking_OnAddonCompartmentEnter(_, button)
  GameTooltip:SetOwner(button, "ANCHOR_LEFT")
  GameTooltip:SetText("Always Tracking")
  GameTooltip:AddLine(db.enabled and Label(CurrentKey()) or "Disabled", 1, 1, 1)
  GameTooltip:AddLine(status, 0.8, 0.8, 0.8, true)
  GameTooltip:AddLine("Click to open the options.", 0, 1, 0)
  GameTooltip:Show()
end

function AlwaysTracking_OnAddonCompartmentLeave()
  GameTooltip:Hide()
end

local events = CreateFrame("Frame")
events:RegisterEvent("PLAYER_LOGIN")
events:SetScript("OnEvent", function(_, event, ...)
  if event == "PLAYER_LOGIN" then
    InitDB()
    StartTicker()
    StartAlternating()
    RegisterOptions()
    events:RegisterEvent("PLAYER_ENTERING_WORLD")
    events:RegisterEvent("PLAYER_ALIVE")
    events:RegisterEvent("PLAYER_UNGHOST")
    events:RegisterEvent("PLAYER_REGEN_ENABLED")
    events:RegisterEvent("UPDATE_SHAPESHIFT_FORM")
    events:RegisterEvent("SPELLS_CHANGED")
    events:RegisterEvent("ADDON_ACTION_BLOCKED")
    events:RegisterEvent("ADDON_ACTION_FORBIDDEN")
  elseif event == "PLAYER_ENTERING_WORLD" then
    C_Timer.After(LOGIN_DELAY, function() Check("login") end)
  elseif event == "PLAYER_ALIVE" or event == "PLAYER_UNGHOST" then
    -- PLAYER_ALIVE also fires on releasing the spirit, while still a ghost; PLAYER_UNGHOST follows.
    if not UnitIsDeadOrGhost("player") then
      resurrectedAt = GetTime()
      C_Timer.After(db.rezDelay, function() Check("resurrect") end)
    end
  elseif event == "PLAYER_REGEN_ENABLED" then
    if pending then Check("combat") end
  elseif event == "UPDATE_SHAPESHIFT_FORM" then
    -- A form can make the chosen tracking castable, such as Cat Form for Track Humanoids.
    Check("form")
  elseif event == "SPELLS_CHANGED" then
    -- Learning the chosen tracking, such as Find Minerals from a Mining trainer, turns it on.
    if waitingToLearn then Check("learned") end
  else
    OnBlocked(event, ...)
  end
end)

local function ChoiceLabels()
  local labels = {}
  for _, choice in ipairs(TrackerChoices()) do
    labels[#labels + 1] = choice.known and choice.label or (choice.label .. " (not known)")
  end
  return table.concat(labels, ", ")
end

local ALIASES = { herb = "herbs", ore = "minerals", mining = "minerals", herbalism = "herbs", fishing = "fish" }

-- Matches a gathering kind ("herbs", "ore") or part of a tracking's name ("beasts"), among the
-- choices offered.
local function FindTracker(text)
  local kind = KINDS[text] and text or ALIASES[text]
  for _, choice in ipairs(TrackerChoices()) do
    if choice.key == kind then return kind end
  end
  for _, choice in ipairs(TrackerChoices()) do
    if choice.label:lower():find(text, 1, true) then return choice.key end
  end
end

local function PrintStatus()
  Print(string.format("%s, tracking %s, check every %d min, %s.",
    db.enabled and "|cff00ff00on|r" or "|cffff0000off|r", Label(CurrentKey()), db.interval, status))
  if inputMode then Print("Timed checks are refused, so it acts on your next movement key or click.") end
  if db.override then Print("Override is on: it replaces another tracking that is on.") end
  local alternateKey = AlternateKey()
  if alternateKey then
    Print(string.format("Alternates with %s every %d sec%s.", Label(alternateKey), db.alternateEvery,
      db.alternateMounted and ", while mounted" or ""))
  elseif charDB.alternate then
    Print("Alternating is on, but there is no second tracking: /at alternate <name> picks one.")
  end
end

local function PrintHelp()
  Print("commands:")
  Print("  /at - status")
  Print("  /at options - open the options panel")
  Print("  /at on | off - turn the addon on or off")
  Print("  /at track <name> - this character's tracking, such as herbs, ore or beasts")
  Print("  /at track auto - go back to the first gathering tracking this character knows")
  Print("  /at alternate - toggle alternating with a second tracking, such as herbs and ore")
  Print("  /at alternate <name> - alternate with this tracking")
  Print("  /at interval <minutes> - how often to check (1-60)")
  Print("  /at rezdelay <seconds> - wait after resurrection before tracking (0-120)")
  Print("  /at now - check right away")
  Print("  /at override - also replace another tracking that is on")
  Print("  /at unlearned - toggle choosing gathering tracking this character hasn't learned yet")
  Print("  /at quiet - toggle the chat message when tracking is turned back on")
end

SLASH_ALWAYSTRACKING1 = "/alwaystracking"
SLASH_ALWAYSTRACKING2 = "/at"
SlashCmdList.ALWAYSTRACKING = function(input)
  local cmd, arg = strtrim(input or ""):lower():match("^(%S*)%s*(.-)$")
  if cmd == "" or cmd == "status" then
    PrintStatus()
  elseif cmd == "options" or cmd == "config" then
    OpenOptions()
  elseif cmd == "on" or cmd == "off" then
    db.enabled = cmd == "on"
    Check("manual")
    PrintStatus()
  elseif cmd == "track" or cmd == "tracker" then
    local key = arg ~= "" and arg ~= "auto" and FindTracker(arg)
    if arg == "auto" or key then
      Choose(key or nil)
      PrintStatus()
    else
      if arg ~= "" then Print("no tracking matches '" .. arg .. "'.") end
      Print("choose from: " .. ChoiceLabels() .. ".")
      if (KINDS[arg] or ALIASES[arg]) and not db.unlearned then
        Print("this character hasn't learned it; /at unlearned lets you choose it anyway.")
      end
    end
  elseif cmd == "alternate" or cmd == "alt" then
    if arg == "" then
      charDB.alternate = not charDB.alternate
    else
      local key = FindTracker(arg)
      if not key then
        Print("no tracking matches '" .. arg .. "'.")
        Print("choose from: " .. ChoiceLabels() .. ".")
        return
      end
      charDB.alternate, charDB.alternateWith = true, key
    end
    ChangeAlternate()
    if charDB.alternate then PrintStatus() else Print("alternating off.") end
  elseif cmd == "interval" then
    local minutes = tonumber(arg)
    if minutes and minutes >= 1 and minutes <= 60 then
      db.interval = math.floor(minutes)
      StartTicker()
      PrintStatus()
    else
      Print("the interval is a number of minutes from 1 to 60.")
    end
  elseif cmd == "rezdelay" then
    local seconds = tonumber(arg)
    if seconds and seconds >= 0 and seconds <= 120 then
      db.rezDelay = math.floor(seconds)
      Print("after resurrection, tracking waits " .. db.rezDelay .. " seconds.")
    else
      Print("the resurrection delay is a number of seconds from 0 to 120.")
    end
  elseif cmd == "now" then
    -- Typing the command is itself a key press, so this works even in key press mode.
    Check("manual")
    PrintStatus()
  elseif cmd == "override" then
    db.override = not db.override
    Check("manual")
    PrintStatus()
  elseif cmd == "unlearned" then
    db.unlearned = not db.unlearned
    Print(db.unlearned and "unlearned gathering tracking can be chosen." or "only learned tracking can be chosen.")
  elseif cmd == "quiet" then
    db.verbose = not db.verbose
    Print(db.verbose and "chat message on." or "chat message off.")
  else
    PrintHelp()
  end
end
