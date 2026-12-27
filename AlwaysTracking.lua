local addonName, ns = ...
local L = ns.L

-- Gathering tracking by kind. The Forever client lists two ranks for herbs and ore, so a kind
-- groups the ranks; `spell` is the rank whose name the game shows for the kind, in the player's
-- language. Any other tracking spell (hunter tracks, Sense Undead, ...) is chosen by its spell ID,
-- as the key "spell:<id>". Only one tracking can be on at a time.
local KINDS = {
  herbs    = { label = "Find Herbs",    spell = 2383,  spells = { [2383] = true, [8387] = true } },
  minerals = { label = "Find Minerals", spell = 2580,  spells = { [2580] = true, [8388] = true } },
  treasure = { label = "Find Treasure", spell = 2481,  spells = { [2481] = true } },
  fish     = { label = "Find Fish",     spell = 43308, spells = { [43308] = true } },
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
  alternateUnlearned = false, -- the same, for the second tracking when alternating
  alternateEvery = 3,       -- seconds between switches when alternating two trackings
  alternateMounted = true,  -- alternate only while mounted or in a travel form
  language = "auto",        -- "auto" follows the game's language, else a code from ns.LANGUAGES
  restored = 0,             -- times the addon turned tracking back on, all characters together
  showCount = false,        -- show that count; it keeps counting while hidden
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
local switching = false  -- the player just chose a tracking (true) or changed form ("form"): replace the one that is on
local lastForm           -- the form (its spell ID) at the last form change, to see what changed
local appliedKey         -- the choice the last SetTracking call was for
local waitingToLearn = false  -- the chosen tracking isn't known yet: check when spells change
local misses = 0
local restoredThisSession = 0
local resurrectedAt = -math.huge
local status = L["starting"]

local function Print(msg)
  DEFAULT_CHAT_FRAME:AddMessage("|cff33ff99Always Tracking|r: " .. msg)
end

local function IsSecret(value)
  return issecretvalue ~= nil and issecretvalue(value)
end

local function SpellName(spellID)
  return C_Spell and C_Spell.GetSpellName and C_Spell.GetSpellName(spellID)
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

-- The name to show for a tracking: the game's own spell name, so it reads in the game's language.
-- When the addon is set to another language, gathering kinds use the addon's translation instead;
-- other spells only have the game's name.
local function Label(key)
  local kind = KINDS[key]
  if kind then
    if ns.LanguageDiffers() then return L[kind.label] end
    return SpellName(kind.spell) or L[kind.label]
  end
  local spellID = SpellOf(key)
  return spellID and SpellName(spellID) or L["spell %s"]:format(tostring(spellID))
end

-- By spell ID only, so it works whatever the game's language.
local function Matches(key, info)
  local kind = KINDS[key]
  if kind then return kind.spells[info.spellID] == true end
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

-- The form the player is in, as its spell ID, or nil when not in one.
local function FormSpell()
  local index = GetShapeshiftForm and GetShapeshiftForm()
  if not index or IsSecret(index) or index == 0 then return nil end
  local _, _, _, spellID = GetShapeshiftFormInfo(index)
  if IsSecret(spellID) then return nil end
  return spellID
end

-- The forms this character knows, in stance bar order.
local function KnownForms()
  local forms = {}
  for index = 1, GetNumShapeshiftForms and GetNumShapeshiftForms() or 0 do
    local _, _, _, spellID = GetShapeshiftFormInfo(index)
    if spellID and not IsSecret(spellID) then
      forms[#forms + 1] = { spellID = spellID, name = SpellName(spellID) or L["spell %s"]:format(spellID) }
    end
  end
  return forms
end

-- The character's own choice, the tracking it keeps outside forms with a tracking of their own.
local function MainKey()
  return charDB.tracker or AutoKey()
end

-- The tracking for a form (its spell ID, nil for no form): the form's own, else the main one.
local function KeyInForm(formSpell)
  return formSpell and charDB.forms[formSpell] or MainKey()
end

-- The tracking to keep on now. A druid can keep another one in a form, such as Track Humanoids
-- in Cat Form.
local function CurrentKey()
  return KeyInForm(FormSpell())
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
-- tracking spells it knows, by name. With includeUnlearned, every gathering kind is offered, so a
-- character can pick one before learning it.
local function TrackerChoices(includeUnlearned)
  local list, byKey = {}, {}
  for _, kind in ipairs(KIND_ORDER) do
    local choice = { key = kind, label = Label(kind), known = false }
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
  if not includeUnlearned then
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

local function ChoiceLabel(choice)
  return choice.known and choice.label or L["%s (not known)"]:format(choice.label)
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
  if blocked then return L["Blizzard blocks it until you /reload"], true end
  if InPvPInstance() then return L["in a battleground or arena"], true end
  if UnitIsDeadOrGhost("player") then return L["dead"], true end
  if IsUnusable(info.spellID) then return L["%s can't be cast right now"]:format(info.name or L["it"]), true end
  if GetTime() - resurrectedAt < db.rezDelay then return L["just resurrected"] end
  if InCombatLockdown() or UnitAffectingCombat("player") then return L["in combat"] end
  if UnitOnTaxi("player") then return L["on a flight"] end
  if IsCasting() then return L["casting"] end
  if OnCooldown(info.spellID) then return L["on cooldown"] end
end

-- Why the main tracking can't be turned on right now: CastReason, plus a tracking the player
-- doesn't know or another one that is on.
local function WaitReason(wanted, active)
  if not wanted then return L["this character doesn't know %s yet"]:format(Label(CurrentKey())), true end
  if active and not db.override and not switching then
    return L["%s is on"]:format(active.name or L["another tracking"]), true
  end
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

-- The tracking to keep on in a form (nil for the main tracking), from the panel or /at form.
local function ChooseForForm(formSpell, key)
  charDB.forms[formSpell] = key
  if FormSpell() == formSpell then
    switching = true
    Check("manual")
  end
end

-- Entering or leaving a form whose tracking differs replaces the tracking that is on.
local function OnFormChanged()
  local form = FormSpell()
  if form ~= lastForm then
    local before = KeyInForm(lastForm)
    lastForm = form
    if CurrentKey() ~= before then switching = switching or "form" end
  end
  Check("form")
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
    -- Count only the times tracking had gone off, not the player's own choices.
    if not switching then
      db.restored = db.restored + 1
      restoredThisSession = restoredThisSession + 1
    end
    -- No message for a form change: the player sees the form, and it would repeat at each one.
    if db.verbose and switching ~= "form" then
      local line
      if switching then
        line = L["%s turned on."]:format(Label(CurrentKey()))
      elseif not db.showCount then
        line = L["%s back on."]:format(Label(CurrentKey()))
      elseif db.restored == 1 then
        line = L["%s back on (first time)."]:format(Label(CurrentKey()))
      else
        line = L["%s back on (%d times)."]:format(Label(CurrentKey()), db.restored)
      end
      Print(line)
    end
    pending, misses, switching = false, 0, false
    StopRetry()
    status = L["%s is on"]:format(Label(CurrentKey()))
    return
  end
  if not inputMode and not blocked then
    misses = misses + 1
    if misses >= MISSES_TO_INPUT then
      EnterInputMode(L["Timed attempts don't take, so tracking now turns on with your next movement key or click."])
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
  if not ok then status = L["error: %s"]:format(tostring(err)) end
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
    status = L["disabled"]
    return
  end

  local wanted, active = ReadTracking()
  waitingToLearn = wanted == nil
  if wanted and wanted.active then
    pending, switching = false, false
    StopRetry()
    status = L["%s is on"]:format(Label(CurrentKey()))
    return
  end

  -- The second tracking of an alternation is on: the alternation ticker switches back itself.
  local alternateKey = AlternateKey()
  if alternateKey and active and not switching and Matches(alternateKey, active) then
    pending = false
    StopRetry()
    status = L["alternating with %s"]:format(Label(alternateKey))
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
    status = L["waiting: %s"]:format(reason)
    StartRetry()
    return
  end
  if inputMode and source ~= "input" and source ~= "manual" then
    status = L["waiting for your next key press"]
    return
  end

  status = L["turning on %s"]:format(Label(CurrentKey()))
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
    status = L["%s is on, alternating once mounted"]:format(Label(CurrentKey()))
    return
  end
  local reason = CastReason(target)
  if reason then
    status = L["alternating paused: %s"]:format(reason)
    return
  end
  status = L["alternating %s and %s"]:format(Label(CurrentKey()), Label(alternateKey))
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
  local hint = event == "ADDON_ACTION_FORBIDDEN" and (" " .. L["Choose Ignore in Blizzard's warning."]) or ""
  if not inputMode then
    EnterInputMode(L["Blizzard blocked the timed check, so tracking now turns on with your next movement key or click."] .. hint)
  elseif not blocked then
    blocked, pending = true, false
    StopRetry()
    Print(L["Blizzard blocks it on key presses too, so it stays off until you /reload."] .. hint)
  end
end

local function LanguageName(code)
  for _, language in ipairs(ns.LANGUAGES) do
    if language.code == code then return language.name end
  end
end

local function InitDB()
  AlwaysTrackingDB = AlwaysTrackingDB or {}
  db = AlwaysTrackingDB
  for key, value in pairs(DEFAULTS) do
    if db[key] == nil then db[key] = value end
  end
  if db.language ~= "auto" and not LanguageName(db.language) then db.language = "auto" end
  ns.SetLanguage(db.language)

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
  if type(charDB.forms) ~= "table" then charDB.forms = {} end
  for formSpell, key in pairs(charDB.forms) do
    if type(formSpell) ~= "number" or not IsValidKey(key) then charDB.forms[formSpell] = nil end
  end
  if type(db.restored) ~= "number" then db.restored = 0 end
end

-- How many times the addon turned tracking back on, for the tooltip, the panel and /at.
local function RestoredText()
  local total = db.restored
  if total == 0 then return L["Hasn't needed to turn your tracking back on yet."] end
  local text = total == 1 and L["Turned your tracking back on once"]
    or L["Turned your tracking back on %d times"]:format(total)
  if restoredThisSession > 0 and restoredThisSession < total then
    text = text .. " " .. L["(%d this session)"]:format(restoredThisSession)
  end
  return text .. "."
end

-- The same count, short, for the end of the /at status line; nothing before the first time.
local function ShortRestoredText()
  local total = db.restored
  if total == 0 or not db.showCount then return "" end
  return " " .. (total == 1 and L["Back on once."] or L["Back on %d times."]:format(total))
end

-- Options panel, in the game's Options > AddOns. It is a frame of our own (a canvas category),
-- not a list of Blizzard settings: in this client, clicking an action button looks up one of
-- Blizzard's settings by walking every registered setting, and reading an addon's setting there
-- taints the click, so the game blocks the action (UseAction). The controls read and write db and
-- charDB directly, so the panel and the slash commands change the same saved values.
-- The controls sit on content, inside a scroll frame, so they stay reachable in a small window.
local settingsCategory, panel, content
local refreshers = {}  -- each redraws one control's text and value, in the language in use

-- Spacing is tight enough that a druid's five sections fit the options window without scrolling.
local LEFT, CONTROL_X, ROW = 16, 260, 28
local y = 0

local function OnRefresh(fn)
  refreshers[#refreshers + 1] = fn
end

local function RefreshPanel()
  if not (panel and panel:IsShown()) then return end
  for _, fn in ipairs(refreshers) do fn() end
end

local function AddTooltip(region, nameKey, tooltipKey)
  region:SetScript("OnEnter", function(self)
    GameTooltip:SetOwner(self, "ANCHOR_RIGHT")
    GameTooltip:SetText(L[nameKey])
    GameTooltip:AddLine(L[tooltipKey], 1, 1, 1, true)
    GameTooltip:Show()
  end)
  region:SetScript("OnLeave", function() GameTooltip:Hide() end)
end

-- A section title with a line under it.
local function AddHeader(nameKey)
  y = y - 6
  local text = content:CreateFontString(nil, "ARTWORK", "GameFontHighlightLarge")
  text:SetPoint("TOPLEFT", LEFT, y)
  local line = content:CreateTexture(nil, "ARTWORK")
  line:SetColorTexture(1, 1, 1, 0.15)
  line:SetHeight(1)
  line:SetPoint("TOPLEFT", text, "BOTTOMLEFT", 0, -5)
  line:SetPoint("RIGHT", content, "RIGHT", -LEFT, 0)
  OnRefresh(function() text:SetText(L[nameKey]) end)
  y = y - 30
end

-- A row: its name on the left, its control at CONTROL_X. Hovering the row shows the tooltip.
local function AddRow(nameKey, tooltipKey)
  local row = CreateFrame("Frame", nil, content)
  row:SetPoint("TOPLEFT", LEFT, y)
  row:SetPoint("RIGHT", content, "RIGHT", -LEFT, 0)
  row:SetHeight(ROW - 2)
  row:EnableMouse(true)
  local label = row:CreateFontString(nil, "ARTWORK", "GameFontNormal")
  label:SetPoint("LEFT", 16, 0)
  label:SetWidth(CONTROL_X - LEFT - 24)
  label:SetJustifyH("LEFT")
  AddTooltip(row, nameKey, tooltipKey)
  OnRefresh(function() label:SetText(L[nameKey]) end)
  y = y - ROW
  row.label = label
  return row
end

-- Greys out rows while isEnabled() is false: their controls stop responding and their texts turn
-- grey. The tooltips still show. Call it after adding the controls, so it refreshes after them.
local function EnableWhen(isEnabled, texts, controls)
  local colors = {}
  for i, text in ipairs(texts) do colors[i] = { text:GetTextColor() } end
  OnRefresh(function()
    local enabled = isEnabled() == true
    for i, text in ipairs(texts) do
      if enabled then
        text:SetTextColor(unpack(colors[i]))
      else
        text:SetTextColor(0.5, 0.5, 0.5)
      end
    end
    for _, control in ipairs(controls) do control:SetEnabled(enabled) end
  end)
end

local function AddCheckbox(nameKey, tooltipKey, get, set)
  local row = AddRow(nameKey, tooltipKey)
  local box = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
  box:SetSize(26, 26)
  box:SetPoint("LEFT", row, "LEFT", CONTROL_X - LEFT, 0)
  box:SetMotionScriptsWhileDisabled(true)  -- keep the tooltip when greyed out
  box:SetScript("OnClick", function(self)
    set(self:GetChecked() and true or false)
    RefreshPanel()
  end)
  AddTooltip(box, nameKey, tooltipKey)
  OnRefresh(function() box:SetChecked(get() == true) end)
  return row, box
end

-- options() returns the choices as { value = ..., text = ... }, built each time the list opens.
-- No left and right arrows: stepping through spells one at a time would cast each in turn.
local function AddDropdown(nameKey, tooltipKey, options, get, set)
  local row = AddRow(nameKey, tooltipKey)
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
  return row, dropdown
end

-- The "Unlearned" box to the right of a tracking dropdown; key is the db flag it toggles.
local function AddUnlearnedBox(row, dropdown, key)
  local box = CreateFrame("CheckButton", nil, row, "UICheckButtonTemplate")
  box:SetSize(24, 24)
  box:SetPoint("LEFT", dropdown, "RIGHT", 10, 0)
  box:SetMotionScriptsWhileDisabled(true)  -- keep the tooltip when greyed out
  local label = box.Text or box.text or box:CreateFontString(nil, "ARTWORK", "GameFontHighlightSmall")
  label:ClearAllPoints()
  label:SetPoint("LEFT", box, "RIGHT", 2, 0)
  box:SetScript("OnClick", function(self)
    db[key] = self:GetChecked() and true or false
    RefreshPanel()
  end)
  AddTooltip(box, "Unlearned",
    "Also list the gathering tracking (herbs, minerals, treasure, fish) this character hasn't learned yet. A choice it hasn't learned turns on as soon as it learns it.")
  OnRefresh(function()
    label:SetText(L["Unlearned"])
    box:SetChecked(db[key] == true)
  end)
  return box, label
end

-- unitKey is a format such as "%d min". Whole steps of 1.
local function AddSlider(nameKey, tooltipKey, minimum, maximum, unitKey, key, onChange)
  local row = AddRow(nameKey, tooltipKey)
  local slider = CreateFrame("Frame", nil, row, "MinimalSliderWithSteppersTemplate")
  slider:SetWidth(220)
  slider:SetPoint("LEFT", row, "LEFT", CONTROL_X - LEFT, 0)
  local formatters = {
    [MinimalSliderWithSteppersMixin.Label.Right] = function(value) return L[unitKey]:format(value) end,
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
  return row, slider
end

local function SetLanguage(code)
  db.language = code
  ns.SetLanguage(code)
  RefreshPanel()
end

local function LanguageOptions()
  local options = { { value = "auto", text = L["Game Language"] } }
  for _, language in ipairs(ns.LANGUAGES) do
    options[#options + 1] = { value = language.code, text = language.name }
  end
  return options
end

-- The tracking choices for a dropdown, from the spells this character knows (plus unlearned
-- gathering tracking when its box is ticked). A current choice that isn't listed (a spell it
-- forgot) is added, so the dropdown never shows a blank.
local function ChoiceOptions(getCurrent, unlearnedKey)
  return function()
    local options, current, listed = {}, getCurrent(), false
    for _, choice in ipairs(TrackerChoices(db[unlearnedKey])) do
      options[#options + 1] = { value = choice.key, text = ChoiceLabel(choice) }
      if choice.key == current then listed = true end
    end
    if current and not listed then
      options[#options + 1] = { value = current, text = L["%s (not known)"]:format(Label(current)) }
    end
    return options
  end
end

-- Druids get a section to keep another tracking on in each form. The form list starts on the
-- current form, else the first one.
local selectedForm

local function SelectedForm()
  local forms = KnownForms()
  for _, form in ipairs(forms) do
    if form.spellID == selectedForm then return selectedForm end
  end
  selectedForm = FormSpell() or (forms[1] and forms[1].spellID)
  return selectedForm
end

local MAIN = "main"  -- the form tracking dropdown's value for "keep the main tracking"

local function FormOptions()
  local options = {}
  for _, form in ipairs(KnownForms()) do
    options[#options + 1] = { value = form.spellID, text = form.name }
  end
  return options
end

local function FormKey()
  local form = SelectedForm()
  return form and charDB.forms[form] or MAIN
end

local function AddFormSection()
  AddHeader("Druid Forms")
  local _, formDropdown = AddDropdown("Form",
    "The form to choose a tracking for. It starts on the form you are in.",
    FormOptions, SelectedForm, function(value) selectedForm = value end)

  local choices = ChoiceOptions(function()
    local form = SelectedForm()
    return form and charDB.forms[form]
  end, "unlearned")
  local function TrackingOptions()
    local options = { { value = MAIN, text = L["Main Tracking"] } }
    for _, option in ipairs(choices()) do options[#options + 1] = option end
    return options
  end
  local _, trackingDropdown = AddDropdown("Tracking in This Form",
    "The tracking to keep on in this form, such as Track Humanoids in Cat Form. Main Tracking keeps this character's tracking from the Tracking section.",
    TrackingOptions, FormKey,
    function(value)
      local form = SelectedForm()
      if form then ChooseForForm(form, value ~= MAIN and value or nil) end
    end)

  OnRefresh(function()
    if formDropdown.SetDefaultText then
      formDropdown:SetDefaultText(L["No forms yet"])
      formDropdown:GenerateMenu()
    end
    trackingDropdown:SetEnabled(SelectedForm() ~= nil)
  end)
end

local SCROLL_STEP = 40  -- pixels per mouse wheel notch

-- A scroll frame filling the panel, holding content. The scroll bar shows only when the options
-- are taller than the window; the mouse wheel scrolls them too. If the client lacks Blizzard's
-- scroll bar, the mouse wheel still works.
local function AddScrollFrame()
  local scroll = CreateFrame("ScrollFrame", nil, panel)
  scroll:SetPoint("TOPLEFT", 0, -4)
  scroll:SetPoint("BOTTOMRIGHT", -20, 4)
  content = CreateFrame("Frame", nil, scroll)
  content:SetSize(1, 1)
  scroll:SetScrollChild(content)
  scroll:SetScript("OnSizeChanged", function(_, width) content:SetWidth(width) end)

  local ok, bar = pcall(CreateFrame, "EventFrame", nil, panel, "MinimalScrollBar")
  if ok and bar and bar.SetScrollPercentage and ScrollUtil and ScrollUtil.InitScrollFrameWithScrollBar then
    bar:SetPoint("TOPRIGHT", -6, -8)
    bar:SetPoint("BOTTOMRIGHT", -6, 8)
    ScrollUtil.InitScrollFrameWithScrollBar(scroll, bar)
    scroll:HookScript("OnScrollRangeChanged", function(self)
      bar:SetShown(self:GetVerticalScrollRange() > 0)
    end)
  elseif ok and bar then
    bar:Hide()
  end
  if not scroll:GetScript("OnMouseWheel") then
    scroll:EnableMouseWheel(true)
    scroll:SetScript("OnMouseWheel", function(self, delta)
      local value = self:GetVerticalScroll() - delta * SCROLL_STEP
      self:SetVerticalScroll(math.max(0, math.min(self:GetVerticalScrollRange(), value)))
    end)
  end
end

local function RegisterOptions()
  if not (Settings and Settings.RegisterCanvasLayoutCategory) then return end
  panel = CreateFrame("Frame")
  panel:Hide()
  AddScrollFrame()

  local title = content:CreateFontString(nil, "ARTWORK", "GameFontHighlightHuge")
  title:SetPoint("TOPLEFT", LEFT, -12)
  title:SetText("Always Tracking")
  local restored = content:CreateFontString(nil, "ARTWORK", "GameFontNormal")
  restored:SetPoint("LEFT", title, "RIGHT", 16, 0)
  restored:SetPoint("RIGHT", content, "RIGHT", -LEFT, 0)
  restored:SetJustifyH("LEFT")
  OnRefresh(function() restored:SetText(db.showCount and RestoredText() or "") end)
  y = -38

  AddHeader("Tracking")
  AddCheckbox("Enabled", "Keep the chosen tracking on.",
    function() return db.enabled end,
    function(value) db.enabled = value; Check("manual") end)
  local row, dropdown = AddDropdown("Tracking (This Character)",
    "Which tracking to keep on. Each character keeps its own choice; until you pick one, it keeps the first gathering tracking it knows.",
    ChoiceOptions(MainKey, "unlearned"), MainKey, Choose)
  AddUnlearnedBox(row, dropdown, "unlearned")

  AddHeader("Checks")
  AddSlider("Check Every", "How often to check that the tracking is still on.", 1, 60, "%d min", "interval", StartTicker)
  AddSlider("Wait After Resurrection",
    "Time to buff up after a resurrection before the tracking cast takes the global cooldown.", 0, 120, "%d sec", "rezDelay")
  AddCheckbox("Replace Other Tracking", "Also turn the chosen tracking on when you picked another one yourself.",
    function() return db.override end,
    function(value) db.override = value; Check("manual") end)

  AddHeader("Alternating")
  AddCheckbox("Alternate (This Character)",
    "Switch between this tracking and a second one every few seconds, so both show on the minimap, such as herbs and ore. Each switch is a spell cast and takes the global cooldown.",
    function() return charDB.alternate end,
    function(value) charDB.alternate = value; ChangeAlternate() end)
  row, dropdown = AddDropdown("Alternate With",
    "The second tracking. Until you pick one, it is the next gathering tracking this character knows.",
    ChoiceOptions(AlternateChoice, "alternateUnlearned"), AlternateChoice,
    function(value) charDB.alternateWith = value; ChangeAlternate() end)
  local unlearnedBox, unlearnedLabel = AddUnlearnedBox(row, dropdown, "alternateUnlearned")
  local everyRow, everySlider = AddSlider("Switch Every", "Seconds between switches when alternating.", 2, 30, "%d sec", "alternateEvery", StartAlternating)
  local mountedRow, mountedBox = AddCheckbox("Only While Mounted", "Alternate only while mounted or in a druid travel form. Otherwise the main tracking stays on.",
    function() return db.alternateMounted end,
    function(value) db.alternateMounted = value end)
  EnableWhen(function() return charDB.alternate end,
    { row.label, unlearnedLabel, everyRow.label, mountedRow.label },
    { dropdown, unlearnedBox, everySlider, mountedBox })

  local _, class = UnitClass("player")
  if class == "DRUID" then AddFormSection() end

  AddHeader("Display")
  AddDropdown("Language",
    "The language of the options, messages and help. Names of other tracking spells, such as hunter tracks, always come from the game.",
    LanguageOptions, function() return db.language end, SetLanguage)
  AddCheckbox("Chat Message", "Say so in chat when the tracking is turned back on.",
    function() return db.verbose end,
    function(value) db.verbose = value end)
  AddCheckbox("Show Count",
    "Show how many times the addon turned your tracking back on: in the chat message, the tooltip, the top of the options and /at.",
    function() return db.showCount end,
    function(value) db.showCount = value end)

  content:SetHeight(-y + 12)
  panel:SetScript("OnShow", RefreshPanel)
  settingsCategory = Settings.RegisterCanvasLayoutCategory(panel, "Always Tracking")
  Settings.RegisterAddOnCategory(settingsCategory)
end

local waitingForCombat = false

-- The settings panel can't open in combat, so a request made then waits for it to end.
local function OpenOptions()
  if not settingsCategory then return end
  if InCombatLockdown() then
    Print(L["the options open after combat."])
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
  GameTooltip:AddLine(db.enabled and Label(CurrentKey()) or L["Disabled"], 1, 1, 1)
  GameTooltip:AddLine(status, 0.8, 0.8, 0.8, true)
  if db.showCount then GameTooltip:AddLine(RestoredText(), 1, 0.82, 0, true) end
  GameTooltip:AddLine(L["Click to open the options."], 0, 1, 0)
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
    lastForm = FormSpell()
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
    -- A form can have its own tracking, or make the chosen one castable, such as Cat Form for
    -- Track Humanoids.
    OnFormChanged()
  elseif event == "SPELLS_CHANGED" then
    -- Learning the chosen tracking, such as Find Minerals from a Mining trainer, turns it on.
    if waitingToLearn then Check("learned") end
  else
    OnBlocked(event, ...)
  end
end)

local function ChoiceLabels(includeUnlearned)
  local labels = {}
  for _, choice in ipairs(TrackerChoices(includeUnlearned)) do
    labels[#labels + 1] = ChoiceLabel(choice)
  end
  return table.concat(labels, ", ")
end

-- English words for the gathering kinds, plus the ones Locales.lua adds for the player's language.
local ALIASES = { herb = "herbs", ore = "minerals", mining = "minerals", herbalism = "herbs", fishing = "fish" }
for word, kind in pairs(ns.ALIASES or {}) do ALIASES[word] = kind end

-- Matches a gathering kind ("herbs", "ore") or part of a tracking's name ("beasts"), among the
-- choices offered.
local function FindTracker(text, includeUnlearned)
  local choices = TrackerChoices(includeUnlearned)
  local kind = KINDS[text] and text or ALIASES[text]
  for _, choice in ipairs(choices) do
    if choice.key == kind then return kind end
  end
  for _, choice in ipairs(choices) do
    if choice.label:lower():find(text, 1, true) then return choice.key end
  end
end

-- unlearnedCommand is the command that lets this list include unlearned gathering tracking.
local function PrintNoMatch(arg, includeUnlearned, unlearnedCommand)
  Print(L["no tracking matches '%s'."]:format(arg))
  Print(L["choose from: %s."]:format(ChoiceLabels(includeUnlearned)))
  if (KINDS[arg] or ALIASES[arg]) and not includeUnlearned then
    Print(L["this character hasn't learned it; %s lets you choose it anyway."]:format(unlearnedCommand))
  end
end

local function FormLine(form)
  local key = charDB.forms[form.spellID]
  return L["%s: %s"]:format(form.name, key and Label(key) or L["Main Tracking"])
end

-- /at form lists the forms with a tracking of their own; /at form <form> [<name> | main] shows
-- or sets one. The form is matched by part of its name, such as "cat".
local function FormCommand(arg)
  local forms = KnownForms()
  if arg == "" then
    local lines = {}
    for _, form in ipairs(forms) do
      if charDB.forms[form.spellID] then lines[#lines + 1] = FormLine(form) end
    end
    Print(#lines > 0 and L["form tracking: %s."]:format(table.concat(lines, ", "))
      or L["no form has its own tracking."])
    return
  end
  local word, rest = arg:match("^(%S+)%s*(.-)$")
  local form
  for _, candidate in ipairs(forms) do
    if candidate.name:lower():find(word, 1, true) then
      form = candidate
      break
    end
  end
  if not form then
    Print(L["no form matches '%s'."]:format(word))
    local names = {}
    for _, candidate in ipairs(forms) do names[#names + 1] = candidate.name end
    if #names > 0 then Print(L["choose from: %s."]:format(table.concat(names, ", "))) end
    return
  end
  if rest == "main" or rest == "auto" then
    ChooseForForm(form.spellID, nil)
  elseif rest ~= "" then
    local key = FindTracker(rest, db.unlearned)
    if not key then
      PrintNoMatch(rest, db.unlearned, "/at unlearned")
      return
    end
    ChooseForForm(form.spellID, key)
  end
  Print(FormLine(form) .. ".")
end

local function PrintStatus()
  Print(L["%s, tracking %s, check every %d min, %s."]:format(
    db.enabled and ("|cff00ff00" .. L["on"] .. "|r") or ("|cffff0000" .. L["off"] .. "|r"),
    Label(CurrentKey()), db.interval, status) .. ShortRestoredText())
  if inputMode then Print(L["Timed checks are refused, so it acts on your next movement key or click."]) end
  if db.override then Print(L["Override is on: it replaces another tracking that is on."]) end
  local alternateKey = AlternateKey()
  if alternateKey then
    Print((db.alternateMounted and L["Alternates with %s every %d sec, while mounted."]
      or L["Alternates with %s every %d sec."]):format(Label(alternateKey), db.alternateEvery))
  elseif charDB.alternate then
    Print(L["Alternating is on, but there is no second tracking: /at alternate <name> picks one."])
  end
end

local function PrintHelp()
  Print(L["commands:"])
  Print("  /at - " .. L["status"])
  Print("  /at options - " .. L["open the options panel"])
  Print("  /at on | off - " .. L["turn the addon on or off"])
  Print("  /at track <name> - " .. L["this character's tracking, such as herbs, ore or beasts"])
  Print("  /at track auto - " .. L["go back to the first gathering tracking this character knows"])
  Print("  /at form <form> <name | main> - " .. L["the tracking to keep on in a form, such as /at form cat humanoids"])
  Print("  /at alternate - " .. L["toggle alternating with a second tracking, such as herbs and ore"])
  Print("  /at alternate <name> - " .. L["alternate with this tracking"])
  Print("  /at interval <minutes> - " .. L["how often to check (1-60)"])
  Print("  /at rezdelay <seconds> - " .. L["wait after resurrection before tracking (0-120)"])
  Print("  /at now - " .. L["check right away"])
  Print("  /at override - " .. L["also replace another tracking that is on"])
  Print("  /at unlearned - " .. L["toggle choosing gathering tracking this character hasn't learned yet"])
  Print("  /at unlearned alternate - " .. L["the same, for the second tracking"])
  Print("  /at language auto | en | fr | de | es | pt | ru - " .. L["the addon's language"])
  Print("  /at quiet - " .. L["toggle the chat message when tracking is turned back on"])
  Print("  /at count - " .. L["toggle showing how many times tracking was turned back on"])
end

-- /at language accepts a short code or the locale code.
local LANGUAGE_WORDS = {
  en = "enUS", fr = "frFR", de = "deDE", es = "esES", pt = "ptBR", ru = "ruRU",
  enus = "enUS", frfr = "frFR", dede = "deDE", eses = "esES", esmx = "esES", ptpt = "ptBR", ptbr = "ptBR", ruru = "ruRU",
}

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
    local key = arg ~= "" and arg ~= "auto" and FindTracker(arg, db.unlearned)
    if arg == "auto" or key then
      Choose(key or nil)
      PrintStatus()
    elseif arg == "" then
      Print(L["choose from: %s."]:format(ChoiceLabels(db.unlearned)))
    else
      PrintNoMatch(arg, db.unlearned, "/at unlearned")
    end
  elseif cmd == "form" then
    FormCommand(arg)
  elseif cmd == "alternate" or cmd == "alt" then
    if arg == "" then
      charDB.alternate = not charDB.alternate
    else
      local key = FindTracker(arg, db.alternateUnlearned)
      if not key then
        PrintNoMatch(arg, db.alternateUnlearned, "/at unlearned alternate")
        return
      end
      charDB.alternate, charDB.alternateWith = true, key
    end
    ChangeAlternate()
    RefreshPanel()
    if charDB.alternate then PrintStatus() else Print(L["alternating off."]) end
  elseif cmd == "interval" then
    local minutes = tonumber(arg)
    if minutes and minutes >= 1 and minutes <= 60 then
      db.interval = math.floor(minutes)
      StartTicker()
      PrintStatus()
    else
      Print(L["the interval is a number of minutes from 1 to 60."])
    end
  elseif cmd == "rezdelay" then
    local seconds = tonumber(arg)
    if seconds and seconds >= 0 and seconds <= 120 then
      db.rezDelay = math.floor(seconds)
      Print(L["after resurrection, tracking waits %d seconds."]:format(db.rezDelay))
    else
      Print(L["the resurrection delay is a number of seconds from 0 to 120."])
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
    -- /at unlearned for the tracking, /at unlearned alternate for the second tracking.
    local key = (arg == "alternate" or arg == "alt") and "alternateUnlearned" or "unlearned"
    db[key] = not db[key]
    Print(db[key] and L["unlearned gathering tracking can be chosen."] or L["only learned tracking can be chosen."])
  elseif cmd == "language" or cmd == "lang" then
    local code = arg == "auto" and "auto" or LANGUAGE_WORDS[arg]
    if code then
      SetLanguage(code)
      Print(L["language: %s."]:format(code == "auto" and L["Game Language"] or LanguageName(code)))
    else
      Print(L["choose from: %s."]:format("auto, en, fr, de, es, pt, ru"))
    end
  elseif cmd == "quiet" then
    db.verbose = not db.verbose
    Print(db.verbose and L["chat message on."] or L["chat message off."])
  elseif cmd == "count" then
    db.showCount = not db.showCount
    RefreshPanel()
    Print(db.showCount and L["count shown."] or L["count hidden."])
  else
    PrintHelp()
  end
end
