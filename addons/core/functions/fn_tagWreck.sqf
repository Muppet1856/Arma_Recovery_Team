/*
  Marks a destroyed vehicle as recoverable and installs the client action.
  Server only; safe to call repeatedly.
*/
if (!isServer) exitWith { false };
params [["_wreck", objNull, [objNull]]];

if (isNull _wreck || {alive _wreck}) exitWith { false };
if !(
  (_wreck isKindOf "LandVehicle") ||
  (_wreck isKindOf "Air") ||
  (_wreck isKindOf "Ship")
) exitWith { false };

private _state = _wreck getVariable ["RT_recoveryState", "UNTRACKED"];
if (_state isNotEqualTo "UNTRACKED") exitWith { true };

// Dynamically created vehicles should already have this data from postInit's
// EntityCreated handler. Retain the wreck location as an honest fallback when
// another script created and destroyed a vehicle in the same scheduler frame.
if (isNil {_wreck getVariable "RT_spawnPositionATL"}) then {
  _wreck setVariable ["RT_spawnPositionATL", getPosATL _wreck, true];
  _wreck setVariable ["RT_spawnDirection", getDir _wreck, true];
  _wreck setVariable ["RT_spawnVectorDir", vectorDir _wreck, true];
  _wreck setVariable ["RT_spawnVectorUp", vectorUp _wreck, true];
  [format [
    "[RT] Wreck %1 had no recorded mission origin; its destruction position will be used.",
    _wreck
  ]] call RT_fnc_debugLog;
};

_wreck setVariable ["RT_recoveryState", "AVAILABLE", true];
_wreck setVariable ["BIS_fnc_GC_ignore", true, true];

private _tagged = (missionNamespace getVariable ["RT_WRECK_TAGGED", []]) select { !isNull _x };
_tagged pushBackUnique _wreck;
missionNamespace setVariable ["RT_WRECK_TAGGED", _tagged];

[_wreck] remoteExec ["RT_fnc_addWreckAction", 0, _wreck];

[_wreck, (RT_WRECK_RETENTION max 60)] spawn {
  params ["_wreck", "_retention"];
  uiSleep _retention;
  if (!isNull _wreck && {
    (_wreck getVariable ["RT_recoveryState", "AVAILABLE"]) in ["AVAILABLE", "FAILED"]
  }) then {
    _wreck setVariable ["BIS_fnc_GC_ignore", false, true];
  };
};

true
