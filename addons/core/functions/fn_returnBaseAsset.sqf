/* Lands the persistent aircraft and restores its personnel to ready status. */
if (!isServer) exitWith { false };
params [
  ["_heli", objNull, [objNull]],
  ["_heliGroup", grpNull, [grpNull]],
  ["_teamGroup", grpNull, [grpNull]],
  ["_repairWreck", objNull, [objNull]]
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

// Arma's helicopter AI may choose another clear touchdown point around a
// crowded rally even when landAt accepted the exact invisible pad. A grounded,
// stationary aircraft inside the rally compound is usable; requiring it to be
// almost on top of the marker only turns that valid landing into a long abort.
private _rallyLandingRadius = 120;
private _landingDeadline = diag_tickTime + (RT_LANDING_TIMEOUT max 60);
waitUntil {
  uiSleep 0.25;
  isNull _heli ||
  {!alive _heli} ||
  {!canMove _heli} ||
  {
    (_heli distance2D _basePos) < _rallyLandingRadius &&
    {isTouchingGround _heli} &&
    {vectorMagnitude (velocity _heli) < 3}
  } ||
  {diag_tickTime >= _landingDeadline}
};
if (
  isNull _heli ||
  {!alive _heli} ||
  {!isTouchingGround _heli} ||
  {(_heli distance2D _basePos) >= _rallyLandingRadius}
) exitWith { false };

_heli engineOn false;
_heli setFuel 1;
_heli setVehicleAmmo 1;
_heli setDamage 0;
_heli lock 3;

private _crewAssignments = +(_heli getVariable ["RT_crewAssignments", []]);
private _teamUnits = +(_heli getVariable ["RT_recoveryTeam", []]);
private _crewUnits = _crewAssignments apply {_x # 0};
private _personnel = (_crewUnits + _teamUnits) select {!isNull _x && {alive _x}};
private _repairOrigin = if (isNull _repairWreck) then {
  +_basePos
} else {
  +(_repairWreck getVariable ["RT_spawnPositionATL", getPosATL _repairWreck])
};
_repairOrigin set [2, 0];
private _useEngineerPickup =
  !isNull _repairWreck &&
  {_repairWreck isKindOf "LandVehicle"} &&
  {(_repairOrigin distance2D _basePos) > RT_ENGINEER_HELI_PICKUP_DISTANCE};
private _crewWaitsForRepair = !isNull _repairWreck;

// Keep the flight crew aboard during repair so they can clear the landing area
// before the restored vehicle drives out. On a long delivery they remain for
// pickup; on a short delivery they disembark after the service call.
private _initialExitPersonnel = [_personnel, _teamUnits] select _crewWaitsForRepair;
{
  unassignVehicle _x;
} forEach _initialExitPersonnel;
_initialExitPersonnel orderGetIn false;

private _exitDeadline = diag_tickTime + 30;
waitUntil {
  uiSleep 0.25;
  (_initialExitPersonnel findIf {vehicle _x isEqualTo _heli}) < 0 ||
  {diag_tickTime >= _exitDeadline}
};
{
  if (vehicle _x isEqualTo _heli) then {
    moveOut _x;
  };
} forEach _initialExitPersonnel;

private _serviceSucceeded = true;
if (!isNull _repairWreck) then {
  _serviceSucceeded = [
    _heli,
    _heliGroup,
    _teamGroup,
    _repairWreck,
    _basePos,
    _basePad,
    _useEngineerPickup
  ] call RT_fnc_serviceRecoveredVehicle;
  _heli setVariable ["RT_lastServiceSucceeded", _serviceSucceeded, true];
  if (!_serviceSucceeded) then {
    private _reportedServiceVehicle = if (isNull _repairWreck) then {
      missionNamespace getVariable ["RT_LAST_REPAIRED_VEHICLE", objNull]
    } else {
      _repairWreck
    };
    diag_log format [
      "[RT] Rally repair sequence was incomplete: vehicle=%1, phase=%2, position=%3.",
      _reportedServiceVehicle,
      _reportedServiceVehicle getVariable ["RT_servicePhase", "UNKNOWN"],
      if (isNull _reportedServiceVehicle) then {[]} else {getPosATL _reportedServiceVehicle}
    ];
  };
};

// A long-distance pickup returns with crew and engineers aboard. If service
// failed before takeoff, this also releases the crew that intentionally waited
// in the aircraft at the rally.
private _pickupReturnedToBase =
  !_crewWaitsForRepair ||
  {
    !isNull _heli &&
    {alive _heli} &&
    {(_heli distance2D _basePos) < 120} &&
    {isTouchingGround _heli}
  };
if (!_pickupReturnedToBase) exitWith { false };
if (_crewWaitsForRepair) then {
  if (
    isNull _heli ||
    {!alive _heli} ||
    {(_heli distance2D _basePos) >= 120} ||
    {!isTouchingGround _heli}
  ) then {
    _serviceSucceeded = false;
  };
  {
    unassignVehicle _x;
  } forEach _personnel;
  _personnel orderGetIn false;
  private _finalExitDeadline = diag_tickTime + 45;
  waitUntil {
    uiSleep 0.25;
    (_personnel findIf {vehicle _x isEqualTo _heli}) < 0 ||
    {diag_tickTime >= _finalExitDeadline}
  };
  {
    if (vehicle _x isEqualTo _heli) then {
      moveOut _x;
    };
  } forEach _personnel;
};

_heli engineOn false;

private _readyPositions = +(_heli getVariable ["RT_readyPositions", []]);
private _readyDirections = +(_heli getVariable ["RT_readyDirections", []]);
private _readyChairs = +(_heli getVariable ["RT_readyChairs", []]);
private _initialReadyPlacement = (_heli getVariable ["RT_baseReadyCycleCount", 0]) isEqualTo 0;
private _briefingCenter = +_basePos;
if (_readyPositions isNotEqualTo []) then {
  _briefingCenter = [0, 0, 0];
  {
    _briefingCenter = _briefingCenter vectorAdd _x;
  } forEach _readyPositions;
  _briefingCenter = _briefingCenter vectorMultiply (1 / count _readyPositions);
};
private _rallyArrivalRadius = 15;
{
  private _unit = _x;
  private _readyPos = _readyPositions param [_forEachIndex, _basePos];
  private _readyDir = _readyDirections param [_forEachIndex, markerDir RT_BASE_MARKER];
  private _readyChair = _readyChairs param [_forEachIndex, objNull];
  private _readyMovePos = if (_initialReadyPlacement) then {
    +_readyPos
  } else {
    _readyPos vectorAdd [
      5 * sin (_readyDir + 180),
      5 * cos (_readyDir + 180),
      0
    ]
  };
  if (!isNull _readyChair) then {
    _unit disableCollisionWith _readyChair;
  };
  _unit switchMove "";
  _unit stop false;
  _unit enableAI "MOVE";
  _unit setUnitPos "AUTO";
  if (_initialReadyPlacement) then {
    _unit setPosATL _readyPos;
    _unit setDir _readyDir;
    _unit disableAI "MOVE";
    _unit setUnitPos "UP";
    _unit switchMove "HubSittingChairA_idle1";
  };
  _unit setVariable ["RT_readyPosition", _readyMovePos];
  _unit setVariable ["RT_readySeatPosition", _readyPos];
  _unit setVariable ["RT_readyDirection", _readyDir];
} forEach _personnel;

// A waypoint on each existing group reliably releases vehicle crews into a
// pedestrian formation. Independent doMove orders are frequently ignored by
// pilots and cargo groups immediately after they leave the same aircraft.
private _readyWalkGroups = [];
if (!_initialReadyPlacement) then {
  private _issueReadyGroupMove = {
    params ["_walkGroup", "_walkUnits"];
    _walkUnits = _walkUnits select {!isNull _x && {alive _x}};
    if (_walkUnits isEqualTo []) exitWith {};
    private _actualWalkGroup = group (_walkUnits # 0);
    if (!isNull _actualWalkGroup) then {
      _walkGroup = _actualWalkGroup;
    };
    if (isNull _walkGroup) exitWith {};

    while {waypoints _walkGroup isNotEqualTo []} do {
      deleteWaypoint ((waypoints _walkGroup) # 0);
    };
    private _walkTarget = [0, 0, 0];
    {
      _walkTarget = _walkTarget vectorAdd (_x getVariable ["RT_readyPosition", _briefingCenter]);
    } forEach _walkUnits;
    _walkTarget = _walkTarget vectorMultiply (1 / count _walkUnits);
    _walkGroup setBehaviour "CARELESS";
    _walkGroup setCombatMode "BLUE";
    _walkGroup setSpeedMode "LIMITED";
    _walkGroup setFormation "FILE";
    private _walkWaypoint = _walkGroup addWaypoint [_walkTarget, 0];
    _walkWaypoint setWaypointType "MOVE";
    _walkWaypoint setWaypointSpeed "LIMITED";
    _walkWaypoint setWaypointBehaviour "CARELESS";
    _walkWaypoint setWaypointCompletionRadius 2;
    _walkGroup setCurrentWaypoint _walkWaypoint;
    _readyWalkGroups pushBack [_walkGroup, _walkTarget];
  };
  [_heliGroup, _crewUnits] call _issueReadyGroupMove;
  [_teamGroup, _teamUnits] call _issueReadyGroupMove;
};

// Walking from a nearby mission origin can legitimately take longer than the
// old 45-second timeout. Bound the wait from the longest actual route, and
// refresh a stalled group move instead of replacing locomotion with setPosATL.
private _maximumReadyDistance = 0;
{
  private _readyPos = _x getVariable ["RT_readyPosition", _basePos];
  _maximumReadyDistance = _maximumReadyDistance max (_x distance2D _readyPos);
} forEach _personnel;
private _readyDeadline = diag_tickTime + ([
  ((_maximumReadyDistance / 0.9) + 90) max 120 min 1200,
  2
] select _initialReadyPlacement);
private _lastReadyRefresh = diag_tickTime;
waitUntil {
  uiSleep 0.5;
  if ((diag_tickTime - _lastReadyRefresh) >= 20) then {
    {
      _x params ["_walkGroup", "_walkTarget"];
      if (!isNull _walkGroup) then {
        _walkGroup move _walkTarget;
      };
    } forEach _readyWalkGroups;
    _lastReadyRefresh = diag_tickTime;
  };
  (_personnel findIf {
    (_x distance2D _briefingCenter) > _rallyArrivalRadius
  }) < 0 ||
  {diag_tickTime >= _readyDeadline}
};

// Walk to the outside edge of the shelter first; the camo-net geometry can
// reject a path requested directly to a chair. From there, try the short step
// behind the assigned seat. A unit that cannot enter remains visibly at the
// rally edge instead of being teleported across the camp.
if (!_initialReadyPlacement) then {
  // The group waypoint has done the long-distance navigation. Release it
  // before issuing individual final approaches; otherwise wingmen can keep
  // formation outside the rally even after their leader reaches the target.
  {
    private _walkGroup = _x # 0;
    if (!isNull _walkGroup) then {
      while {waypoints _walkGroup isNotEqualTo []} do {
        deleteWaypoint ((waypoints _walkGroup) # 0);
      };
    };
  } forEach _readyWalkGroups;

  private _maximumSeatEntryDistance = 0;
  {
    private _readyPos = _readyPositions param [_forEachIndex, _basePos];
    private _readyDir = _readyDirections param [_forEachIndex, markerDir RT_BASE_MARKER];
    private _seatEntryPos = _readyPos vectorAdd [
      1.75 * sin (_readyDir + 180),
      1.75 * cos (_readyDir + 180),
      0
    ];
    _maximumSeatEntryDistance = _maximumSeatEntryDistance max (_x distance2D _seatEntryPos);
    _x stop false;
    _x enableAI "MOVE";
    _x doMove _seatEntryPos;
    _x setVariable ["RT_readyPosition", _seatEntryPos];
  } forEach _personnel;

  private _seatEntryDeadline = diag_tickTime + (((_maximumSeatEntryDistance / 0.9) + 45) max 60 min 240);
  waitUntil {
    uiSleep 0.5;
    (_personnel findIf {
      (_x distance2D (_x getVariable ["RT_readyPosition", _basePos])) > 2
    }) < 0 ||
    {diag_tickTime >= _seatEntryDeadline}
  };
};

private _allPersonnelReady = true;
{
  private _readyPos = _readyPositions param [_forEachIndex, _basePos];
  private _readyMovePos = _x getVariable ["RT_readyPosition", _readyPos];
  private _readyDir = _readyDirections param [_forEachIndex, markerDir RT_BASE_MARKER];
  if ((_x distance2D _readyMovePos) <= 2) then {
    if (!_initialReadyPlacement) then {
      // The unit has physically crossed the camp and reached the clear rear of
      // its chair. Align only this final seat-width step for the sitting pose.
      _x setPosATL _readyPos;
    };
    _x setDir _readyDir;
    _x disableAI "MOVE";
    _x setUnitPos "UP";
    _x switchMove "HubSittingChairA_idle1";
  } else {
    if ((_x distance2D _briefingCenter) > _rallyArrivalRadius) then {
      _allPersonnelReady = false;
    };
    _x stop false;
    _x enableAI "MOVE";
    _x doMove _readyPos;
  };
} forEach _personnel;

{
  private _walkGroup = _x # 0;
  if (!isNull _walkGroup) then {
    while {waypoints _walkGroup isNotEqualTo []} do {
      deleteWaypoint ((waypoints _walkGroup) # 0);
    };
  };
} forEach _readyWalkGroups;

if (!_allPersonnelReady) then {
  diag_log format [
    "[RT] Rally personnel are still walking after the ready timeout; no positional fallback was applied: remaining=%1.",
    _personnel select {
      (_x distance2D _briefingCenter) > _rallyArrivalRadius
    }
  ];
};

_heli setVariable ["RT_baseReady", true, true];
private _readyCycleCount = (_heli getVariable ["RT_baseReadyCycleCount", 0]) + 1;
_heli setVariable ["RT_baseReadyCycleCount", _readyCycleCount, true];
[format [
  "[RT] Persistent rally asset returned and ready: helicopter=%1, position=%2, personnel=%3, allAtBriefing=%4, serviceSucceeded=%5, cycle=%6.",
  _heli,
  getPosATL _heli,
  count _personnel,
  _allPersonnelReady,
  _serviceSucceeded,
  _readyCycleCount
]] call RT_fnc_debugLog;

true
