/*
  Re-deploys ACE ropes and visibly raises the ground team back into cargo.
  ACE supports AI descent but has no AI ascent API, so ascent is controlled by
  the recovery state machine while using ACE's real rope anchors and models.
*/
if (!isServer) exitWith { false };
params [
  ["_heli", objNull, [objNull]],
  ["_team", [], [[], grpNull]],
  ["_hoverPos", [0, 0, 30], [[]], 3],
  ["_hoverHeight", 30, [0]]
];

private _teamUnits = if (_team isEqualType grpNull) then {
  if (isNull _team) then {[]} else {units _team}
} else {
  +_team
};

if (
  isNull _heli ||
  {_teamUnits isEqualTo []} ||
  {!alive _heli} ||
  {isNil "ace_fastroping_fnc_deployRopes"} ||
  {isNil "ace_fastroping_fnc_cutRopes"}
) exitWith { false };

private _survivors = _teamUnits select {
  alive _x && {vehicle _x isEqualTo _x}
};
if (_survivors isEqualTo []) exitWith { false };

private _pilot = effectiveCommander _heli;
private _hoverTarget = +_hoverPos;
_hoverTarget set [2, 0];
if (!isNull _pilot) then {
  _pilot enableAI "MOVE";
  doStop _pilot;
};
// Keep rope ascent on the same shelf accepted by the insertion controller. A
// higher native shelf command arrests any renewed sink without forcing flight.
// Preserve a controller-approved sub-10 m forced hover. Rounding 9.9 m up to
// 10 m re-enables Arma's rotary-wing avoidance shelf and can lift the Huron
// beyond even the explicit 36 m ascent ropes.
private _nativeHoverHeight = ((_hoverHeight min 32) max 7);
private _minimumHoldHeight = ((_nativeHoverHeight - 2.5) max 7.25);
private _descentArrestHeight = ((_nativeHoverHeight + 10) min 45);
private _lastHoldCommand = -1;
private _ropeDescentArrest = false;
private _holdHover = {
  if (!isNull _heli && {alive _heli}) then {
    _heli engineOn true;
    if ((diag_tickTime - _lastHoldCommand) >= 0.5) then {
      if (!isNull _pilot) then {
        _pilot enableAI "MOVE";
        doStop _pilot;
      };
      private _position = getPosATL _heli;
      private _verticalSpeed = (velocity _heli) # 2;
      if (
        !_ropeDescentArrest &&
        {(_position # 2) < (_nativeHoverHeight - 0.9)} &&
        {_verticalSpeed < -0.5 || {(_position # 2) < _minimumHoldHeight}}
      ) then {
        _ropeDescentArrest = true;
        [format [
          "[RT] Rope hold descent arrest started at %1m ATL, verticalSpeed=%2m/s.",
          (_position # 2) toFixed 2,
          _verticalSpeed toFixed 2
        ]] call RT_fnc_debugLog;
      };
      if (
        _ropeDescentArrest &&
        {(_position # 2) >= (_nativeHoverHeight + 0.1)} &&
        {_verticalSpeed >= -0.4}
      ) then {
        _ropeDescentArrest = false;
        [format [
          "[RT] Rope hold descent arrested at %1m ATL.",
          (_position # 2) toFixed 2
        ]] call RT_fnc_debugLog;
      };
      private _holdHeight = [
        _nativeHoverHeight,
        _descentArrestHeight
      ] select _ropeDescentArrest;
      _heli flyInHeight [_holdHeight, true];
      _heli limitSpeed 3;
      _lastHoldCommand = diag_tickTime;
    };
  };
};

private _existingRopes = _heli getVariable ["ace_fastroping_deployedRopes", []];
if (_existingRopes isNotEqualTo []) then {
  [_heli] call ace_fastroping_fnc_cutRopes;
  uiSleep 0.5;
};

private _recoveryRopeClass = "ACE_rope36";
[_heli, objNull, _recoveryRopeClass] call ace_fastroping_fnc_deployRopes;
private _deadline = diag_tickTime + 5;
waitUntil {
  uiSleep 0.1;
  call _holdHover;
  (_heli getVariable ["ace_fastroping_deployedRopes", []]) isNotEqualTo [] ||
  {diag_tickTime > _deadline}
};

private _ropes = _heli getVariable ["ace_fastroping_deployedRopes", []];
if (_ropes isEqualTo []) exitWith {
  ["[RT] Rope recovery unavailable: ACE did not deploy ascent ropes."] call RT_fnc_debugLog;
  false
};

// Use the live aircraft position rather than the insertion snapshot. ACE rope
// deployment can shift the Huron horizontally while the team is rigging.
private _rallyPos = getPosATL _heli;
_rallyPos set [2, 0];
{
  unassignVehicle _x;
  _x enableAI "MOVE";
  _x setUnitPos "UP";
  _x doMove _rallyPos;
} forEach _survivors;

private _lastRallyOrder = diag_tickTime;
private _maximumRallyDistance = selectMax (
  _survivors apply {_x distance2D _rallyPos}
);
private _rallyTravelTimeout = 60 + round (_maximumRallyDistance / 0.8);
_deadline = diag_tickTime + (120 max _rallyTravelTimeout);
[format [
  "[RT] Rope recovery rally started: maximumDistance=%1m, timeout=%2s.",
  _maximumRallyDistance toFixed 2,
  120 max _rallyTravelTimeout
]] call RT_fnc_debugLog;
waitUntil {
  uiSleep 0.1;
  call _holdHover;
  // Reissuing doMove every two seconds prevents infantry pathfinding from
  // settling on dense jungle routes. Treat this as a bounded recovery reminder
  // rather than a continuous steering command.
  if ((diag_tickTime - _lastRallyOrder) >= 15) then {
    _rallyPos = getPosATL _heli;
    _rallyPos set [2, 0];
    {
      if (alive _x && {vehicle _x isEqualTo _x}) then {
        _x doMove _rallyPos;
      };
    } forEach _survivors;
    _lastRallyOrder = diag_tickTime;
  };
  (_survivors findIf {alive _x && {(_x distance2D _rallyPos) > 12}}) < 0 ||
  {diag_tickTime > _deadline}
};

if ((_survivors findIf {alive _x && {(_x distance2D _rallyPos) > 20}}) >= 0) exitWith {
  [_heli] call ace_fastroping_fnc_cutRopes;
  [format [
    "[RT] Rope recovery aborted: the team could not reach the ascent envelope; distances=%1.",
    _survivors apply {round (_x distance2D _rallyPos)}
  ]] call RT_fnc_debugLog;
  false
};

[format ["[RT] Rope ascent started for %1 personnel.", count _survivors]] call RT_fnc_debugLog;
private _climbDistance = ((_nativeHoverHeight - 1.5) max 8) min 34;
{
  private _unit = _x;
  if (alive _unit && {vehicle _unit isEqualTo _unit}) then {
    private _ropeData = _ropes # (_forEachIndex mod count _ropes);
    private _hook = _ropeData # 4;

    _unit allowDamage false;
    _unit disableAI "MOVE";
    _unit setUnitPos "UP";
    _unit attachTo [_hook, [0, 0, -_climbDistance]];
    _unit switchMove "LadderRifleUpLoop";

    private _started = diag_tickTime;
    private _duration = 4.5;
    waitUntil {
      uiSleep 0.05;
      call _holdHover;
      private _progress = ((diag_tickTime - _started) / _duration) min 1;
      private _offset = -(_climbDistance * (1 - _progress));
      _unit attachTo [_hook, [0, 0, _offset]];
      _progress >= 1 || {!alive _unit} || {!alive _heli}
    };

    detach _unit;
    _unit switchMove "";
    _unit enableAI "MOVE";
    if (alive _unit && {alive _heli}) then {
      _unit assignAsCargo _heli;
      _unit moveInCargo _heli;
    };
    _unit allowDamage true;
  };
} forEach _survivors;

[_heli] call ace_fastroping_fnc_cutRopes;
call _holdHover;

private _recovered =
  alive _heli &&
  {(_survivors findIf {alive _x && {vehicle _x isNotEqualTo _heli}}) < 0};
[format [
  "[RT] Rope ascent completed: recovered=%1, aboard=%2/%3.",
  _recovered,
  {_x in _heli} count _survivors,
  count _survivors
]] call RT_fnc_debugLog;
_recovered
