/* Lands the persistent aircraft and restores its personnel to ready status. */
if (!isServer) exitWith { false };
params [
  ["_heli", objNull, [objNull]],
  ["_heliGroup", grpNull, [grpNull]],
  ["_teamGroup", grpNull, [grpNull]]
];

if (
  isNull _heli ||
  {!alive _heli} ||
  {!canMove _heli} ||
  {!(_heli getVariable ["RT_isPersistentBaseAsset", false])}
) exitWith { false };

private _basePos = +(_heli getVariable ["RT_basePosition", getMarkerPos RT_BASE_MARKER]);
_basePos set [2, 0];
private _basePad = _heli getVariable ["RT_baseHelipad", objNull];
if (isNull _basePad) then {
  _basePad = createVehicle ["Land_HelipadEmpty_F", _basePos, [], 0, "CAN_COLLIDE"];
  _heli setVariable ["RT_baseHelipad", _basePad];
};

while {!isNull _heliGroup && {waypoints _heliGroup isNotEqualTo []}} do {
  deleteWaypoint ((waypoints _heliGroup) # 0);
};

if ((_heli distance2D _basePos) >= 120) then {
  _heli engineOn true;
  _heli land "NONE";
  _heli flyInHeight RT_CRUISE_ALT;
  _heliGroup setSpeedMode "LIMITED";
  private _returnWaypoint = _heliGroup addWaypoint [_basePos, 0];
  _returnWaypoint setWaypointType "MOVE";
  _returnWaypoint setWaypointSpeed "LIMITED";
  _returnWaypoint setWaypointCompletionRadius 75;
  private _returnDeadline = diag_tickTime + (RT_RTB_TIMEOUT max 60);
  waitUntil {
    uiSleep 0.5;
    isNull _heli ||
    {!alive _heli} ||
    {!canMove _heli} ||
    {(_heli distance2D _basePos) < 120} ||
    {diag_tickTime >= _returnDeadline}
  };
};

if (isNull _heli || {!alive _heli} || {!canMove _heli} || {(_heli distance2D _basePos) >= 150}) exitWith {
  false
};

while {!isNull _heliGroup && {waypoints _heliGroup isNotEqualTo []}} do {
  deleteWaypoint ((waypoints _heliGroup) # 0);
};
_heli limitSpeed 30;
_heli engineOn true;
private _pilot = effectiveCommander _heli;
if (!isNull _pilot) then {
  _pilot enableAI "MOVE";
  _pilot doMove _basePos;
};
private _landingAccepted = _heli landAt [_basePad, "LAND"];
if (!_landingAccepted) then {
  _heli land "LAND";
};

private _landingDeadline = diag_tickTime + (RT_LANDING_TIMEOUT max 60);
waitUntil {
  uiSleep 0.25;
  isNull _heli ||
  {!alive _heli} ||
  {!canMove _heli} ||
  {isTouchingGround _heli && {vectorMagnitude (velocity _heli) < 3}} ||
  {diag_tickTime >= _landingDeadline}
};
if (isNull _heli || {!alive _heli} || {!isTouchingGround _heli}) exitWith { false };

_heli engineOn false;
_heli setFuel 1;
_heli setVehicleAmmo 1;
_heli setDamage 0;
_heli lock 3;

private _crewAssignments = +(_heli getVariable ["RT_crewAssignments", []]);
private _teamUnits = +(_heli getVariable ["RT_recoveryTeam", []]);
private _crewUnits = _crewAssignments apply {_x # 0};
private _personnel = (_crewUnits + _teamUnits) select {!isNull _x && {alive _x}};
{
  unassignVehicle _x;
} forEach _personnel;
_personnel orderGetIn false;

private _exitDeadline = diag_tickTime + 30;
waitUntil {
  uiSleep 0.25;
  (_personnel findIf {vehicle _x isEqualTo _heli}) < 0 ||
  {diag_tickTime >= _exitDeadline}
};
{
  if (vehicle _x isEqualTo _heli) then {
    moveOut _x;
  };
} forEach _personnel;

private _readyPositions = +(_heli getVariable ["RT_readyPositions", []]);
private _readyDirections = +(_heli getVariable ["RT_readyDirections", []]);
{
  private _unit = _x;
  private _readyPos = _readyPositions param [_forEachIndex, _basePos];
  private _readyDir = _readyDirections param [_forEachIndex, markerDir RT_BASE_MARKER];
  _unit switchMove "";
  _unit enableAI "MOVE";
  _unit setUnitPos "AUTO";
  _unit doMove _readyPos;
  _unit setVariable ["RT_readyPosition", _readyPos];
  _unit setVariable ["RT_readyDirection", _readyDir];
} forEach _personnel;

private _readyDeadline = diag_tickTime + 45;
waitUntil {
  uiSleep 0.5;
  (_personnel findIf {
    (_x distance2D (_x getVariable ["RT_readyPosition", _basePos])) > 2
  }) < 0 ||
  {diag_tickTime >= _readyDeadline}
};

{
  private _readyPos = _readyPositions param [_forEachIndex, _basePos];
  private _readyDir = _readyDirections param [_forEachIndex, markerDir RT_BASE_MARKER];
  if ((_x distance2D _readyPos) > 2) then {
    _x setPosATL _readyPos;
  };
  _x setDir _readyDir;
  _x disableAI "MOVE";
  _x setUnitPos "UP";
  _x switchMove "HubSittingChairA_idle1";
} forEach _personnel;

_heli setVariable ["RT_baseReady", true, true];
private _readyCycleCount = (_heli getVariable ["RT_baseReadyCycleCount", 0]) + 1;
_heli setVariable ["RT_baseReadyCycleCount", _readyCycleCount, true];
[format [
  "[RT] Persistent rally asset returned and ready: helicopter=%1, position=%2, personnel=%3, cycle=%4.",
  _heli,
  getPosATL _heli,
  count _personnel,
  _readyCycleCount
]] call RT_fnc_debugLog;

true
