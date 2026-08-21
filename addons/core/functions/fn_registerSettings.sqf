/*
  RT_fnc_registerSettings
  Registers optional CBA settings and keybinds.
*/
if (!isClass (configFile >> "CfgPatches" >> "cba_main")) exitWith {
  diag_log "[RT] CBA not detected; using userconfig or built-in settings.";
};

private _addCheckbox = {
  params ["_variable", "_title", "_tooltip", "_default", ["_subcategory", "Core"]];
  [
    _variable,
    "CHECKBOX",
    [_title, _tooltip],
    ["Recovery Team", _subcategory],
    _default,
    1
  ] call CBA_fnc_addSetting;
};

private _addSlider = {
  params ["_variable", "_title", "_tooltip", "_minimum", "_maximum", "_default", "_decimals", ["_subcategory", "Flight"]];
  [
    _variable,
    "SLIDER",
    [_title, _tooltip],
    ["Recovery Team", _subcategory],
    [_minimum, _maximum, _default, _decimals],
    1
  ] call CBA_fnc_addSetting;
};

private _addList = {
  params ["_variable", "_title", "_tooltip", "_values", "_labels", "_defaultIndex", "_subcategory"];
  [
    _variable,
    "LIST",
    [_title, _tooltip],
    ["Recovery Team", _subcategory],
    [_values, _labels, _defaultIndex],
    1
  ] call CBA_fnc_addSetting;
};

["RT_ENABLE_FASTROPE", "Enable Fast-roping", "Attempt ACE or Advanced Rappelling insertion before landing.", true] call _addCheckbox;
["RT_USE_AUTOSCAN", "Enable Auto-scan", "Periodically discovers wrecks that were not observed by the killed event handler.", false] call _addCheckbox;
["RT_AUTOSCAN_INTERVAL", "Auto-scan Interval (sec)", "Seconds between enabled auto-scan sweeps.", 10, 300, 60, 0, "Core"] call _addSlider;
["RT_WRECK_RETENTION", "Wreck Retention (sec)", "Minimum time an available wreck is protected from garbage collection.", 60, 3600, 900, 0, "Core"] call _addSlider;
[
  "RT_RECOVERY_MODE",
  "Recovery Outcome",
  "Choose whether the Huron departs with the wreck for mission respawn or returns it to the recovery-base marker for automatic repair.",
  ["RESPAWN", "REPAIR"],
  ["Depart Map / Respawn", "Return to Repair Bay"],
  0,
  "Outcome"
] call _addList;

["RT_HOVER_ALT", "Native Hover Command (m)", "Low flyInHeight command used for fast-rope and sling capture. The aircraft's measured ATL height varies with terrain and airframe.", 7.5, 9.9, 9.9, 1] call _addSlider;
["RT_CRUISE_ALT", "Cruise Altitude (m)", "Transit altitude to the target and base.", 30, 200, 60, 0] call _addSlider;
["RT_LIFT_ALT", "Lift Altitude (m)", "Transit altitude while carrying the wreck.", 20, 150, 40, 0] call _addSlider;
["RT_APPROACH_SLOW", "Slow LZ Approach", "Use limited speed near the landing and pickup zones.", true] call _addCheckbox;
["RT_ALLOW_ATTACH_FALLBACK", "Allow Attach Fallback", "Attach the wreck beneath the helicopter if native sling loading fails.", true] call _addCheckbox;

["RT_SMOKE_TYPE", "Rig Smoke Class", "CfgAmmo class created at the rigging point.", ["SmokeShell", "SmokeShellBlue", "SmokeShellGreen", "SmokeShellRed"], ["White", "Blue", "Green", "Red"], 1, "Visuals"] call _addList;

["RT_AUTO_FACTION", "Match Requesting Faction", "Use the requesting player's faction-specific helicopter and engineer classes.", true, "Spawning"] call _addCheckbox;
["RT_HELI_CLASS", "Fallback Helicopter", "Helicopter used when automatic faction matching is disabled.", ["B_Heli_Transport_03_F", "I_Heli_Transport_02_F", "B_Heli_Transport_03_unarmed_F"], ["CH-67 Huron", "CH-49 Mohawk", "CH-67 Huron (Unarmed)"], 0, "Spawning"] call _addList;
["RT_TEAM_CLASS", "Fallback Engineer", "Engineer class used when automatic faction matching is disabled.", ["B_engineer_F", "B_soldier_repair_F", "I_engineer_F"], ["NATO Engineer", "NATO Repair Specialist", "AAF Engineer"], 0, "Spawning"] call _addList;
["RT_TEAM_SIZE", "Team Size", "Number of engineers deployed, limited by helicopter cargo capacity.", 1, 8, 4, 0, "Spawning"] call _addSlider;

[
  "RT_SIDE_STR",
  "LIST",
  ["Fallback Side", "Side used for modules and when automatic faction matching is disabled."],
  ["Recovery Team", "Spawning"],
  [["west", "east", "independent", "civilian"], ["BLUFOR", "OPFOR", "INDEPENDENT", "CIVILIAN"], 0],
  1,
  {
    params ["_value"];
    private _side = switch (_value) do {
      case "east": { east };
      case "independent": { resistance };
      case "civilian": { civilian };
      default { west };
    };
    missionNamespace setVariable ["RT_SIDE", _side];
  }
] call CBA_fnc_addSetting;

[
  "Recovery Team",
  "RT_Key_CallCursor",
  ["Call Recovery on Cursor", "Request recovery for a nearby destroyed vehicle under the crosshair."],
  { [] call RT_fnc_keybindCall; },
  {},
  [0, [false, false, false]],
  false
] call CBA_fnc_addKeybind;

diag_log "[RT] CBA settings and keybind registered.";
