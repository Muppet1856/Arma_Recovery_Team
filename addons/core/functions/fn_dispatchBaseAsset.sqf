/* Boards the persistent ready-room personnel and releases the aircraft. */
if (!isServer) exitWith { false };
params [["_asset", [], [[]]]];

if ((count _asset) < 5) exitWith { false };
_asset params ["_heli", "_heliGroup", "_teamGroup"];
if (isNull _heli || {!alive _heli} || {!canMove _heli}) exitWith { false };
if (!(_heli getVariable ["RT_baseReady", false])) exitWith {
  diag_log "[RT] Persistent rally asset was requested before it returned to ready status.";
  false
};

private _crewAssignments = +(_heli getVariable ["RT_crewAssignments", []]);
private _teamUnits = +(_heli getVariable ["RT_recoveryTeam", []]);
private _crewUnits = _crewAssignments apply {_x # 0};
private _personnel = (_crewUnits + _teamUnits) select {!isNull _x && {alive _x}};
if (_crewUnits isEqualTo [] || {_teamUnits isEqualTo []}) exitWith { false };

_heli setVariable ["RT_baseReady", false, true];
_heli lock 3;
{
  _x switchMove "";
  _x enableAI "MOVE";
  _x setUnitPos "AUTO";
  _x setBehaviour "CARELESS";
} forEach _personnel;

{
  _x params ["_unit", "_role", "_turretPath"];
  if (!isNull _unit && {alive _unit}) then {
    switch (toLower _role) do {
      case "driver": {_unit assignAsDriver _heli;};
      case "commander": {_unit assignAsCommander _heli;};
      default {
        if (_turretPath isEqualTo []) then {
          _unit assignAsGunner _heli;
        } else {
          _unit assignAsTurret [_heli, _turretPath];
        };
      };
    };
  };
} forEach _crewAssignments;
{
  if (!isNull _x && {alive _x}) then {
    _x assignAsCargo _heli;
  };
} forEach _teamUnits;

_personnel orderGetIn true;
private _deadline = diag_tickTime + 45;
waitUntil {
  uiSleep 0.25;
  (_personnel findIf {vehicle _x isNotEqualTo _heli}) < 0 ||
  {diag_tickTime >= _deadline} ||
  {!alive _heli}
};

// Preserve the queue's reliability if ready-room pathfinding stalls near a
// building or static object. These are server-local AI units.
if (alive _heli && {(_personnel findIf {vehicle _x isNotEqualTo _heli}) >= 0}) then {
  {
    _x params ["_unit", "_role", "_turretPath"];
    if (!isNull _unit && {alive _unit} && {vehicle _unit isNotEqualTo _heli}) then {
      switch (toLower _role) do {
        case "driver": {_unit moveInDriver _heli;};
        case "commander": {_unit moveInCommander _heli;};
        default {
          if (_turretPath isEqualTo []) then {
            _unit moveInGunner _heli;
          } else {
            _unit moveInTurret [_heli, _turretPath];
          };
        };
      };
    };
  } forEach _crewAssignments;
  {
    if (!isNull _x && {alive _x} && {vehicle _x isNotEqualTo _heli}) then {
      _x moveInCargo _heli;
    };
  } forEach _teamUnits;
};

private _notBoarded = _personnel select {
  alive _x && {vehicle _x isNotEqualTo _heli}
};
private _boarded =
  alive _heli &&
  {!isNull effectiveCommander _heli} &&
  {_notBoarded isEqualTo []};

if (_boarded) then {
  _heli engineOn true;
  _heli flyInHeight RT_CRUISE_ALT;
  _heliGroup setBehaviour "CARELESS";
  _heliGroup setCombatMode "BLUE";
  _heliGroup setSpeedMode "FULL";
  [format [
    "[RT] Persistent rally asset dispatched: helicopter=%1, crew=%2, engineers=%3.",
    _heli,
    count _crewUnits,
    count _teamUnits
  ]] call RT_fnc_debugLog;
} else {
  diag_log format [
    "[RT] Persistent rally asset could not board every ready-room member: missing=%1.",
    _notBoarded
  ];
};

_boarded
