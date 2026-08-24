/*
  Recovery Team postInit.
  Establishes defaults and owns all queue/tagging state on the server.
*/
if (isNil "RT_ENABLE_FASTROPE") then { RT_ENABLE_FASTROPE = true; };
if (isNil "RT_ALLOW_LANDING_FALLBACK") then { RT_ALLOW_LANDING_FALLBACK = false; };
if (isNil "RT_DEBUG_LOGGING") then { RT_DEBUG_LOGGING = false; };
if (isNil "RT_USE_AUTOSCAN") then { RT_USE_AUTOSCAN = false; };
if (isNil "RT_AUTOSCAN_INTERVAL") then { RT_AUTOSCAN_INTERVAL = 60; };
if (isNil "RT_WRECK_RETENTION") then { RT_WRECK_RETENTION = 900; };
if (isNil "RT_RECOVERY_MODE") then { RT_RECOVERY_MODE = "REPAIR"; };
if (isNil "RT_ENGINEER_HELI_PICKUP_DISTANCE") then { RT_ENGINEER_HELI_PICKUP_DISTANCE = 750; };

if (isNil "RT_HOVER_ALT") then { RT_HOVER_ALT = 30; };
if (isNil "RT_CRUISE_ALT") then { RT_CRUISE_ALT = 60; };
if (isNil "RT_LIFT_ALT") then { RT_LIFT_ALT = 40; };
if (isNil "RT_APPROACH_SLOW") then { RT_APPROACH_SLOW = true; };

if (isNil "RT_ALLOW_ATTACH_FALLBACK") then { RT_ALLOW_ATTACH_FALLBACK = true; };
if (isNil "RT_SLING_DUMMY_CLASS") then { RT_SLING_DUMMY_CLASS = "CargoNet_01_box_F"; };
if (isNil "RT_SMOKE_TYPE") then { RT_SMOKE_TYPE = "SmokeShellBlue"; };

if (isNil "RT_HELI_CLASS") then { RT_HELI_CLASS = "B_Heli_Transport_03_F"; };
if (isNil "RT_TEAM_CLASS") then { RT_TEAM_CLASS = "B_engineer_F"; };
if (isNil "RT_TEAM_SIZE") then { RT_TEAM_SIZE = 4; };
if (isNil "RT_SIDE") then { RT_SIDE = west; };
if (isNil "RT_BASE_MARKER") then { RT_BASE_MARKER = "RT_Helicopter_Rally_Marker"; };
if (isNil "RT_READY_ROOM_MARKER") then { RT_READY_ROOM_MARKER = "RT_Ready_Room_Marker"; };

if (isNil "RT_AUTO_FACTION") then { RT_AUTO_FACTION = true; };
if (isNil "RT_HELI_CLASS_WEST") then { RT_HELI_CLASS_WEST = "B_Heli_Transport_03_F"; };
if (isNil "RT_HELI_CLASS_EAST") then { RT_HELI_CLASS_EAST = "O_Heli_Transport_04_F"; };
if (isNil "RT_HELI_CLASS_RESIST") then { RT_HELI_CLASS_RESIST = "I_Heli_Transport_02_F"; };
if (isNil "RT_HELI_CLASS_CIV") then { RT_HELI_CLASS_CIV = "C_Heli_Light_01_civil_F"; };
if (isNil "RT_TEAM_CLASS_WEST") then { RT_TEAM_CLASS_WEST = "B_engineer_F"; };
if (isNil "RT_TEAM_CLASS_EAST") then { RT_TEAM_CLASS_EAST = "O_engineer_F"; };
if (isNil "RT_TEAM_CLASS_RESIST") then { RT_TEAM_CLASS_RESIST = "I_engineer_F"; };
if (isNil "RT_TEAM_CLASS_CIV") then { RT_TEAM_CLASS_CIV = "C_man_w_worker_F"; };

if (isNil "RT_TRANSIT_TIMEOUT") then { RT_TRANSIT_TIMEOUT = 600; };
if (isNil "RT_LANDING_TIMEOUT") then { RT_LANDING_TIMEOUT = 120; };
if (isNil "RT_RIG_TIMEOUT") then { RT_RIG_TIMEOUT = 120; };
if (isNil "RT_RTB_TIMEOUT") then { RT_RTB_TIMEOUT = 600; };

if (!isServer) exitWith {};

// CBA settings are authoritative when CBA is present. The legacy userconfig
// remains the dependency-free fallback.
if (!isClass (configFile >> "CfgPatches" >> "cba_main")) then {
  private _settingsPaths = [
    "userconfig\RT\RT_settings.sqf",
    "@RecoveryTeam\userconfig\RT\RT_settings.sqf"
  ];
  private _settingsIndex = _settingsPaths findIf { fileExists _x };
  if (_settingsIndex >= 0) then {
    call compile preprocessFileLineNumbers (_settingsPaths # _settingsIndex);
    [format ["[RT] Settings loaded from %1.", _settingsPaths # _settingsIndex]] call RT_fnc_debugLog;
  } else {
    ["[RT] No userconfig found; using built-in defaults."] call RT_fnc_debugLog;
  };
};

missionNamespace setVariable ["RT_WRECK_QUEUE", []];
missionNamespace setVariable ["RT_WRECK_TAGGED", []];
missionNamespace setVariable ["RT_ACTIVE_WRECK", objNull];
missionNamespace setVariable ["RT_ACTIVE_PROC", false];
missionNamespace setVariable ["RT_BASE_MODE", "PENDING", true];
missionNamespace setVariable ["RT_BASE_INITIALIZING", false];
missionNamespace setVariable ["RT_PERSISTENT_ASSET", []];

// Remember where mission vehicles began before they can become wrecks. A
// killed object only knows its crash position; the repair workflow needs this
// origin to drive the restored vehicle back to its mission spawn.
{
  if (
    (_x isKindOf "LandVehicle") ||
    (_x isKindOf "Air") ||
    (_x isKindOf "Ship")
  ) then {
    if (isNil {_x getVariable "RT_spawnPositionATL"}) then {
      _x setVariable ["RT_spawnPositionATL", getPosATL _x, true];
      _x setVariable ["RT_spawnDirection", getDir _x, true];
      _x setVariable ["RT_spawnVectorDir", vectorDir _x, true];
      _x setVariable ["RT_spawnVectorUp", vectorUp _x, true];
    };
  };
} forEach vehicles;

addMissionEventHandler ["EntityCreated", {
  params ["_entity"];
  if (
    (_entity isKindOf "LandVehicle") ||
    (_entity isKindOf "Air") ||
    (_entity isKindOf "Ship")
  ) then {
    [_entity] spawn {
      params ["_vehicle"];
      // Let scripted spawners finish their initial placement first.
      uiSleep 0.1;
      if (!isNull _vehicle && {isNil {_vehicle getVariable "RT_spawnPositionATL"}}) then {
        _vehicle setVariable ["RT_spawnPositionATL", getPosATL _vehicle, true];
        _vehicle setVariable ["RT_spawnDirection", getDir _vehicle, true];
        _vehicle setVariable ["RT_spawnVectorDir", vectorDir _vehicle, true];
        _vehicle setVariable ["RT_spawnVectorUp", vectorUp _vehicle, true];
      };
    };
  };
}];

addMissionEventHandler ["EntityKilled", {
  params ["_killed"];
  [_killed] call RT_fnc_tagWreck;
}];

// Keep one lightweight scanner alive so changing the CBA setting at runtime
// takes effect without restarting the mission.
[] spawn {
  while { true } do {
    uiSleep ((RT_AUTOSCAN_INTERVAL max 10) min 300);
    if (RT_USE_AUTOSCAN) then {
      {
        [_x] call RT_fnc_tagWreck;
      } forEach (allVehicles select {
        !alive _x && {
          (_x isKindOf "LandVehicle") ||
          (_x isKindOf "Air") ||
          (_x isKindOf "Ship")
        }
      });
    };
  };
};

// Editor markers are available once the mission has started. A rally marker
// creates the parked persistent aircraft immediately; its absence selects the
// off-map disposable workflow without creating an idle vehicle.
[] spawn {
  waitUntil { uiSleep 0.1; time > 0 };
  // Give Eden/SP mission entities and markers one frame to finish publishing.
  uiSleep 0.1;
  [] call RT_fnc_initializeBase;
};

["[RT] Recovery Team server state initialized."] call RT_fnc_debugLog;
