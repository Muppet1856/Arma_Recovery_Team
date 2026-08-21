/* Creates the persistent rally-base aircraft when the mission marker exists. */
if (!isServer) exitWith { false };

if ((markerType RT_BASE_MARKER) isEqualTo "") exitWith {
  missionNamespace setVariable ["RT_BASE_MODE", "OFFMAP", true];
  [format [
    "[RT] Rally marker '%1' is absent; recoveries will use off-map aircraft.",
    RT_BASE_MARKER
  ]] call RT_fnc_debugLog;
  false
};

if (missionNamespace getVariable ["RT_BASE_INITIALIZING", false]) exitWith { false };
missionNamespace setVariable ["RT_BASE_INITIALIZING", true];
missionNamespace setVariable ["RT_BASE_MODE", "RALLY", true];

private _asset = [objNull, false] call RT_fnc_spawnHelo;
private _ready =
  (count _asset) >= 5 &&
  {!isNull (_asset # 0)} &&
  {(_asset # 0) getVariable ["RT_baseReady", false]};

missionNamespace setVariable ["RT_BASE_INITIALIZING", false];
if (_ready) then {
  [format [
    "[RT] Persistent rally asset initialized at marker '%1': helicopter=%2, position=%3.",
    RT_BASE_MARKER,
    _asset # 0,
    getPosATL (_asset # 0)
  ]] call RT_fnc_debugLog;
} else {
  diag_log format ["[RT] Persistent rally asset initialization failed at marker '%1'.", RT_BASE_MARKER];
};

_ready
