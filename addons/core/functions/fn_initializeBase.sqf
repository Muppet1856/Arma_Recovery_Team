/* Creates the persistent rally-base aircraft when the mission marker exists. */
if (!isServer) exitWith { false };

// Eden marker types do not automatically assign a fixed variable name. Honor
// configured names first, then discover placed Recovery Team markers by type.
private _resolveMarker = {
  params ["_configuredName", "_markerClass"];
  if ((markerType _configuredName) isNotEqualTo "") exitWith { _configuredName };

  private _matches = allMapMarkers select {
    (markerType _x) isEqualTo _markerClass
  };
  _matches param [0, _configuredName]
};

private _resolvedBaseMarker = [RT_BASE_MARKER, "RT_Helicopter_Rally"] call _resolveMarker;
if (_resolvedBaseMarker isNotEqualTo RT_BASE_MARKER) then {
  [format [
    "[RT] Rally marker auto-discovered by type: '%1'.",
    _resolvedBaseMarker
  ]] call RT_fnc_debugLog;
  RT_BASE_MARKER = _resolvedBaseMarker;
};

private _resolvedReadyMarker = [RT_READY_ROOM_MARKER, "RT_Ready_Room"] call _resolveMarker;
if (_resolvedReadyMarker isNotEqualTo RT_READY_ROOM_MARKER) then {
  [format [
    "[RT] Ready-room marker auto-discovered by type: '%1'.",
    _resolvedReadyMarker
  ]] call RT_fnc_debugLog;
  RT_READY_ROOM_MARKER = _resolvedReadyMarker;
};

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
