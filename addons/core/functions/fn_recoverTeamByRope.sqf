/*
  Re-deploys ACE ropes and visibly raises the ground team back into cargo.
  ACE supports AI descent but has no AI ascent API, so ascent is controlled by
  the recovery state machine while using ACE's real rope anchors and models.
*/
if (!isServer) exitWith { false };
params [
  ["_heli", objNull, [objNull]],
  ["_teamGroup", grpNull, [grpNull]],
  ["_hoverPos", [0, 0, 9.9], [[]], 3],
  ["_hoverHeight", 9.9, [0]]
];

if (
  isNull _heli ||
  {isNull _teamGroup} ||
  {!alive _heli} ||
  {isNil "ace_fastroping_fnc_deployRopes"} ||
  {isNil "ace_fastroping_fnc_cutRopes"}
) exitWith { false };

private _survivors = (units _teamGroup) select {
  alive _x && {vehicle _x isEqualTo _x}
};
if (_survivors isEqualTo []) exitWith { false };

private _pilot = effectiveCommander _heli;
if (!isNull _pilot) then {
  doStop _pilot;
};
private _nativeHoverHeight = ((_hoverHeight min 9.9) max 7.5);
private _lastHoldCommand = -1;
private _holdHover = {
  if (!isNull _heli && {alive _heli}) then {
    _heli engineOn true;
    if ((diag_tickTime - _lastHoldCommand) >= 2) then {
      _heli flyInHeight [_nativeHoverHeight, true];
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

[_heli, objNull, "ACE_rope15"] call ace_fastroping_fnc_deployRopes;
private _deadline = diag_tickTime + 5;
waitUntil {
  uiSleep 0.1;
  call _holdHover;
  (_heli getVariable ["ace_fastroping_deployedRopes", []]) isNotEqualTo [] ||
  {diag_tickTime > _deadline}
};

private _ropes = _heli getVariable ["ace_fastroping_deployedRopes", []];
if (_ropes isEqualTo []) exitWith {
  diag_log "[RT] Rope recovery unavailable: ACE did not deploy ascent ropes.";
  false
};

private _rallyPos = +_hoverPos;
_rallyPos set [2, 0];
{
  _x setUnitPos "UP";
  _x doMove _rallyPos;
} forEach _survivors;

_deadline = diag_tickTime + 60;
waitUntil {
  uiSleep 0.1;
  call _holdHover;
  (_survivors findIf {alive _x && {(_x distance2D _rallyPos) > 7}}) < 0 ||
  {diag_tickTime > _deadline}
};

if ((_survivors findIf {alive _x && {(_x distance2D _rallyPos) > 9}}) >= 0) exitWith {
  [_heli] call ace_fastroping_fnc_cutRopes;
  diag_log "[RT] Rope recovery aborted: the team could not reach the ascent point.";
  false
};

diag_log format ["[RT] Rope ascent started for %1 personnel.", count _survivors];
private _climbDistance = ((_hoverHeight - 1.5) max 8) min 16;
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
diag_log format [
  "[RT] Rope ascent completed: recovered=%1, aboard=%2/%3.",
  _recovered,
  {_x in _heli} count _survivors,
  count _survivors
];
_recovered
