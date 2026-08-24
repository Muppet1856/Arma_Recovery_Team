/*
  Repairs a physically delivered wreck and returns a land vehicle to its
  recorded mission origin. The helicopter may collect the engineers after a
  long delivery. Returns true once the service sequence is complete.
*/
if (!isServer) exitWith { false };
params [
  ["_heli", objNull, [objNull]],
  ["_heliGroup", grpNull, [grpNull]],
  ["_teamGroup", grpNull, [grpNull]],
  ["_wreck", objNull, [objNull]],
  ["_basePos", [0, 0, 0], [[]], 3],
  ["_basePad", objNull, [objNull]],
  ["_useHelicopterPickup", false, [false]]
];

if (isNull _wreck) exitWith { false };
private _engineers = +(_heli getVariable [
  "RT_recoveryTeam",
  if (isNull _teamGroup) then {[]} else {units _teamGroup}
]);
_engineers = _engineers select {!isNull _x && {alive _x}};
if (_engineers isEqualTo []) exitWith {
  diag_log "[RT] Repair service failed: no surviving engineers were available.";
  false
};

private _clearRepairBay = {
  if (
    !isNull _heli &&
    {alive _heli} &&
    {(_heli distance2D _wreck) < 35} &&
    {((getPosATL _heli) # 2) < 15} &&
    {!isNull effectiveCommander _heli}
  ) then {
    while {!isNull _heliGroup && {waypoints _heliGroup isNotEqualTo []}} do {
      deleteWaypoint ((waypoints _heliGroup) # 0);
    };
    _heli setDamage 0;
    _heli setFuel 1;
    _heli limitSpeed 40;
    _heli engineOn true;
    _heli land "NONE";
    _heli flyInHeight 20;
    private _clearancePilot = effectiveCommander _heli;
    _clearancePilot stop false;
    _clearancePilot enableAI "MOVE";
    _clearancePilot doMove _basePos;
    private _clearanceWaypoint = _heliGroup addWaypoint [_basePos, 0];
    _clearanceWaypoint setWaypointType "MOVE";
    _clearanceWaypoint setWaypointSpeed "LIMITED";
    _clearanceWaypoint setWaypointCompletionRadius 15;
    private _clearanceDeadline = diag_tickTime + 120;
    waitUntil {
      uiSleep 0.5;
      isNull _heli ||
      {!alive _heli} ||
      {(_heli distance2D _wreck) >= 38} ||
      {((getPosATL _heli) # 2) >= 15} ||
      {diag_tickTime >= _clearanceDeadline}
    };

    if (
      !isNull _heli &&
      {alive _heli} &&
      {
        (_heli distance2D _wreck) >= 30 ||
        {((getPosATL _heli) # 2) >= 15}
      }
    ) then {
      while {waypoints _heliGroup isNotEqualTo []} do {
        deleteWaypoint ((waypoints _heliGroup) # 0);
      };
      private _standbyLandingAccepted = _heli landAt [_basePad, "LAND"];
      if (!_standbyLandingAccepted) then {
        _heli move _basePos;
        _heli land "LAND";
      };
      private _standbyLandingDeadline = diag_tickTime + (RT_LANDING_TIMEOUT max 90);
      waitUntil {
        uiSleep 0.25;
        isNull _heli ||
        {!alive _heli} ||
        {isTouchingGround _heli && {vectorMagnitude (velocity _heli) < 3}} ||
        {diag_tickTime >= _standbyLandingDeadline}
      };
    };
    [format [
      "[RT] Repair-bay flight clearance completed: helicopter=%1, wreckSeparation=%2m, atBase=%3, grounded=%4.",
      if (isNull _heli) then {[]} else {getPosATL _heli},
      if (isNull _heli) then {-1} else {round (_heli distance2D _wreck)},
      !isNull _heli && {(_heli distance2D _basePos) < 120},
      !isNull _heli && {isTouchingGround _heli}
    ]] call RT_fnc_debugLog;
  };
};

// Clear the helicopter before the engineers start walking; its collision
// footprint can otherwise pin the whole team beside the cargo ramp.
call _clearRepairBay;

private _origin = +(_wreck getVariable ["RT_spawnPositionATL", getPosATL _wreck]);
_origin set [2, 0];
private _repairPos = getPosATL _wreck;
private _workRadius = 4;
private _workCount = count _engineers;
{
  private _angle = (_forEachIndex * (360 / (_workCount max 1))) + 45;
  private _workPos = _wreck getRelPos [_workRadius, _angle];
  _workPos set [2, 0];
  private _emptyWorkPos = _workPos findEmptyPosition [0, 2, typeOf _x];
  if (_emptyWorkPos isNotEqualTo []) then {
    _workPos = _emptyWorkPos;
  };
  _x switchMove "";
  _x stop false;
  _x enableAI "MOVE";
  _x setUnitPos "MIDDLE";
  _x setBehaviour "CARELESS";
  _x doMove _workPos;
  _x setVariable ["RT_servicePosition", _workPos];
} forEach _engineers;

private _serviceTravelTimeout = 60 + round (
  (selectMax (_engineers apply {_x distance2D _wreck})) / 1.2
);
private _serviceDeadline = diag_tickTime + (_serviceTravelTimeout max 90 min 240);
waitUntil {
  uiSleep 0.5;
  (_engineers findIf {
    alive _x && {(_x distance2D _wreck) > 7}
  }) < 0 ||
  {diag_tickTime >= _serviceDeadline}
};

private _onSiteEngineers = _engineers select {
  alive _x && {vehicle _x isEqualTo _x} && {(_x distance2D _wreck) <= 8}
};
if (_onSiteEngineers isEqualTo []) exitWith {
  diag_log format [
    "[RT] Repair service failed: engineers could not walk to the delivered wreck at %1.",
    _repairPos
  ];
  false
};

_wreck setVariable ["RT_servicePhase", "REPAIRING", true];
{
  _x playMoveNow "AinvPknlMstpSnonWnonDnon_medic_1";
} forEach _onSiteEngineers;
[format [
  "[RT] Rally repair started: wreck=%1, repairBay=%2, engineers=%3.",
  _wreck,
  _repairPos,
  count _onSiteEngineers
]] call RT_fnc_debugLog;
uiSleep 12;

{
  _x switchMove "";
  _x setUnitPos "AUTO";
} forEach _onSiteEngineers;
private _wreckClass = typeOf _wreck;
private _wreckName = vehicleVarName _wreck;
private _wreckTextures = getObjectTextures _wreck;
private _wreckId = _wreck getVariable ["RT_E2E_ID", -1];
private _originDirection = _wreck getVariable ["RT_spawnDirection", getDir _wreck];
private _originVectorDir = +(_wreck getVariable ["RT_spawnVectorDir", vectorDir _wreck]);
private _originVectorUp = +(_wreck getVariable ["RT_spawnVectorUp", vectorUp _wreck]);

_wreck setDamage 0;
_wreck setFuel 1;
_wreck setVehicleAmmo 1;
_wreck engineOn false;

// Once a vehicle has crossed Arma's killed threshold, setDamage 0 repairs its
// model but does not make the object alive again. Rebuild the dead shell in the
// same repair-bay footprint after the visible engineer work so the result is a
// real vehicle that can be driven home.
if (!alive _wreck || {!canMove _wreck}) then {
  private _rebuildPos = getPosATL _wreck;
  _rebuildPos set [2, 0];
  _wreck hideObjectGlobal true;
  deleteVehicle _wreck;

  private _restored = createVehicle [_wreckClass, _rebuildPos, [], 0, "CAN_COLLIDE"];
  if (!isNull _restored) then {
    _restored setDir _originDirection;
    _restored setVectorUp (surfaceNormal _rebuildPos);
    _restored setPosATL _rebuildPos;
    _restored setVariable ["RT_spawnPositionATL", _origin, true];
    _restored setVariable ["RT_spawnDirection", _originDirection, true];
    _restored setVariable ["RT_spawnVectorDir", _originVectorDir, true];
    _restored setVariable ["RT_spawnVectorUp", _originVectorUp, true];
    if (_wreckId >= 0) then {
      _restored setVariable ["RT_E2E_ID", _wreckId, true];
    };
    {
      _restored setObjectTextureGlobal [_forEachIndex, _x];
    } forEach _wreckTextures;
    if (_wreckName isNotEqualTo "") then {
      _restored setVehicleVarName _wreckName;
      missionNamespace setVariable [_wreckName, _restored, true];
    };
    _wreck = _restored;
    [format [
      "[RT] Engineer rebuild replaced the irrecoverable dead shell in place: vehicle=%1, position=%2.",
      _wreckClass,
      getPosATL _wreck
    ]] call RT_fnc_debugLog;
  };
};

if (!isNull _wreck) then {
  _wreck setDamage 0;
  _wreck setFuel 1;
  _wreck setVehicleAmmo 1;
  _wreck engineOn false;
  _wreck setVariable ["RT_servicePhase", "REPAIRED", true];
  missionNamespace setVariable ["RT_LAST_REPAIRED_VEHICLE", _wreck, true];
};

if (!alive _wreck || {!canMove _wreck}) exitWith {
  diag_log format [
    "[RT] Repair service failed: %1 could not be restored to a driveable state.",
    typeOf _wreck
  ];
  false
};

[format [
  "[RT] Vehicle repaired by engineers at %1; mission origin=%2, originDistance=%3m.",
  getPosATL _wreck,
  _origin,
  round (_origin distance2D _basePos)
]] call RT_fnc_debugLog;

// Aircraft and ships remain serviced at the rally repair bay. Only a land
// vehicle can complete the requested road return under engineer control.
if (!(_wreck isKindOf "LandVehicle") || {surfaceIsWater _origin}) exitWith {
  _wreck setVariable ["RT_servicePhase", "REPAIRED_AT_BASE", true];
  true
};

if ((_wreck distance2D _origin) <= 15) exitWith {
  _wreck setVariable ["RT_servicePhase", "RETURNED_TO_ORIGIN", true];
  _wreck setVariable ["RT_returnToOriginSucceeded", true, true];
  true
};

// Check again before the vehicle departs in case the AI landing drifted back
// toward the repair bay while the engineers were working.
call _clearRepairBay;

private _driver = _engineers # 0;
private _cargoCapacity = count (fullCrew [_wreck, "cargo", true]);
private _passengers = (_engineers - [_driver]) select [0, _cargoCapacity];
private _travelTeam = [_driver] + _passengers;
private _originalTeamGroup = _teamGroup;
if (!isNull _originalTeamGroup) then {
  _originalTeamGroup deleteGroupWhenEmpty false;
};
private _driveGroup = createGroup [side (group _driver), true];
_travelTeam joinSilent _driveGroup;
_driveGroup selectLeader _driver;
_driveGroup setBehaviour "CARELESS";
_driveGroup setCombatMode "BLUE";
_driveGroup setSpeedMode "NORMAL";

_driver stop false;
_driver assignAsDriver _wreck;
{
  _x assignAsCargo _wreck;
} forEach _passengers;
_travelTeam orderGetIn true;

private _boardingDeadline = diag_tickTime + 90;
waitUntil {
  uiSleep 0.5;
  (_travelTeam findIf {vehicle _x isNotEqualTo _wreck}) < 0 ||
  {diag_tickTime >= _boardingDeadline}
};
if ((_travelTeam findIf {vehicle _x isNotEqualTo _wreck}) >= 0) exitWith {
  {
    unassignVehicle _x;
    if (!isNull _originalTeamGroup) then {
      [_x] joinSilent _originalTeamGroup;
    };
  } forEach _travelTeam;
  deleteGroup _driveGroup;
  if (!isNull _originalTeamGroup) then {
    _originalTeamGroup deleteGroupWhenEmpty true;
  };
  diag_log "[RT] Repaired-vehicle return failed: the engineer team could not board normally.";
  _wreck setVariable ["RT_returnToOriginSucceeded", false, true];
  false
};

_wreck setVariable ["RT_servicePhase", "RETURNING_TO_ORIGIN", true];
private _driveWaypoint = _driveGroup addWaypoint [_origin, 0];
_driveWaypoint setWaypointType "MOVE";
_driveWaypoint setWaypointSpeed "NORMAL";
_driveWaypoint setWaypointBehaviour "CARELESS";
_driveWaypoint setWaypointCompletionRadius 15;
_wreck limitSpeed 45;
_wreck engineOn true;
_driver stop false;
_driver doMove _origin;
private _driveDistance = _wreck distance2D _origin;
private _driveDeadline = diag_tickTime + (((_driveDistance / 2.5) + 180) max 300 min 1200);
private _lastDriveRefresh = diag_tickTime;
[format [
  "[RT] Engineer-driven return started: vehicle=%1, from=%2, destination=%3, distance=%4m, passengers=%5.",
  _wreck,
  getPosATL _wreck,
  _origin,
  round _driveDistance,
  count _passengers
]] call RT_fnc_debugLog;
waitUntil {
  uiSleep 1;
  if ((diag_tickTime - _lastDriveRefresh) >= 20) then {
    if (!isNull _wreck && {alive _wreck} && {!isNull driver _wreck}) then {
      (driver _wreck) stop false;
      (driver _wreck) doMove _origin;
      _driveGroup move _origin;
    };
    _lastDriveRefresh = diag_tickTime;
  };
  isNull _wreck ||
  {!alive _wreck} ||
  {!canMove _wreck} ||
  {isNull driver _wreck} ||
  {(_wreck distance2D _origin) <= 18} ||
  {diag_tickTime >= _driveDeadline}
};

private _driveSucceeded =
  !isNull _wreck &&
  {alive _wreck} &&
  {canMove _wreck} &&
  {(_wreck distance2D _origin) <= 18};
if (!_driveSucceeded) exitWith {
  _wreck limitSpeed 1e6;
  _wreck engineOn false;
  {
    unassignVehicle _x;
  } forEach _travelTeam;
  _travelTeam orderGetIn false;
  uiSleep 1;
  {
    if (vehicle _x isEqualTo _wreck) then { moveOut _x; };
    if (!isNull _originalTeamGroup) then {
      [_x] joinSilent _originalTeamGroup;
    };
  } forEach _travelTeam;
  deleteGroup _driveGroup;
  if (!isNull _originalTeamGroup) then {
    _originalTeamGroup deleteGroupWhenEmpty true;
  };
  _wreck setVariable ["RT_returnToOriginSucceeded", false, true];
  diag_log format [
    "[RT] Repaired-vehicle return failed before reaching its origin: position=%1, destination=%2.",
    getPosATL _wreck,
    _origin
  ];
  false
};

doStop _driver;
_wreck limitSpeed 1e6;
_wreck engineOn false;
{
  unassignVehicle _x;
} forEach _travelTeam;
_travelTeam orderGetIn false;
private _exitDeadline = diag_tickTime + 30;
waitUntil {
  uiSleep 0.25;
  (_travelTeam findIf {vehicle _x isEqualTo _wreck}) < 0 ||
  {diag_tickTime >= _exitDeadline}
};
{
  if (vehicle _x isEqualTo _wreck) then { moveOut _x; };
  _x stop false;
  if (!isNull _originalTeamGroup) then {
    [_x] joinSilent _originalTeamGroup;
  };
} forEach _travelTeam;
deleteGroup _driveGroup;
if (!isNull _originalTeamGroup) then {
  _originalTeamGroup deleteGroupWhenEmpty true;
};

_wreck setVariable ["RT_servicePhase", "RETURNED_TO_ORIGIN", true];
_wreck setVariable ["RT_returnToOriginSucceeded", true, true];
[format [
  "[RT] Repaired vehicle delivered under engineer control: position=%1, destination=%2, error=%3m.",
  getPosATL _wreck,
  _origin,
  (_wreck distance2D _origin) toFixed 2
]] call RT_fnc_debugLog;

if (!_useHelicopterPickup) exitWith { true };
if (
  isNull _heli ||
  {!alive _heli} ||
  {!canMove _heli} ||
  {isNull effectiveCommander _heli}
) exitWith {
  diag_log "[RT] Engineer pickup skipped: the recovery helicopter is unavailable.";
  false
};

private _pickupPos = [
  _origin,
  25,
  100,
  20,
  0,
  0.25,
  0,
  [],
  [_origin, _origin]
] call BIS_fnc_findSafePos;
if ((_pickupPos distance2D _origin) < 15) then {
  _pickupPos = _origin getPos [45, (_origin getDir _basePos) + 90];
};
private _emptyPickup = _pickupPos findEmptyPosition [0, 20, typeOf _heli];
if (_emptyPickup isNotEqualTo []) then {
  _pickupPos = _emptyPickup;
};
_pickupPos set [2, 0];
private _pickupPad = createVehicle ["Land_HelipadEmpty_F", _pickupPos, [], 0, "CAN_COLLIDE"];

{
  _x stop false;
  _x enableAI "MOVE";
  _x setUnitPos "AUTO";
  _x doMove _pickupPos;
} forEach _travelTeam;

while {!isNull _heliGroup && {waypoints _heliGroup isNotEqualTo []}} do {
  deleteWaypoint ((waypoints _heliGroup) # 0);
};
_heli engineOn true;
_heli land "NONE";
_heli flyInHeight RT_CRUISE_ALT;
_heliGroup setSpeedMode "FULL";
private _pickupWaypoint = _heliGroup addWaypoint [_pickupPos, 0];
_pickupWaypoint setWaypointType "MOVE";
_pickupWaypoint setWaypointSpeed "FULL";
_pickupWaypoint setWaypointCompletionRadius 80;
private _pickupTransitDeadline = diag_tickTime + (RT_RTB_TIMEOUT max 120);
waitUntil {
  uiSleep 0.5;
  isNull _heli ||
  {!alive _heli} ||
  {!canMove _heli} ||
  {(_heli distance2D _pickupPos) < 100} ||
  {diag_tickTime >= _pickupTransitDeadline}
};

private _pickupSucceeded = false;
if (!isNull _heli && {alive _heli} && {canMove _heli} && {(_heli distance2D _pickupPos) < 120}) then {
  while {waypoints _heliGroup isNotEqualTo []} do {
    deleteWaypoint ((waypoints _heliGroup) # 0);
  };
  // Protect the aircraft only while native AI performs the scripted touchdown
  // and vertical departure. Heavy helicopters can otherwise acquire fatal
  // contact damage on an apparently controlled off-field pickup.
  _heli allowDamage false;
  _heli limitSpeed 30;
  private _pickupLandingAccepted = _heli landAt [_pickupPad, "GET IN"];
  if (!_pickupLandingAccepted) then {
    _heli move _pickupPos;
    _heli land "GET IN";
  };
  private _pickupLandingDeadline = diag_tickTime + (RT_LANDING_TIMEOUT max 90);
  waitUntil {
    uiSleep 0.25;
    isNull _heli ||
    {!alive _heli} ||
    {isTouchingGround _heli} ||
    {diag_tickTime >= _pickupLandingDeadline}
  };
  if (!isNull _heli && {alive _heli} && {isTouchingGround _heli}) then {
    {
      _x assignAsCargo _heli;
    } forEach _travelTeam;
    _travelTeam orderGetIn true;
    private _pickupBoardDeadline = diag_tickTime + 120;
    waitUntil {
      uiSleep 0.5;
      (_travelTeam findIf {vehicle _x isNotEqualTo _heli}) < 0 ||
      {diag_tickTime >= _pickupBoardDeadline}
    };
    _pickupSucceeded = (_travelTeam findIf {vehicle _x isNotEqualTo _heli}) < 0;
  };
};

[format [
  "[RT] Long-distance engineer pickup completed: success=%1, LZ=%2, engineers=%3.",
  _pickupSucceeded,
  _pickupPos,
  count _travelTeam
]] call RT_fnc_debugLog;

// Bring the aircraft home even if one engineer could not board. Nobody is
// moved into cargo or repositioned to hide a pathfinding failure.
while {!isNull _heliGroup && {waypoints _heliGroup isNotEqualTo []}} do {
  deleteWaypoint ((waypoints _heliGroup) # 0);
};
if (!isNull _heli && {alive _heli}) then {
  // The heavy helicopter can acquire mobility damage on an AI-selected pickup
  // touchdown even when the landing looks controlled. The engineers are now
  // aboard, so service it before asking the pilot to lift again.
  _heli setDamage 0;
  _heli setFuel 1;
  _heli setVehicleAmmo 1;
  _heli limitSpeed 3;
  _heli engineOn true;
  _heli land "NONE";
  private _homePilot = effectiveCommander _heli;
  if (!isNull _homePilot) then {
    doStop _homePilot;
    _homePilot enableAI "MOVE";
  };

  // A GET IN landing leaves the pilot in the landing FSM and it may shut the
  // engine down after one engineOn command. Reassert power while climbing
  // vertically clear, matching the proven sling-pickup departure sequence.
  private _homeTakeoffHeight = 30;
  private _homeClearanceHeight = 20;
  _heli flyInHeight [_homeTakeoffHeight, true];
  private _homeTakeoffDeadline = diag_tickTime + 60;
  waitUntil {
    uiSleep 0.1;
    if (!isNull _heli && {alive _heli}) then {
      _heli engineOn true;
    };
    isNull _heli ||
    {!alive _heli} ||
    {((getPosATL _heli) # 2) >= _homeClearanceHeight} ||
    {diag_tickTime >= _homeTakeoffDeadline}
  };
  [format [
    "[RT] Engineer-pickup vertical departure completed: position=%1, alive=%2, canMove=%3, engineOn=%4.",
    if (isNull _heli) then {[]} else {getPosATL _heli},
    !isNull _heli && {alive _heli},
    !isNull _heli && {canMove _heli},
    !isNull _heli && {isEngineOn _heli}
  ]] call RT_fnc_debugLog;

  if (!isNull _heli && {alive _heli}) then {
    _heli allowDamage true;
  };
  _heli limitSpeed 1e6;
  _heli land "NONE";
  _heli flyInHeight RT_CRUISE_ALT;
  _heliGroup setBehaviour "CARELESS";
  _heliGroup setCombatMode "BLUE";
  _heliGroup setSpeedMode "FULL";
  if (!isNull _homePilot) then {
    _homePilot stop false;
    _homePilot doMove _basePos;
  };
  _heli move _basePos;
  private _homeWaypoint = _heliGroup addWaypoint [_basePos, 0];
  _homeWaypoint setWaypointType "MOVE";
  _homeWaypoint setWaypointSpeed "FULL";
  _homeWaypoint setWaypointCompletionRadius 75;
  private _homeDeadline = diag_tickTime + (RT_RTB_TIMEOUT max 120);
  [format [
    "[RT] Engineer-pickup return flight started: from=%1, base=%2, canMove=%3.",
    getPosATL _heli,
    _basePos,
    canMove _heli
  ]] call RT_fnc_debugLog;
  private _lastHomeRefresh = diag_tickTime;
  waitUntil {
    uiSleep 0.5;
    if (
      !isNull _heli &&
      {alive _heli} &&
      {(diag_tickTime - _lastHomeRefresh) >= 5} &&
      {(_heli distance2D _basePos) >= 100}
    ) then {
      _heli engineOn true;
      _heli land "NONE";
      _heli flyInHeight RT_CRUISE_ALT;
      _heli move _basePos;
      if (!isNull _homePilot) then {
        _homePilot stop false;
        _homePilot enableAI "MOVE";
        _homePilot doMove _basePos;
      };
      _lastHomeRefresh = diag_tickTime;
    };
    isNull _heli ||
    {!alive _heli} ||
    {(_heli distance2D _basePos) < 100} ||
    {diag_tickTime >= _homeDeadline}
  };
  [format [
    "[RT] Engineer-pickup return transit ended: position=%1, baseDistance=%2m, alive=%3, canMove=%4, engineOn=%5, timedOut=%6.",
    if (isNull _heli) then {[]} else {getPosATL _heli},
    if (isNull _heli) then {-1} else {round (_heli distance2D _basePos)},
    !isNull _heli && {alive _heli},
    !isNull _heli && {canMove _heli},
    !isNull _heli && {isEngineOn _heli},
    diag_tickTime >= _homeDeadline
  ]] call RT_fnc_debugLog;
  if (!isNull _heli && {alive _heli} && {canMove _heli} && {(_heli distance2D _basePos) < 120}) then {
    while {waypoints _heliGroup isNotEqualTo []} do {
      deleteWaypoint ((waypoints _heliGroup) # 0);
    };
    _heli limitSpeed 30;
    private _homeLandingAccepted = _heli landAt [_basePad, "LAND"];
    if (!_homeLandingAccepted) then {
      _heli move _basePos;
      _heli land "LAND";
    };
    private _homeLandingDeadline = diag_tickTime + (RT_LANDING_TIMEOUT max 90);
    waitUntil {
      uiSleep 0.25;
      isNull _heli ||
      {!alive _heli} ||
      {isTouchingGround _heli && {vectorMagnitude (velocity _heli) < 3}} ||
      {diag_tickTime >= _homeLandingDeadline}
    };
  };
};

deleteVehicle _pickupPad;
if (!isNull _heli && {alive _heli}) then {
  _heli allowDamage true;
};
private _aircraftReturned =
  !isNull _heli &&
  {alive _heli} &&
  {(_heli distance2D _basePos) < 120} &&
  {isTouchingGround _heli};
_wreck setVariable ["RT_engineerPickupSucceeded", _pickupSucceeded, true];
if (!_pickupSucceeded && {_aircraftReturned}) then {
  ["[RT] Engineer pickup was incomplete; the team will continue walking back to the rally."] call RT_fnc_debugLog;
};
_aircraftReturned
