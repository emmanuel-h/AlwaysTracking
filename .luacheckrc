-- luacheck settings for the WoW Forever client, which runs Lua 5.1.
std = "lua51"
max_line_length = false

-- Globals the addon defines: saved variables, the slash command and the addon compartment
-- functions named in the toc.
globals = {
  "AlwaysTrackingDB",
  "AlwaysTrackingCharDB",
  "SLASH_ALWAYSTRACKING1",
  "SLASH_ALWAYSTRACKING2",
  "SlashCmdList",
  "AlwaysTracking_OnAddonCompartmentClick",
  "AlwaysTracking_OnAddonCompartmentEnter",
  "AlwaysTracking_OnAddonCompartmentLeave",
}

-- WoW API the addon reads. Add new ones here when the code starts using them.
read_globals = {
  "C_Minimap",
  "C_Spell",
  "C_Timer",
  "CreateFrame",
  "DEFAULT_CHAT_FRAME",
  "EventUtil",
  "GameTooltip",
  "GetLocale",
  "GetNumShapeshiftForms",
  "GetShapeshiftForm",
  "GetShapeshiftFormID",
  "GetShapeshiftFormInfo",
  "GetTime",
  "hooksecurefunc",
  "InCombatLockdown",
  "IsInInstance",
  "IsMounted",
  "issecretvalue",
  "MinimalSliderWithSteppersMixin",
  "ScrollUtil",
  -- Only the Settings functions the options panel uses. Registering Blizzard settings (proxy,
  -- add-on or CVar settings, vertical layouts) taints action bar clicks in this client, so the
  -- game blocks them: see the options panel comment in AlwaysTracking.lua.
  Settings = { fields = { "OpenToCategory", "RegisterAddOnCategory", "RegisterCanvasLayoutCategory" } },
  "strtrim",
  "strupper",
  "UnitAffectingCombat",
  "UnitCastingInfo",
  "UnitChannelInfo",
  "UnitClass",
  "UnitIsDeadOrGhost",
  "UnitOnTaxi",
}
