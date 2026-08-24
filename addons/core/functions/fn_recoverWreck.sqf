/* Runs one complete, bounded recovery operation. Returns true on success. */
if (!isServer) exitWith { false };
params [["_wreck", objNull, [objNull]]];

if (isNull _wreck || {alive _wreck}) exitWith { false };
private _rallyMode = (markerType RT_BASE_MARKER) isNotEqualTo "";
private _configuredMode = toUpper (missionNamespace getVariable ["RT_RECOVERY_MODE", "REPAIR"]);
private _respawnMode =
  !_rallyMode ||
  {_configuredMode isEqualTo "RESPAWN"};
if (!_rallyMode && {_configuredMode isNotEqualTo "RESPAWN"}) then {
  ["[RT] Markerless mode overrides the repair outcome and will remove the wreck off-map."] call RT_fnc_debugLog;
};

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
private _persistentAsset = _heli getVariable ["RT_isPersistentBaseAsset", false];
private _teamUnits = +(_heli getVariable [
  "RT_recoveryTeam",
  _teamGroup getVariable ["RT_recoveryTeam", units _teamGroup]
]);
private _basePos = _spawned # 3;
private _wreckRestATLHeight = (getPosATL _wreck) # 2;
private _repairBayPos = +_basePos;
private _dummy = objNull;
private _landingPad = objNull;
private _insertionPad = objNull;
private _smoke = objNull;
private _failureReason = "";
private _rigger = objNull;
private _fireSuppressed = false;

if (!_respawnMode) then {
  // Keep the repair bay clear of the helipad and briefing post. Candidates are
  // tested nearest-first around the rally, starting opposite the default
  // briefing-area side, and must leave a rotor corridor above the load.
  private _baseDirection = markerDir RT_BASE_MARKER;
  private _repairCandidates = [];
  for "_radius" from 50 to 140 step 15 do {
    for "_angleIndex" from 0 to 15 do {
      private _bearing = _baseDirection - 90 + (_angleIndex * 22.5);
      _repairCandidates pushBack (_basePos vectorAdd [
        _radius * sin _bearing,
        _radius * cos _bearing,
        0
      ]);
    };
  };
  private _selectedRepairBay = [];
  {
    if (_selectedRepairBay isEqualTo [] && {!surfaceIsWater _x}) then {
      private _candidate = _x findEmptyPosition [0, 12, typeOf _wreck];
      if (_candidate isNotEqualTo [] && {!surfaceIsWater _candidate}) then {
        _candidate set [2, 0];
        private _rotorBlocked = nearestTerrainObjects [
          _candidate,
          ["TREE", "SMALL TREE", "BUILDING", "HOUSE", "ROCK", "ROCKS", "POWER LINES"],
          24,
          false,
          true
        ] isNotEqualTo [];
        private _bayBlocked = nearestObjects [
          _candidate,
          ["House", "Building", "Wall", "Static", "ThingX"],
          12,
          true
        ] isNotEqualTo [];
        if (!_rotorBlocked && {!_bayBlocked} && {((surfaceNormal _candidate) # 2) >= 0.85}) then {
          _selectedRepairBay = _candidate;
        };
      };
    };
  } forEach _repairCandidates;
  if (_selectedRepairBay isEqualTo []) then {
    _failureReason = "no clear rally repair bay was found within 140 metres";
  } else {
    _repairBayPos = _selectedRepairBay;
    _wreck setVariable ["RT_repairBayPosition", _repairBayPos, true];
    [format [
      "[RT] Rally repair bay selected: position=%1, baseDistance=%2m.",
      _repairBayPos,
      round (_repairBayPos distance2D _basePos)
    ]] call RT_fnc_debugLog;
  };
};

private _isOperational = {
  if (isNull _heli || {!alive _heli}) exitWith { false };
  if (canMove _heli) exitWith { true };

  // canMove can transiently report false during a low native hover even when
  // the aircraft has no physical failure. Accept that advisory false only
  // while every independent health signal remains clean; a dead pilot, fuel
  // loss, engine shutdown, or critical hitpoint still aborts immediately.
  private _hitPointData = getAllHitPointsDamage _heli;
  private _hitPointValues = _hitPointData param [2, []];
  private _maximumHitPointDamage = 0;
  {
    _maximumHitPointDamage = _maximumHitPointDamage max _x;
  } forEach _hitPointValues;
  private _pilot = effectiveCommander _heli;
  !isNull _pilot &&
  {alive _pilot} &&
  {isEngineOn _heli} &&
  {fuel _heli > 0.05} &&
  {damage _heli < 0.5} &&
  {_maximumHitPointDamage < 0.5}
};
private _abort = {
  params ["_reason"];
  private _pilot = if (isNull _heli) then {objNull} else {effectiveCommander _heli};
  private _hitPointData = if (isNull _heli) then {[]} else {getAllHitPointsDamage _heli};
  private _hitPointValues = _hitPointData param [2, []];
  private _maximumHitPointDamage = 0;
  {
    _maximumHitPointDamage = _maximumHitPointDamage max _x;
  } forEach _hitPointValues;
  diag_log format [
    "[RT] Recovery aborted: %1; helicopter=%2, alive=%3, canMove=%4, damage=%5, position=%6, engineOn=%7, pilotAlive=%8, fuel=%9, maximumHitPointDamage=%10, hitPointDamage=%11.",
    _reason,
    _heli,
    !isNull _heli && {alive _heli},
    !isNull _heli && {canMove _heli},
    if (isNull _heli) then {-1} else {damage _heli},
    if (isNull _heli) then {[]} else {getPosATL _heli},
    !isNull _heli && {isEngineOn _heli},
    !isNull _pilot && {alive _pilot},
    if (isNull _heli) then {-1} else {fuel _heli},
    _maximumHitPointDamage,
    _hitPointData
  ];
  [_heli, _heliGroup, _teamGroup, _wreck, _dummy, false, [_landingPad, _insertionPad, _smoke]] call RT_fnc_cleanup;
  false
};
private _clearWaypoints = {
  while { waypoints _heliGroup isNotEqualTo [] } do {
    deleteWaypoint ((waypoints _heliGroup) # 0);
  };
};
private _suppressWreckFire = {
  if (!_fireSuppressed && {!isNull _wreck}) then {
    // ACE registers a burning wreck as a persistent server fire source. Remove
    // it only after the aircraft arrives, but before the team is exposed.
    _wreck inflame false;
    private _aceFireSuppressed = false;
    if (
      isClass (configFile >> "CfgPatches" >> "ace_fire") &&
      {!isNil "CBA_fnc_serverEvent"}
    ) then {
      private _aceFireKey = "ace_fire_wreck" + hashValue _wreck;
      private _aceFireSources = missionNamespace getVariable [
        "ace_fire_fireSources",
        createHashMap
      ];
      private _aceHasFireSource =
        _aceFireSources isEqualType createHashMap &&
        {hashValue _aceFireKey in _aceFireSources};
      if (_aceHasFireSource) then {
        ["ace_fire_removeFireSource", _aceFireKey] call CBA_fnc_serverEvent;
        _aceFireSuppressed = true;
      };
    };
    [_wreck] remoteExecCall ["RT_fnc_extinguishWreckVisuals", 0];
    _fireSuppressed = true;
    [format [
      "[RT] Arrival fire suppression applied: wreck=%1, aceFireSourceRemoved=%2, helicopterDistance=%3m.",
      _wreck,
      _aceFireSuppressed,
      round (_heli distance2D _wreck)
    ]] call RT_fnc_debugLog;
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
private _aceFastRopeAvailable =
  RT_ENABLE_FASTROPE &&
  {isClass (configFile >> "CfgPatches" >> "ace_fastroping")} &&
  {getNumber (configOf _heli >> "ace_fastroping_enabled") > 0} &&
  {!isNil {missionNamespace getVariable "ace_fastroping_fnc_deployAI"}};
private _advancedRappellingAvailable =
  RT_ENABLE_FASTROPE &&
  {isClass (configFile >> "CfgPatches" >> "AR_AdvancedRappelling")} &&
  {!isNil {missionNamespace getVariable "AR_Rappel_All_Cargo"}};
private _fastRopeAvailable =
  !_waterRecovery &&
  {_aceFastRopeAvailable || _advancedRappellingAvailable};
if (!_fastRopeAvailable && {!RT_ALLOW_LANDING_FALLBACK}) exitWith {
  ["fast-rope deployment is unavailable and landing is disabled"] call _abort
};
private _landingPos = +_wreckPos;
if (!_waterRecovery) then {
  _landingPos = [
    _wreckPos,
    45,
    100,
    25,
    0,
    0.25,
    0,
    [],
    [_wreckPos, _wreckPos]
  ] call BIS_fnc_findSafePos;
  // BIS_fnc_findSafePos returns its fallback when no candidate passes every
  // filter. Never accept the wreck itself as a Huron landing point.
  if ((_landingPos distance2D _wreckPos) < 35) then {
    private _landingDirection = (_wreckPos getDir _basePos) + 90;
    private _landingCandidate = _wreckPos vectorAdd [
      60 * sin _landingDirection,
      60 * cos _landingDirection,
      0
    ];
    if (surfaceIsWater _landingCandidate) then {
      _landingDirection = _landingDirection + 180;
      _landingCandidate = _wreckPos vectorAdd [
        60 * sin _landingDirection,
        60 * cos _landingDirection,
        0
      ];
    };
    private _emptyLanding = _landingCandidate findEmptyPosition [0, 25, typeOf _heli];
    _landingPos = if (_emptyLanding isEqualTo []) then {
      _landingCandidate
    } else {
      _emptyLanding
    };
  };
};
_landingPos set [2, 0];

private _insertionPos = +_landingPos;
if (_fastRopeAvailable) then {
  _insertionPos = [
    _wreckPos,
    5,
    15,
    5,
    0,
    0.5,
    0,
    [],
    [_wreckPos, _wreckPos]
  ] call BIS_fnc_findSafePos;
  _insertionPos set [2, 0];

  // A ground-level collision probe is not enough on jungle maps: flyInHeight
  // treats nearby canopy and tall terrain objects as an avoidance surface and
  // can hold the Huron above the reach of a 36 m rope. Search outward for a
  // genuine rotor-and-rope corridor. The engineers can walk from that clearing
  // to the wreck; the helicopter still never lands at the target.
  // Include the terminal controller's permitted horizontal offset plus the
  // Huron rotor footprint instead of validating only the nominal coordinate.
  private _clearanceRadius = 34;
  private _blockingTerrainTypes = [
    "TREE",
    "SMALL TREE",
    "BUILDING",
    "HOUSE",
    "ROCK",
    "ROCKS",
    "POWER LINES",
    "WALL"
  ];
  // Build a dense, distance-ordered radial lattice. Increase the sample count
  // on every outer ring so adjacent probes remain about 25 m apart instead of
  // becoming hundreds of metres apart and missing real clearings.
  private _maximumInsertionDistance = 600;
  private _hoverCandidates = [+_insertionPos];
  // Probe away from the rally first. A close wreck should not send the Huron
  // back across its own camp while it is trying to establish a rope hover.
  private _searchBearing = _basePos getDir _wreckPos;
  for "_searchRadius" from 25 to _maximumInsertionDistance step 25 do {
    private _sampleCount = (ceil ((2 * pi * _searchRadius) / 25)) max 12;
    private _angleStep = 360 / _sampleCount;
    for "_sampleIndex" from 0 to (_sampleCount - 1) do {
      private _angle = _searchBearing + (_sampleIndex * _angleStep);
      _hoverCandidates pushBack (_wreckPos vectorAdd [
        _searchRadius * sin _angle,
        _searchRadius * cos _angle,
        0
      ]);
    };
  };

  private _rotorClearInsertion = [];
  {
    private _candidate = _x;
    if (_rotorClearInsertion isEqualTo [] && {!surfaceIsWater _candidate}) then {
      private _probe = _candidate findEmptyPosition [0, 15, typeOf _heli];
      if (_probe isNotEqualTo [] && {!surfaceIsWater _probe}) then {
        _probe set [2, 0];
        private _terrainBlocked = nearestTerrainObjects [
          _probe,
          _blockingTerrainTypes,
          _clearanceRadius,
          false,
          true
        ] isNotEqualTo [];
        // nearestTerrainObjects does not include objects placed in Eden. Camp
        // buildings, barriers, tents, and props must also be outside the rotor
        // and rope corridor used by the terminal controller.
        private _placedObjectBlocked = nearestObjects [
          _probe,
          ["House", "Building", "Wall", "Static", "ThingX"],
          _clearanceRadius,
          true
        ] isNotEqualTo [];
        if (!_terrainBlocked && {!_placedObjectBlocked}) then {
          _rotorClearInsertion = _probe;
        };
      };
    };
  } forEach _hoverCandidates;
  if (_rotorClearInsertion isEqualTo []) then {
    _failureReason = format [
      "no canopy-clear fast-rope hover point was found within %1 m",
      _maximumInsertionDistance
    ];
  } else {
    _rotorClearInsertion set [2, 0];
    _insertionPos = _rotorClearInsertion;
    [format [
      "[RT] Canopy-clear insertion selected: position=%1, wreckDistance=%2m, clearanceRadius=%3m.",
      _insertionPos,
      (_insertionPos distance2D _wreckPos) toFixed 2,
      _clearanceRadius
    ]] call RT_fnc_debugLog;
  };
};

if (_failureReason isNotEqualTo "") exitWith {
  [_failureReason] call _abort
};

// Give the AI pilot a concrete landing reference before starting the final
// approach. Large helicopters can consider a bare move destination complete
// while still well outside a useful landing radius.
if (!_waterRecovery) then {
  _landingPad = createVehicle ["Land_HelipadEmpty_F", _landingPos, [], 0, "CAN_COLLIDE"];
  if (_fastRopeAvailable) then {
    _insertionPad = createVehicle ["Land_HelipadEmpty_F", _insertionPos, [], 0, "CAN_COLLIDE"];
  };
};

[format [
  "[RT] Approach ordered: helicopter=%1 at %2, wreck=%3, landingLZ=%4, insertionLZ=%5, fastRope=%6.",
  typeOf _heli,
  getPosATL _heli,
  _wreckPos,
  _landingPos,
  _insertionPos,
  _fastRopeAvailable
]] call RT_fnc_debugLog;

[] call _clearWaypoints;
_heli land "NONE";
// ACE's AI deployment uses 34.5 m ropes by default, so request a 30 m insertion
// shelf with several metres of rope margin. If the Huron AI retains its higher
// collision-avoidance shelf, the native controller can use a logged 9.9 m
// non-landing hover inside the canopy-clear corridor. Native setSlingLoad does
// not require a close vertical separation, so it uses the same controller.
private _fastRopeHoverHeight = if (_aceFastRopeAvailable) then {
  ((RT_HOVER_ALT min 32) max 24)
} else {
  ((RT_HOVER_ALT min 20) max 10)
};
// Native sling ropes are much shorter than ACE personnel ropes. Establishing
// the hookup from the 30 m insertion shelf makes setSlingLoad pull the proxy
// sharply upward. A 14 m pickup shelf keeps the wreck close to its resting
// height before the vertical lift begins.
private _slingHoverHeight = 14;
private _safeHoverHeight = (_slingHoverHeight max 10);
private _precisionHoverLocked = false;
private _precisionHoverPos = [0, 0, _fastRopeHoverHeight];
private _precisionHoverTarget = +_insertionPos;
private _precisionHoldHeight = _fastRopeHoverHeight;
private _lastPrecisionHoldCommand = -1;
private _precisionDescentArrest = false;
private _holdPrecisionHover = {
  if (_precisionHoverLocked && {call _isOperational}) then {
    // The pilot was captured with doStop. Refresh only the altitude and speed
    // constraints; never freeze the airframe or bypass rotor-driven flight.
    _heli engineOn true;
    if ((diag_tickTime - _lastPrecisionHoldCommand) >= 0.5) then {
      private _pilot = effectiveCommander _heli;
      if (!isNull _pilot) then {
        _pilot enableAI "MOVE";
        doStop _pilot;
      };
      private _position = getPosATL _heli;
      private _verticalSpeed = (velocity _heli) # 2;
      private _minimumHoldHeight = ((_precisionHoldHeight - 2.5) max 7.25);
      if (
        !_precisionDescentArrest &&
        {(_position # 2) < (_precisionHoldHeight - 0.9)} &&
        {_verticalSpeed < -0.5 || {(_position # 2) < _minimumHoldHeight}}
      ) then {
        _precisionDescentArrest = true;
        [format [
          "[RT] Precision hold descent arrest started at %1m ATL, verticalSpeed=%2m/s.",
          (_position # 2) toFixed 2,
          _verticalSpeed toFixed 2
        ]] call RT_fnc_debugLog;
      };
      if (
        _precisionDescentArrest &&
        {(_position # 2) >= (_precisionHoldHeight + 0.1)} &&
        {_verticalSpeed >= -0.4}
      ) then {
        _precisionDescentArrest = false;
        [format [
          "[RT] Precision hold descent arrested at %1m ATL.",
          (_position # 2) toFixed 2
        ]] call RT_fnc_debugLog;
      };
      private _holdHeight = [
        _precisionHoldHeight,
        ((_precisionHoldHeight + 10) min 45)
      ] select _precisionDescentArrest;
      _heli flyInHeight [_holdHeight, true];
      _heli limitSpeed 3;
      _lastPrecisionHoldCommand = diag_tickTime;
    };
  };
};
private _releasePrecisionHover = {
  private _wasPrecisionLocked = _precisionHoverLocked;
  _precisionHoverLocked = false;
  _precisionDescentArrest = false;
  private _pilot = effectiveCommander _heli;
  if (!isNull _pilot) then {
    _pilot enableAI "MOVE";
    _pilot doFollow (leader group _pilot);
  };
  _heli limitSpeed (2 * getNumber (configOf _heli >> "maxSpeed"));
  if (_wasPrecisionLocked) then {
    [format ["[RT] Precision hover released at %1.", getPosATL _heli]] call RT_fnc_debugLog;
  };
};

if (_fastRopeAvailable) then {
  // Phase 1: let the AI make only the gross movement into the target area.
  // It deliberately remains high; no landing command is issued here.
  private _grossHeight = ((_fastRopeHoverHeight + 15) max 35) min 45;
  _heli flyInHeight _grossHeight;
  _heliGroup setSpeedMode "LIMITED";
  _heli move _insertionPos;
  [format [
    "[RT] Gross fast-rope approach started: insertionLZ=%1, height=%2m.",
    _insertionPos,
    _grossHeight
  ]] call RT_fnc_debugLog;

  _deadline = diag_tickTime + (RT_LANDING_TIMEOUT max 60);
  waitUntil {
    uiSleep 0.25;
    isNull _wreck ||
    {!(call _isOperational)} ||
    {(_heli distance2D _insertionPos) < 80} ||
    {unitReady _heli} ||
    {diag_tickTime > _deadline}
  };

  if (isNull _wreck) then {
    _failureReason = "wreck was removed during gross fast-rope approach";
  } else {
    if (!(call _isOperational)) then {
      _failureReason = "helicopter was lost during gross fast-rope approach";
    };
  };

  private _grossDistance = _heli distance2D _insertionPos;
  if (
    _failureReason isEqualTo "" &&
    {diag_tickTime <= _deadline} &&
    {_grossDistance > 120} &&
    {_grossDistance <= 250}
  ) then {
    [format [
      "[RT] Gross fast-rope approach stopped %1m short; native hover controller will reacquire.",
      round _grossDistance
    ]] call RT_fnc_debugLog;
  };

  if (_failureReason isEqualTo "" && {
    diag_tickTime > _deadline || {_grossDistance > 250}
  }) then {
    [format [
      "[RT] Gross fast-rope approach stopped too far away; falling back to landing (distance=%1m).",
      round _grossDistance
    ]] call RT_fnc_debugLog;
    _fastRopeAvailable = false;
  };

  if (_fastRopeAvailable && {_failureReason isEqualTo ""}) then {
    // Refine the approach and establish the rope hover through the AI pilot.
    // The controller uses a through-point and captures with doStop only after
    // measured position and speed enter the Huron's terminal box. A 16 m
    // envelope accommodates the native Huron's repeatable terminal offset;
    // insertion search validates the correspondingly larger 34 m corridor.
    [] call _clearWaypoints;
    private _nativeHover = [
      _heli,
      _insertionPos,
      _fastRopeHoverHeight,
      RT_LANDING_TIMEOUT max 60,
      16,
      "fast-rope hover"
    ] call RT_fnc_nativePrecisionHover;
    if (!(_nativeHover # 0)) then {
      [format [
        "[RT] Native fast-rope hover failed; falling back to landing (position=%1, minimumDistance=%2m).",
        _nativeHover # 1,
        (_nativeHover # 2) toFixed 2
      ]] call RT_fnc_debugLog;
      _fastRopeAvailable = false;
    } else {
      _fastRopeHoverHeight = _nativeHover # 4;
      _precisionHoldHeight = _fastRopeHoverHeight;
      _precisionHoverLocked = true;
      _precisionDescentArrest = false;
      _precisionHoverPos = +(_nativeHover # 1);
      // Hold the telemetry-confirmed point. Nudging a low-hovering aircraft
      // toward the nominal coordinate can carry its rotor disc out of the
      // validated corridor after the ropes are deployed.
      _precisionHoverTarget = +(_nativeHover # 1);
      _lastPrecisionHoldCommand = diag_tickTime;
      [format [
        "[RT] Native precision hover accepted: helicopter=%1, target=%2, distance=%3m, maximumCaptureDrift=%4m, operatingHeight=%5m.",
        _precisionHoverPos,
        _insertionPos,
        (_heli distance2D _insertionPos) toFixed 2,
        (_nativeHover # 3) toFixed 2,
        _fastRopeHoverHeight
      ]] call RT_fnc_debugLog;
    };
  };
};

if (!_fastRopeAvailable && {!RT_ALLOW_LANDING_FALLBACK}) then {
  _failureReason = "precision fast-rope approach failed and landing is disabled";
};
if (!_fastRopeAvailable && {RT_ALLOW_LANDING_FALLBACK}) then {
  private _approachPos = [_landingPos, _wreckPos] select _waterRecovery;
  _heli flyInHeight RT_HOVER_ALT;
  _heli move _approachPos;
  if (RT_APPROACH_SLOW) then { _heliGroup setSpeedMode "LIMITED"; };
  uiSleep 3;

  _deadline = diag_tickTime + (RT_LANDING_TIMEOUT max 60);
  waitUntil {
    uiSleep 0.5;
    isNull _wreck ||
    {!(call _isOperational)} ||
    {unitReady _heli} ||
    {(_heli distance2D _approachPos) < 80} ||
    {diag_tickTime > _deadline}
  };
  if (isNull _wreck) then {
    _failureReason = "wreck was removed during approach";
  } else {
    if (!(call _isOperational)) then {
      _failureReason = "helicopter was lost during approach";
    };
  };
  if (_failureReason isEqualTo "" && {diag_tickTime > _deadline}) then {
    _failureReason = format [
      "landing-zone approach timed out (helicopter=%1, LZ=%2, distance=%3m, velocity=%4)",
      getPosATL _heli,
      _approachPos,
      round (_heli distance2D _approachPos),
      velocity _heli
    ];
  };
};
if (_failureReason isNotEqualTo "") exitWith { [_failureReason] call _abort };

// The aircraft has completed its target-area approach. Extinguish the wreck
// now so smoke/fire remains visible during transit but cannot ignite the team.
call _suppressWreckFire;

private _fastRoped = false;
if (_fastRopeAvailable) then {
  _fastRoped = [_heli, _teamUnits, _precisionHoverPos # 2] call RT_fnc_tryFastRope;
};
if (_fastRoped) then {
  private _deployedUnits = _teamUnits select { alive _x };
  _deadline = diag_tickTime + 90;
  waitUntil {
    uiSleep 0.1;
    call _holdPrecisionHover;
    !(call _isOperational) ||
    {(_deployedUnits findIf {
      alive _x && {
        vehicle _x isEqualTo _heli || {((getPosATL _x) # 2) > 3}
      }
    }) < 0} ||
    {diag_tickTime > _deadline}
  };
  _fastRoped = (call _isOperational) && {
    (_deployedUnits findIf {
      alive _x && {vehicle _x isNotEqualTo _heli} && {((getPosATL _x) # 2) <= 3}
    }) >= 0
  };
};
if (_precisionHoverLocked && {_fastRoped}) then {
  ["[RT] Precision hover maintained while the ground team rigs the wreck."] call RT_fnc_debugLog;
};

if (!_fastRoped && {!_waterRecovery} && {!RT_ALLOW_LANDING_FALLBACK}) then {
  _failureReason = "fast-rope deployment failed and landing is disabled";
};
if (!_fastRoped && {!_waterRecovery} && {RT_ALLOW_LANDING_FALLBACK}) then {
  call _releasePrecisionHover;
  [] call _clearWaypoints;
  _heliGroup setSpeedMode "LIMITED";
  private _landingAccepted = _heli landAt [_landingPad, "Land"];
  if (!_landingAccepted) then {
    ["[RT] landAt rejected the LZ; falling back to the standard land command."] call RT_fnc_debugLog;
    _heli move _landingPos;
    _heli land "LAND";
  };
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
      _failureReason = format [
        "helicopter could not land safely (helicopter=%1, LZ=%2, landAt=%3)",
        getPosATL _heli,
        _landingPos,
        landAt _heli
      ];
    } else {
      {
        if (alive _x) then {
          unassignVehicle _x;
          moveOut _x;
        };
      } forEach _teamUnits;
    };
  };
};
if (_failureReason isNotEqualTo "") exitWith { [_failureReason] call _abort };

if (!_waterRecovery) then {
  private _groundTeam = _teamUnits select {
    alive _x && {vehicle _x isEqualTo _x}
  };

  if (_groundTeam isEqualTo []) then {
    _failureReason = "no recovery personnel reached the landing zone";
  } else {
    _rigger = _groundTeam # 0;
    _rigger setUnitPos "MIDDLE";
    _rigger doMove _wreckPos;

    // The rigger works on the wreck while the remainder of the squad forms a
    // perimeter instead of all units colliding at the same destination.
    private _guards = _groundTeam - [_rigger];
    private _guardCount = (count _guards) max 1;
    {
      private _angle = (_forEachIndex * (360 / _guardCount)) + random 30;
      private _guardPos = _wreckPos vectorAdd [
        15 * sin _angle,
        15 * cos _angle,
        0
      ];
      _x setUnitPos "MIDDLE";
      _x doMove _guardPos;
    } forEach _guards;
    _teamGroup setBehaviour "AWARE";
    _teamGroup setCombatMode "YELLOW";
    {
      (group _x) setBehaviour "AWARE";
      (group _x) setCombatMode "YELLOW";
    } forEach _teamUnits;
  };

  if (_failureReason isEqualTo "") then {
    // A wreck may be under canopy or inside a settlement while the helicopter
    // uses a separate clearing. Preserve the configured rig timeout as the
    // minimum, then add enough time for a normal infantry walk from that LZ.
    private _rigTravelTimeout = 30 + round (
      (_insertionPos distance2D _wreckPos) / 1.2
    );
    _deadline = diag_tickTime + ((RT_RIG_TIMEOUT max 60) max _rigTravelTimeout);
    waitUntil {
      uiSleep 0.1;
      call _holdPrecisionHover;
      // Formation pathing can put a perimeter engineer on the wreck while the
      // originally selected rigger is blocked behind terrain or an object.
      // Rigging is a team role, so transfer it to any surviving engineer that
      // has already reached the verified work radius.
      private _onSiteRiggerIndex = _groundTeam findIf {
        alive _x &&
        {vehicle _x isEqualTo _x} &&
        {(_x distance2D _wreck) < 8}
      };
      if (_onSiteRiggerIndex >= 0) then {
        private _onSiteRigger = _groundTeam # _onSiteRiggerIndex;
        if (_onSiteRigger isNotEqualTo _rigger) then {
          [format [
            "[RT] Rigging role transferred to an engineer already at the wreck: previous=%1, replacement=%2.",
            _rigger,
            _onSiteRigger
          ]] call RT_fnc_debugLog;
          _rigger = _onSiteRigger;
        };
      };
      isNull _wreck ||
      {!(call _isOperational)} ||
      {isNull _rigger} ||
      {!alive _rigger} ||
      {(_rigger distance2D _wreck) < 8} ||
      {diag_tickTime > _deadline}
    };

    if (isNull _wreck) then {
      _failureReason = "wreck was removed before rigging";
    } else {
      if (!(call _isOperational)) then {
        _failureReason = "helicopter was lost before rigging";
      } else {
        if (isNull _rigger || {!alive _rigger} || {(_rigger distance2D _wreck) >= 8}) then {
          _failureReason = "rigger could not reach the wreck";
        };
      };
    };
  };

  if (_failureReason isEqualTo "") then {
    _rigger playMoveNow "AinvPknlMstpSnonWnonDnon_medic_1";
  };
} else {
  ["[RT] Water recovery: engineers remain aboard for aerial rigging."] call RT_fnc_debugLog;
};
if (_failureReason isNotEqualTo "") exitWith { [_failureReason] call _abort };

if (isClass (configFile >> "CfgAmmo" >> RT_SMOKE_TYPE)) then {
  _smoke = createVehicle [RT_SMOKE_TYPE, getPosATL _wreck, [], 0, "CAN_COLLIDE"];
};
_deadline = diag_tickTime + 6;
waitUntil {
  uiSleep 0.1;
  call _holdPrecisionHover;
  !(call _isOperational) || {diag_tickTime >= _deadline}
};

private _teamRecoveredByRope = false;
if (
  _fastRoped &&
  {_aceFastRopeAvailable} &&
  {_precisionHoverLocked} &&
  {call _isOperational}
) then {
  _teamRecoveredByRope = [
    _heli,
    _teamUnits,
    _precisionHoverPos,
    _fastRopeHoverHeight
  ] call RT_fnc_recoverTeamByRope;
};

if (!_teamRecoveredByRope && {!RT_ALLOW_LANDING_FALLBACK}) then {
  _failureReason = "rope recovery failed and landing is disabled";
};
if (_failureReason isNotEqualTo "") exitWith { [_failureReason] call _abort };

// Optional legacy fallback. No-landing recovery is the deployment default.
if (!_waterRecovery && {!_teamRecoveredByRope} && {RT_ALLOW_LANDING_FALLBACK}) then {
  // Rope recovery may leave the aircraft touching down or already moving
  // toward the pickup LZ. Clear the precision state in every fallback path so
  // the later sling approach cannot mistake this for a hover over the wreck.
  call _releasePrecisionHover;
  // A low stationary hover is not a valid boarding state. Releasing doStop
  // there can resume an old through-point command while the team waits below.
  // Require actual ground contact; otherwise explicitly land at the pickup LZ.
  private _pickupReady = isTouchingGround _heli;
  if (!_pickupReady) then {
    if (isNull _landingPad) then {
      _landingPad = createVehicle ["Land_HelipadEmpty_F", _landingPos, [], 0, "CAN_COLLIDE"];
    };
    _heli land "NONE";
    [] call _clearWaypoints;
    _heliGroup setSpeedMode "LIMITED";
    private _pickupPilot = effectiveCommander _heli;
    if (!isNull _pickupPilot) then {
      _pickupPilot doMove _landingPos;
    };
    private _pickupLandingAccepted = _heli landAt [_landingPad, "GetIn"];
    if (!_pickupLandingAccepted) then {
      _heli move _landingPos;
      _heli land "GET IN";
    };
    [format [
      "[RT] Team pickup landing ordered: LZ=%1, distanceFromWreck=%2m, landAt=%3.",
      _landingPos,
      round (_landingPos distance2D _wreckPos),
      _pickupLandingAccepted
    ]] call RT_fnc_debugLog;
    _deadline = diag_tickTime + (RT_LANDING_TIMEOUT max 60);
    waitUntil {
      uiSleep 0.5;
      !(call _isOperational) ||
      {isTouchingGround _heli} ||
      {diag_tickTime > _deadline}
    };
    _pickupReady = isTouchingGround _heli;
  };
  if (!(call _isOperational)) then {
    _failureReason = "helicopter was lost during team pickup";
  } else {
    if (!_pickupReady) then {
      _failureReason = "helicopter could not land for team pickup";
    } else {
      private _survivors = _teamUnits select { alive _x };
      {
        _x setUnitPos "AUTO";
        _x assignAsCargo _heli;
      } forEach _survivors;
      _survivors orderGetIn true;

      _deadline = diag_tickTime + 90;
      waitUntil {
        uiSleep 1;
        !(call _isOperational) ||
        {(_survivors findIf {vehicle _x isNotEqualTo _heli}) < 0} ||
        {diag_tickTime > _deadline}
      };

      // Preserve recovery progress if pathfinding around the wreck or rotor
      // disk prevents a survivor from completing the final boarding action.
      if ((call _isOperational) && {
        (_survivors findIf {vehicle _x isNotEqualTo _heli}) >= 0
      }) then {
        ["[RT] Team boarding timed out; moving remaining survivors into cargo."] call RT_fnc_debugLog;
        {
          if (vehicle _x isNotEqualTo _heli) then {
            _x moveInCargo _heli;
          };
        } forEach _survivors;
      };
    };
  };
};
if (_failureReason isNotEqualTo "") exitWith { [_failureReason] call _abort };

// Boarding can take long enough for native AI state to change underneath the
// landing sequence. Reassert release before deciding whether a gross sling
// approach is required.
call _releasePrecisionHover;

if (!isClass (configFile >> "CfgVehicles" >> RT_SLING_DUMMY_CLASS)) exitWith {
  [format ["invalid sling proxy class %1", RT_SLING_DUMMY_CLASS]] call _abort
};

private _wreckRigWorldPosition = getPosWorld _wreck;
private _wreckRigVectorDir = vectorDir _wreck;
private _wreckRigVectorUp = vectorUp _wreck;
_dummy = createVehicle [RT_SLING_DUMMY_CLASS, getPosATL _wreck, [], 0, "CAN_COLLIDE"];
if (isNull _dummy) exitWith { ["sling proxy could not be created"] call _abort };
_dummy hideObjectGlobal true;
_dummy allowDamage false;
_dummy enableRopeAttach true;
_dummy setPosWorld _wreckRigWorldPosition;
_dummy setVectorDirAndUp [_wreckRigVectorDir, _wreckRigVectorUp];

// The destroyed wreck cannot be passed directly to setSlingLoad. Keep it on
// the ground as a child of a live, hidden sling proxy while the helicopter is
// positioned precisely above it.
_wreck disableCollisionWith _dummy;
_wreck disableCollisionWith _heli;
_wreck attachTo [_dummy, [0, 0, 0]];
_wreck setVectorDirAndUp [_wreckRigVectorDir, _wreckRigVectorUp];

_heli engineOn true;
_heli land "NONE";
_heliGroup setSpeedMode "LIMITED";
[] call _clearWaypoints;

// If the landing fallback was used, first let the AI make the gross pickup
// movement. The normal fast-rope path is already within a few metres and skips
// this phase entirely.
private _pickupPos = getPosATL _dummy;
private _landingPickupUsed = !_waterRecovery && {!_teamRecoveredByRope};
if (!_precisionHoverLocked && {
  _landingPickupUsed ||
  {(_heli distance2D _pickupPos) > 80} ||
  {((getPosATL _heli) # 2) < 20}
}) then {
  private _pickupGrossHeight = ((_safeHoverHeight + 10) max 25) min 35;
  private _verticalClearanceHeight = (_pickupGrossHeight - 5) max 20;
  private _pilot = driver _heli;

  // A landing fallback can leave the Huron only a few metres from the wreck.
  // Climb vertically clear of it before issuing any lateral command so the
  // rotorcraft cannot drive through the wreck or sling proxy during takeoff.
  if (((getPosATL _heli) # 2) < _verticalClearanceHeight) then {
    if (!isNull _pilot) then {
      doStop _pilot;
    };
    _heli limitSpeed 3;
    _heli flyInHeight [_pickupGrossHeight, true];
    [format [
      "[RT] Vertical sling takeoff started: targetHeight=%1m, distance=%2m.",
      _pickupGrossHeight,
      round (_heli distance2D _pickupPos)
    ]] call RT_fnc_debugLog;
    _deadline = diag_tickTime + 45;
    waitUntil {
      uiSleep 0.1;
      _heli engineOn true;
      !(call _isOperational) ||
      {((getPosATL _heli) # 2) >= _verticalClearanceHeight} ||
      {diag_tickTime > _deadline}
    };
    call _releasePrecisionHover;
  };

  // Once airborne, make the gross lateral movement only when it is needed.
  // The terminal controller handles every pickup already inside 80 metres.
  if ((call _isOperational) && {(_heli distance2D _pickupPos) >= 80}) then {
    _heli land "NONE";
    _heli flyInHeight _pickupGrossHeight;
    _heli move _pickupPos;
    if (!isNull _pilot) then {
      _pilot enableAI "MOVE";
      _pilot doMove _pickupPos;
    };
    [format [
      "[RT] Gross sling approach started: target=%1, height=%2m, distance=%3m.",
      _pickupPos,
      _pickupGrossHeight,
      round (_heli distance2D _pickupPos)
    ]] call RT_fnc_debugLog;

    _deadline = diag_tickTime + 60;
    private _grossSlingStartedAt = diag_tickTime;
    private _lastGrossSlingCommand = diag_tickTime;
    waitUntil {
      uiSleep 0.25;
      private _grossVelocity = velocity _heli;
      private _grossHorizontalSpeed = sqrt (
        ((_grossVelocity # 0) ^ 2) + ((_grossVelocity # 1) ^ 2)
      );
      if (
        (diag_tickTime - _lastGrossSlingCommand) >= 5 &&
        {(_heli distance2D _pickupPos) >= 80} &&
        {_grossHorizontalSpeed < 2}
      ) then {
        _heli land "NONE";
        _heli flyInHeight _pickupGrossHeight;
        _heli move _pickupPos;
        if (!isNull _pilot) then {
          _pilot enableAI "MOVE";
          _pilot doMove _pickupPos;
        };
        _lastGrossSlingCommand = diag_tickTime;
        [format [
          "[RT] Gross sling approach command refreshed: distance=%1m, speed=%2m/s.",
          round (_heli distance2D _pickupPos),
          _grossHorizontalSpeed toFixed 2
        ]] call RT_fnc_debugLog;
      };
      !(call _isOperational) ||
      {(_heli distance2D _pickupPos) < 80} ||
      {
        (diag_tickTime - _grossSlingStartedAt) >= 10 &&
        {(_heli distance2D _pickupPos) <= 120} &&
        {_grossHorizontalSpeed <= 0.5}
      } ||
      {diag_tickTime > _deadline}
    };
    if (
      (call _isOperational) &&
      {(_heli distance2D _pickupPos) >= 80} &&
      {(_heli distance2D _pickupPos) <= 120} &&
      {diag_tickTime <= _deadline}
    ) then {
      [format [
        "[RT] Gross sling approach settled inside the terminal handoff envelope: distance=%1m; native hover will reacquire.",
        round (_heli distance2D _pickupPos)
      ]] call RT_fnc_debugLog;
    };
  };
};
if (_failureReason isNotEqualTo "") exitWith { [_failureReason] call _abort };

if (!(call _isOperational)) then {
  _failureReason = "helicopter was lost during sling approach";
} else {
  if ((_heli distance2D _pickupPos) > 120) then {
    _failureReason = format [
      "helicopter could not reach the wreck for sling hookup (distance=%1m)",
      round (_heli distance2D _pickupPos)
    ];
  };
};
if (_failureReason isNotEqualTo "") exitWith { [_failureReason] call _abort };

// Reposition over the sling proxy through the same rotor-driven controller
// used for insertion. A close native-controller miss can still use the
// configured attach fallback; a distant miss aborts the recovery.
call _releasePrecisionHover;
[] call _clearWaypoints;
_precisionHoldHeight = _slingHoverHeight;
private _nativePickup = [
  _heli,
  _pickupPos,
  _slingHoverHeight,
  // A wide Huron pass can take nearly two minutes to settle before the
  // bounded recenter is eligible. Keep the 50 m terminal requirement, but
  // allow that native maneuver to finish instead of timing out mid-pass.
  150,
  50,
  "sling hover",
  false,
  true
] call RT_fnc_nativePrecisionHover;
if (_nativePickup # 0) then {
  _slingHoverHeight = _nativePickup # 4;
  _precisionHoldHeight = _slingHoverHeight;
  _precisionHoverLocked = true;
  _precisionDescentArrest = false;
  _precisionHoverPos = +(_nativePickup # 1);
  _precisionHoverTarget = +(_nativePickup # 1);
  _lastPrecisionHoldCommand = diag_tickTime;
} else {
  [format [
    "[RT] Native sling hover missed its terminal box: position=%1, minimumDistance=%2m.",
    _nativePickup # 1,
    (_nativePickup # 2) toFixed 2
  ]] call RT_fnc_debugLog;
  if ((_heli distance2D _pickupPos) >= 50) then {
    _failureReason = "helicopter could not establish a close sling hover";
  };
};
if (_failureReason isNotEqualTo "") exitWith { [_failureReason] call _abort };

private _usingSling = false;
private _usingAttachFallback = false;
private _engageAttachFallback = {
  params ["_reason"];
  if (
    !RT_ALLOW_ATTACH_FALLBACK ||
    {!(call _isOperational)} ||
    {isNull _wreck} ||
    {(_heli distance2D _wreck) >= 50}
  ) exitWith { false };

  // Preserve the load's current world transform. The previous fallback used a
  // fixed short offset and visibly snapped an already moving wreck upward.
  private _fallbackWorldPosition = getPosWorld _wreck;
  private _fallbackVectorDir = vectorDir _wreck;
  private _fallbackVectorUp = vectorUp _wreck;
  _heli setSlingLoad objNull;
  detach _wreck;
  if (!isNull _dummy) then {
    deleteVehicle _dummy;
    _dummy = objNull;
  };
  private _relativePosition = _heli worldToModel (_wreck modelToWorld [0, 0, 0]);
  _wreck attachTo [_heli, _relativePosition];
  _wreck setPosWorld _fallbackWorldPosition;
  _wreck setVectorDirAndUp [_fallbackVectorDir, _fallbackVectorUp];
  _usingSling = false;
  _usingAttachFallback = true;
  [format [
    "[RT] Close-range attach fallback secured the wreck without repositioning it: reason=%1, separation=%2m.",
    _reason,
    (((getPosWorld _heli) # 2) - ((getPosWorld _wreck) # 2)) toFixed 2
  ]] call RT_fnc_debugLog;
  true
};

private _hookupSeparation = ((getPosWorld _heli) # 2) - ((getPosWorld _wreck) # 2);
if (call _isOperational && {_hookupSeparation <= 18}) then {
  _usingSling = _heli setSlingLoad _dummy;
} else {
  [format [
    "[RT] Native sling hookup skipped at %1m separation; using the position-preserving fallback.",
    _hookupSeparation toFixed 2
  ]] call RT_fnc_debugLog;
};
[format [
  "[RT] Direct sling hookup attempted: success=%1, confirmed=%2, canSling=%3, ropes=%4, helicopter=%5, wreck=%6.",
  _usingSling,
  getSlingLoad _heli isEqualTo _dummy,
  _heli canSlingLoad _dummy,
  count (ropes _heli),
  getPosATL _heli,
  getPosATL _wreck
]] call RT_fnc_debugLog;

if (_usingSling) then {
  private _settleDeadline = diag_tickTime + 3;
  waitUntil {
    uiSleep 0.1;
    call _holdPrecisionHover;
    !(call _isOperational) ||
    {getSlingLoad _heli isNotEqualTo _dummy} ||
    {diag_tickTime >= _settleDeadline}
  };
  _usingSling = (call _isOperational) && {getSlingLoad _heli isEqualTo _dummy};
};

if (!_usingSling) then {
  private _fallbackReason = [
    "native sling hookup failed or disconnected during settling",
    format ["native sling rope profile was too short for %1m separation", _hookupSeparation toFixed 2]
  ] select (_hookupSeparation > 18);
  if (!([_fallbackReason] call _engageAttachFallback)) then {
    _failureReason = "native sling loading failed and the close-range fallback could not secure the wreck";
  };
};
if (_failureReason isNotEqualTo "") exitWith { [_failureReason] call _abort };

// Lift vertically before restoring lateral AI flight. This prevents the load
// from being shock-loaded by a full-speed departure while it is still rising.
private _liftStart = getPosATL _heli;
private _initialLoadSeparation = (((getPosWorld _heli) # 2) - ((getPosWorld _wreck) # 2)) max 8;
private _liftHeight = (
  RT_LIFT_ALT max
  (_safeHoverHeight + 5) max
  (_initialLoadSeparation + 10)
) min 150;
private _loadLost = false;
private _liftReached = false;
private _liftDeadline = diag_tickTime + (((abs (_liftHeight - (_liftStart # 2))) / 1.5) max 30 min 90);
private _lastLiftCommand = -1;
private _pilot = effectiveCommander _heli;
if (!isNull _pilot) then {
  doStop _pilot;
};
[format [
  "[RT] Native vertical lift started: from=%1m, target=%2m, nativeSling=%3.",
  _liftStart # 2,
  _liftHeight,
  _usingSling
]] call RT_fnc_debugLog;
waitUntil {
  uiSleep 0.1;
  if (_usingSling && {getSlingLoad _heli isNotEqualTo _dummy}) then {
    if (!(["native sling disconnected during vertical lift"] call _engageAttachFallback)) then {
      _loadLost = true;
    };
  };
  if ((diag_tickTime - _lastLiftCommand) >= 1) then {
    _heli engineOn true;
    _heli limitSpeed 3;
    _heli flyInHeight [_liftHeight, true];
    _lastLiftCommand = diag_tickTime;
  };
  _precisionHoverPos = getPosATL _heli;
  _liftReached =
    (_precisionHoverPos # 2) >= (_liftHeight - 5) &&
    {abs ((velocity _heli) # 2) <= 2};
  _liftReached ||
  {_loadLost} ||
  {!(call _isOperational)} ||
  {diag_tickTime >= _liftDeadline}
};
if (_loadLost) then {
  _failureReason = "wreck sling disconnected during vertical lift";
} else {
  if (!_liftReached) then {
    _failureReason = format [
      "native vertical lift timed out (height=%1m, target=%2m, velocity=%3)",
      (getPosATL _heli) # 2,
      _liftHeight,
      velocity _heli
    ];
  };
};
if (_failureReason isNotEqualTo "") exitWith { [_failureReason] call _abort };

if (_usingAttachFallback) then {
  // Once the position-preserving load is clear of the ground, winch it into a
  // normal transit profile over several seconds. This retains the fallback's
  // reliability without the former second instantaneous shortening.
  private _startOffset = _heli worldToModel (_wreck modelToWorld [0, 0, 0]);
  private _bounds = boundingBoxReal _wreck;
  private _wreckHeight = abs (((_bounds # 1) # 2) - ((_bounds # 0) # 2));
  private _targetOffset = [0, 0, -((_wreckHeight max 2) / 2 + 10)];
  private _winchSteps = 60;
  for "_winchStep" from 1 to _winchSteps do {
    private _progress = _winchStep / _winchSteps;
    private _winchOffset = _startOffset vectorAdd (
      (_targetOffset vectorDiff _startOffset) vectorMultiply _progress
    );
    _wreck attachTo [_heli, _winchOffset];
    uiSleep 0.1;
  };
  [format [
    "[RT] Attach-fallback load winched smoothly into its transit profile: startOffset=%1, finalOffset=%2.",
    _startOffset,
    _targetOffset
  ]] call RT_fnc_debugLog;
};

[format [
  "[RT] Wreck secured at departure height: helicopter=%1, wreck=%2, nativeSling=%3, attachFallback=%4.",
  getPosATL _heli,
  getPosATL _wreck,
  _usingSling,
  _usingAttachFallback
]] call RT_fnc_debugLog;
call _releasePrecisionHover;
_heliGroup setSpeedMode "LIMITED";
_heli flyInHeight _liftHeight;
[] call _clearWaypoints;

private _returnPos = [_repairBayPos, _basePos] select _respawnMode;
if (!_persistentAsset && {_respawnMode} && {(_returnPos distance2D _wreckPos) < 750}) then {
  private _departureDirection = _wreckPos getDir _returnPos;
  if ((_returnPos distance2D _wreckPos) < 1) then {
    _departureDirection = random 360;
  };
  _returnPos = _wreckPos vectorAdd [
    1000 * sin _departureDirection,
    1000 * cos _departureDirection,
    0
  ];
  _returnPos set [0, ((_returnPos # 0) max 50) min (worldSize - 50)];
  _returnPos set [1, ((_returnPos # 1) max 50) min (worldSize - 50)];
  [format [
    "[RT] Recovery base is close to the wreck; extending respawn-mode departure to %1.",
    _returnPos
  ]] call RT_fnc_debugLog;
};

private _returnWaypoint = _heliGroup addWaypoint [_returnPos, 0];
_returnWaypoint setWaypointType "MOVE";
_returnWaypoint setWaypointSpeed "LIMITED";
_returnWaypoint setWaypointCompletionRadius 125;

_deadline = diag_tickTime + (RT_RTB_TIMEOUT max 60);
waitUntil {
  uiSleep 0.1;
  if (_usingSling && {getSlingLoad _heli isNotEqualTo _dummy}) then {
    if (!(["native sling disconnected during departure"] call _engageAttachFallback)) then {
      _loadLost = true;
    };
  };
  !(call _isOperational) ||
  {_loadLost} ||
  {(_heli distance2D _returnPos) < 150} ||
  {diag_tickTime > _deadline}
};
if (!(call _isOperational)) exitWith { ["helicopter was lost during return flight"] call _abort };
if (_loadLost) exitWith { ["wreck sling disconnected during return flight"] call _abort };
if (diag_tickTime > _deadline) exitWith { ["return flight timed out"] call _abort };

private _outcomeSucceeded = if (_respawnMode) then {
  _heli setSlingLoad objNull;
  detach _wreck;
  if (!isNull _dummy) then {
    deleteVehicle _dummy;
    _dummy = objNull;
  };
  [_heli, _heliGroup, _teamGroup, _wreck, objNull, true, [_landingPad, _insertionPad, _smoke]] call RT_fnc_cleanup
} else {
  call {
  // Hold a stable high shelf above the clear repair bay, then winch the load
  // itself down to the measured surface. Forcing the Huron below the carried
  // load's vertical separation can put an attached wreck under terrain.
  call _releasePrecisionHover;
  [] call _clearWaypoints;
  private _deliveryHoverHeight = (RT_HOVER_ALT max 24) min 32;
  private _deliveryHover = [
    _heli,
    _repairBayPos,
    _deliveryHoverHeight,
    180,
    50,
    "repair-bay delivery",
    false,
    true
  ] call RT_fnc_nativePrecisionHover;
  if (!(_deliveryHover # 0)) then {
    _failureReason = format [
      "helicopter could not establish the repair-bay delivery hover (position=%1, target=%2, minimumDistance=%3m)",
      _deliveryHover # 1,
      _repairBayPos,
      (_deliveryHover # 2) toFixed 2
    ];
  };
  if (_failureReason isNotEqualTo "") exitWith { [_failureReason] call _abort };

  if (_usingSling) then {
    if (!(["repair-bay controlled winch handoff"] call _engageAttachFallback)) then {
      _failureReason = "native sling load could not transfer to the repair-bay winch";
    };
  };
  if (!_usingAttachFallback) then {
    _failureReason = "repair-bay delivery had no controllable attached load";
  };
  if (_failureReason isNotEqualTo "") exitWith { [_failureReason] call _abort };

  private _deliveryStartOffset = _heli worldToModel (_wreck modelToWorld [0, 0, 0]);
  private _deliverySurfacePosition = +_repairBayPos;
  _deliverySurfacePosition set [2, (_wreckRestATLHeight max 0) + 0.5];
  private _deliveryTargetOffset = _heli worldToModel _deliverySurfacePosition;
  private _winchDistance = vectorMagnitude (
    _deliveryTargetOffset vectorDiff _deliveryStartOffset
  );
  private _deliveryWinchSteps = ((ceil ((_winchDistance / 1.25) * 10)) max 80) min 300;
  private _deliveryWinchStep = 0;
  private _wreckLowered = false;
  private _deliveryHoldHeight = (getPosATL _heli) # 2;
  private _lastDeliveryHoldCommand = -1;
  [format [
    "[RT] Repair-bay winch lowering started: helicopterHeight=%1m, wreckHeight=%2m, distance=%3m, target=%4.",
    _deliveryHoldHeight toFixed 2,
    ((getPosATL _wreck) # 2) toFixed 2,
    _winchDistance toFixed 2,
    _deliverySurfacePosition
  ]] call RT_fnc_debugLog;
  while {
    _deliveryWinchStep < _deliveryWinchSteps &&
    {!_wreckLowered} &&
    {call _isOperational} &&
    {!isNull _wreck}
  } do {
    _deliveryWinchStep = _deliveryWinchStep + 1;
    private _progress = _deliveryWinchStep / _deliveryWinchSteps;
    private _deliveryOffset = _deliveryStartOffset vectorAdd (
      (_deliveryTargetOffset vectorDiff _deliveryStartOffset) vectorMultiply _progress
    );
    _wreck attachTo [_heli, _deliveryOffset];
    if ((diag_tickTime - _lastDeliveryHoldCommand) >= 1) then {
      private _deliveryPilot = effectiveCommander _heli;
      if (!isNull _deliveryPilot) then {
        _deliveryPilot enableAI "MOVE";
        doStop _deliveryPilot;
      };
      _heli engineOn true;
      _heli limitSpeed 3;
      _heli flyInHeight [_deliveryHoldHeight, true];
      _lastDeliveryHoldCommand = diag_tickTime;
    };
    _wreckLowered = ((getPosATL _wreck) # 2) <= ((_wreckRestATLHeight max 0) + 0.75);
    uiSleep 0.1;
  };
  if (isNull _wreck) then {
    _failureReason = "wreck was lost during repair-bay winch lowering";
  } else {
    if (!(call _isOperational)) then {
      _failureReason = "helicopter was lost during repair-bay winch lowering";
    } else {
      if (!_wreckLowered) then {
        _failureReason = format [
          "wreck did not reach the repair-bay surface (wreckATL=%1, targetATL=%2, helicopterATL=%3)",
          getPosATL _wreck,
          _deliverySurfacePosition,
          getPosATL _heli
        ];
      };
    };
  };
  if (_failureReason isNotEqualTo "") exitWith { [_failureReason] call _abort };

  // Detaching preserves the load's current world position; retain only its
  // orientation while parent-space ownership is released.
  private _releaseVectorDir = vectorDir _wreck;
  private _releaseVectorUp = vectorUp _wreck;
  _heli setSlingLoad objNull;
  detach _wreck;
  _wreck setVectorDirAndUp [_releaseVectorDir, _releaseVectorUp];
  if (!isNull _dummy) then {
    deleteVehicle _dummy;
    _dummy = objNull;
  };
  private _settledDeadline = diag_tickTime + 12;
  waitUntil {
    uiSleep 0.25;
    isNull _wreck ||
    {isTouchingGround _wreck && {vectorMagnitude (velocity _wreck) < 2}} ||
    {diag_tickTime >= _settledDeadline}
  };
  if (!isNull _wreck) then {
    _wreck setVariable ["RT_servicePhase", "DELIVERED", true];
    [format [
      "[RT] Wreck physically released at the rally repair bay: position=%1, touchingGround=%2, releaseHeight=%3m.",
      getPosATL _wreck,
      isTouchingGround _wreck,
      ((getPosATL _wreck) # 2) toFixed 2
    ]] call RT_fnc_debugLog;
  };
  [
    _heli,
    _heliGroup,
    _teamGroup,
    _wreck,
    objNull,
    false,
    [_landingPad, _insertionPad, _smoke],
    _wreck
  ] call RT_fnc_cleanup;
  _heli getVariable ["RT_lastServiceSucceeded", false]
  }
};

_outcomeSucceeded
