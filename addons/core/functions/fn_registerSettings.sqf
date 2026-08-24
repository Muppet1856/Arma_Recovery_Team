/*
  RT_fnc_registerSettings
  Registers optional CBA settings and keybinds.
*/
if (!isClass (configFile >> "CfgPatches" >> "cba_main")) exitWith {
  ["[RT] CBA not detected; using userconfig or built-in settings."] call RT_fnc_debugLog;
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

["RT_ENABLE_FASTROPE", "Enable Fast-roping", "Use ACE or Advanced Rappelling for no-landing team insertion.", true] call _addCheckbox;
["RT_ALLOW_LANDING_FALLBACK", "Allow Landing Fallback", "Permit the helicopter to land when rope operations fail. Disabled by default for hover-only recovery.", false] call _addCheckbox;
["RT_DEBUG_LOGGING", "Enable Debug Logging", "Write detailed Recovery Team phase and flight-controller messages to the server RPT. Leave disabled during normal deployment.", false, "Diagnostics"] call _addCheckbox;
["RT_USE_AUTOSCAN", "Enable Auto-scan", "Periodically discovers wrecks that were not observed by the killed event handler.", false] call _addCheckbox;
["RT_AUTOSCAN_INTERVAL", "Auto-scan Interval (sec)", "Seconds between enabled auto-scan sweeps.", 10, 300, 60, 0, "Core"] call _addSlider;
["RT_WRECK_RETENTION", "Wreck Retention (sec)", "Minimum time an available wreck is protected from garbage collection.", 60, 3600, 900, 0, "Core"] call _addSlider;
[
  "RT_RECOVERY_MODE",
  "Recovery Outcome",
  "With a rally marker, choose whether the Huron deletes the returned wreck for mission respawn or has engineers repair it and drive it back to its mission origin. Without the marker, the aircraft always exits off-map with the wreck.",
  ["RESPAWN", "REPAIR"],
  ["Depart Map / Respawn", "Return to Repair Bay"],
  1,
  "Outcome"
] call _addList;
["RT_ENGINEER_HELI_PICKUP_DISTANCE", "Engineer Helicopter Pickup Distance (m)", "After returning a repaired land vehicle to its mission origin, engineers walk back below this distance and are collected by the recovery helicopter above it.", 100, 3000, 750, 0, "Outcome"] call _addSlider;

["RT_HOVER_ALT", "Recovery Hover Altitude (m)", "Native AI hover used for ACE team insertion and sling hookup. ACE deployAI uses 34.5 m ropes by default; 30 m leaves rope margin while keeping a Huron above terrain and canopy.", 24, 32, 30, 1] call _addSlider;
["RT_CRUISE_ALT", "Cruise Altitude (m)", "Transit altitude to the target and base.", 30, 200, 60, 0] call _addSlider;
["RT_LIFT_ALT", "Lift Altitude (m)", "Transit altitude while carrying the wreck.", 20, 150, 40, 0] call _addSlider;
["RT_APPROACH_SLOW", "Slow LZ Approach", "Use limited speed near the landing and pickup zones.", true] call _addCheckbox;
["RT_ALLOW_ATTACH_FALLBACK", "Allow Attach Fallback", "Attach the wreck beneath the helicopter if native sling loading fails.", true] call _addCheckbox;

["RT_SMOKE_TYPE", "Rig Smoke Class", "CfgAmmo class created at the rigging point.", ["SmokeShell", "SmokeShellBlue", "SmokeShellGreen", "SmokeShellRed"], ["White", "Blue", "Green", "Red"], 1, "Visuals"] call _addList;

["RT_AUTO_FACTION", "Match Requesting Faction", "Use the requesting player's faction-specific aircraft and engineers in off-map mode. A persistent rally-base asset uses the configured fallback side at server start.", true, "Spawning"] call _addCheckbox;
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

["[RT] CBA settings and keybind registered."] call RT_fnc_debugLog;
