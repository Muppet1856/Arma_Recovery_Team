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
