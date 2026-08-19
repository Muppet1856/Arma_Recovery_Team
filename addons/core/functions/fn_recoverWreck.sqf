/* Runs one complete, bounded recovery operation. Returns true on success. */
if (!isServer) exitWith { false };
params [["_wreck", objNull, [objNull]]];

if (isNull _wreck || {alive _wreck}) exitWith { false };

if (!local _wreck) then {
  _wreck setOwner 2;
  private _localityDeadline = diag_tickTime + 5;
  waitUntil {
    uiSleep 0.1;
    local _wreck || {isNull _wreck} || {diag_tickTime > _localityDeadline}
  };
};
if (isNull _wreck || {!local _wreck}) exitWith {
  diag_log "[RT] Recovery aborted: server could not take ownership of the wreck.";
  false
};

private _spawned = [_wreck] call RT_fnc_spawnHelo;
if ((count _spawned) < 4) exitWith { false };

private _heli = _spawned # 0;
private _heliGroup = _spawned # 1;
private _teamGroup = _spawned # 2;
private _basePos = _spawned # 3;
private _dummy = objNull;
private _landingPad = objNull;
private _smoke = objNull;
private _failureReason = "";

private _isOperational = {
  !isNull _heli && {alive _heli} && {canMove _heli}
};
private _abort = {
  params ["_reason"];
  diag_log format ["[RT] Recovery aborted: %1", _reason];
  [_heli, _heliGroup, _teamGroup, _wreck, _dummy, false, [_landingPad, _smoke]] call RT_fnc_cleanup;
  false
};
private _clearWaypoints = {
  while { waypoints _heliGroup isNotEqualTo [] } do {
    deleteWaypoint ((waypoints _heliGroup) # 0);
  };
};

private _targetWaypoint = _heliGroup addWaypoint [getPosATL _wreck, 0];
_targetWaypoint setWaypointType "MOVE";
_targetWaypoint setWaypointSpeed "FULL";
_targetWaypoint setWaypointCompletionRadius 150;
_heli flyInHeight RT_CRUISE_ALT;

private _deadline = diag_tickTime + (RT_TRANSIT_TIMEOUT max 60);
waitUntil {
  uiSleep 1;
  isNull _wreck ||
  {!(call _isOperational)} ||
  {(_heli distance2D _wreck) < 500} ||
  {diag_tickTime > _deadline}
};
if (isNull _wreck) exitWith { ["wreck was removed during transit"] call _abort };
if (!(call _isOperational)) exitWith { ["helicopter was lost during transit"] call _abort };
if (diag_tickTime > _deadline) exitWith { ["target transit timed out"] call _abort };

private _wreckPos = getPosATL _wreck;
private _waterRecovery = surfaceIsWater _wreckPos;
private _landingPos = +_wreckPos;
if (!_waterRecovery) then {
  _landingPos = [
    _wreckPos,
    20,
    70,
    18,
    0,
    0.35,
    0,
    [],
    [_wreckPos, _wreckPos]
  ] call BIS_fnc_findSafePos;
};
_landingPos set [2, 0];

[] call _clearWaypoints;
if (RT_APPROACH_SLOW) then { _heliGroup setSpeedMode "LIMITED"; };
_heli doMove _landingPos;
_heli flyInHeight RT_HOVER_ALT;

_deadline = diag_tickTime + (RT_LANDING_TIMEOUT max 60);
waitUntil {
  uiSleep 0.5;
  isNull _wreck ||
  {!(call _isOperational)} ||
  {(_heli distance2D _landingPos) < 45} ||
  {diag_tickTime > _deadline}
};
if (isNull _wreck) exitWith { ["wreck was removed during approach"] call _abort };
if (!(call _isOperational)) exitWith { ["helicopter was lost during approach"] call _abort };
if (diag_tickTime > _deadline) exitWith { ["landing-zone approach timed out"] call _abort };

private _fastRoped = false;
if (!_waterRecovery) then {
  _fastRoped = [_heli, _teamGroup, RT_HOVER_ALT] call RT_fnc_tryFastRope;
};
if (_fastRoped) then {
  _deadline = diag_tickTime + 60;
  waitUntil {
    uiSleep 1;
    !(call _isOperational) ||
    {((units _teamGroup) findIf { alive _x && {vehicle _x isNotEqualTo _heli} }) >= 0} ||
    {diag_tickTime > _deadline}
  };
  _fastRoped = (call _isOperational) && {
    ((units _teamGroup) findIf { alive _x && {vehicle _x isNotEqualTo _heli} }) >= 0
  };
};

if (!_fastRoped && {!_waterRecovery}) then {
  _landingPad = createVehicle ["Land_HelipadEmpty_F", _landingPos, [], 0, "CAN_COLLIDE"];
  _heli doMove _landingPos;
  _heli land "LAND";
  _deadline = diag_tickTime + (RT_LANDING_TIMEOUT max 60);
  waitUntil {
    uiSleep 1;
    !(call _isOperational) ||
    {isTouchingGround _heli} ||
    {diag_tickTime > _deadline}
  };
  if (!(call _isOperational)) then {
    _failureReason = "helicopter was lost while landing";
  } else {
    if (!isTouchingGround _heli) then {
      _failureReason = "helicopter could not land safely";
    } else {
      {
        if (alive _x) then {
          unassignVehicle _x;
          moveOut _x;
        };
      } forEach units _teamGroup;
    };
  };
};
if (_failureReason isNotEqualTo "") exitWith { [_failureReason] call _abort };

if (!_waterRecovery) then {
  {
    if (alive _x && {vehicle _x isEqualTo _x}) then {
      _x setUnitPos "MIDDLE";
      _x doMove (getPosATL _wreck);
    };
  } forEach units _teamGroup;

  _deadline = diag_tickTime + (RT_RIG_TIMEOUT max 60);
  waitUntil {
    uiSleep 1;
    isNull _wreck ||
    {!(call _isOperational)} ||
    {((units _teamGroup) findIf { alive _x && {vehicle _x isEqualTo _x} && {(_x distance2D _wreck) < 8} }) >= 0} ||
    {diag_tickTime > _deadline}
  };

  if (isNull _wreck) then {
    _failureReason = "wreck was removed before rigging";
  } else {
    if (!(call _isOperational)) then {
      _failureReason = "helicopter was lost before rigging";
    } else {
      if (((units _teamGroup) findIf { alive _x && {vehicle _x isEqualTo _x} && {(_x distance2D _wreck) < 8} }) < 0) then {
        _failureReason = "engineers could not reach the wreck";
      };
    };
  };

  if (_failureReason isEqualTo "") then {
    {
      if (alive _x && {vehicle _x isEqualTo _x}) then {
        _x playMoveNow "AinvPknlMstpSnonWnonDnon_medic_1";
      };
    } forEach units _teamGroup;
  };
} else {
  diag_log "[RT] Water recovery: engineers remain aboard for aerial rigging.";
};
if (_failureReason isNotEqualTo "") exitWith { [_failureReason] call _abort };

if (isClass (configFile >> "CfgAmmo" >> RT_SMOKE_TYPE)) then {
  _smoke = createVehicle [RT_SMOKE_TYPE, getPosATL _wreck, [], 0, "CAN_COLLIDE"];
};
uiSleep 6;

// Bring the aircraft to the safe LZ and load all surviving engineers before lift.
if (!_waterRecovery) then {
  if (!isTouchingGround _heli) then {
    if (isNull _landingPad) then {
      _landingPad = createVehicle ["Land_HelipadEmpty_F", _landingPos, [], 0, "CAN_COLLIDE"];
    };
    _heli doMove _landingPos;
    _heli land "GET IN";
    _deadline = diag_tickTime + (RT_LANDING_TIMEOUT max 60);
    waitUntil {
      uiSleep 1;
      !(call _isOperational) ||
      {isTouchingGround _heli} ||
      {diag_tickTime > _deadline}
    };
  };
  if (!(call _isOperational)) then {
    _failureReason = "helicopter was lost during team pickup";
  } else {
    if (!isTouchingGround _heli) then {
      _failureReason = "helicopter could not land for team pickup";
    } else {
      {
        if (alive _x) then {
          _x assignAsCargo _heli;
          _x moveInCargo _heli;
        };
      } forEach units _teamGroup;
    };
  };
};
if (_failureReason isNotEqualTo "") exitWith { [_failureReason] call _abort };

if (!isClass (configFile >> "CfgVehicles" >> RT_SLING_DUMMY_CLASS)) exitWith {
  [format ["invalid sling proxy class %1", RT_SLING_DUMMY_CLASS]] call _abort
};

_dummy = createVehicle [RT_SLING_DUMMY_CLASS, getPosATL _wreck, [], 0, "CAN_COLLIDE"];
if (isNull _dummy) exitWith { ["sling proxy could not be created"] call _abort };
_dummy hideObjectGlobal true;
_dummy allowDamage false;
_dummy enableRopeAttach true;

// The wreck must be the child of the slingable proxy so movement of the proxy
// carries the wreck. The old implementation attached these in reverse.
_wreck disableCollisionWith _dummy;
_wreck attachTo [_dummy, [0, 0, 0]];
private _usingSling = _heli setSlingLoad _dummy;

if (!_usingSling || {getSlingLoad _heli isNotEqualTo _dummy}) then {
  _heli setSlingLoad objNull;
  detach _wreck;
  deleteVehicle _dummy;
  _dummy = objNull;

  if (!RT_ALLOW_ATTACH_FALLBACK) then {
    _failureReason = "native sling loading failed and fallback is disabled";
  } else {
    private _bounds = boundingBoxReal _wreck;
    private _height = abs (((_bounds # 1) # 2) - ((_bounds # 0) # 2));
    _wreck disableCollisionWith _heli;
    _wreck attachTo [_heli, [0, 0, -((_height max 2) / 2 + 5)]];
  };
};
if (_failureReason isNotEqualTo "") exitWith { [_failureReason] call _abort };

_heli engineOn true;
_heli land "NONE";
_heliGroup setSpeedMode "FULL";
_heli flyInHeight RT_LIFT_ALT;
[] call _clearWaypoints;
private _returnWaypoint = _heliGroup addWaypoint [_basePos, 0];
_returnWaypoint setWaypointType "MOVE";
_returnWaypoint setWaypointSpeed "FULL";
_returnWaypoint setWaypointCompletionRadius 150;

_deadline = diag_tickTime + (RT_RTB_TIMEOUT max 60);
waitUntil {
  uiSleep 2;
  !(call _isOperational) ||
  {(_heli distance2D _basePos) < 300} ||
  {diag_tickTime > _deadline}
};
if (!(call _isOperational)) exitWith { ["helicopter was lost during return flight"] call _abort };
if (diag_tickTime > _deadline) exitWith { ["return flight timed out"] call _abort };

_heli setSlingLoad objNull;
detach _wreck;
if (!isNull _dummy) then {
  deleteVehicle _dummy;
  _dummy = objNull;
};

if (RT_DELETE_WRECK_ON_RTB) then {
  [_heli, _heliGroup, _teamGroup, _wreck, objNull, true, [_landingPad, _smoke]] call RT_fnc_cleanup;
} else {
  private _dropDirection = random 360;
  private _dropPos = _basePos vectorAdd [25 * sin _dropDirection, 25 * cos _dropDirection, 0];
  _dropPos set [2, 0];
  _wreck setPosATL _dropPos;
  _wreck setVectorUp (surfaceNormal _dropPos);
  [_heli, _heliGroup, _teamGroup, _wreck, objNull, false, [_landingPad, _smoke]] call RT_fnc_cleanup;
};

true
