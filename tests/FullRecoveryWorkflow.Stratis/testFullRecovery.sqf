/*
  Dedicated-server Recovery Team queue and flight regression.

  Ten MRAP wrecks are placed at distinct randomized Stratis locations. The
  first five are requested sequentially; the final five are requested in the
  same scheduler frame to exercise FIFO queue handling. Every recovery uses
  the same persistent rally-base helicopter, ACE deployment, rigging, pickup,
  return-to-base landing, and ready-room reset.
*/
if (!isServer) exitWith {};

private _startedAt = diag_tickTime;
private _basePos = getMarkerPos "RT_Helicopter_Rally_Marker";
_basePos set [2, 0];
private _wreckCount = 10;
private _sequentialCount = 5;
private _operationTimeout = 1200;

private _logResult = {
  params ["_status", "_reason", ["_extra", "", [""]]];
  diag_log format [
    "RT_E2E|RESULT|%1|reason=%2|elapsed=%3%4",
    _status,
    _reason,
    (diag_tickTime - _startedAt) toFixed 2,
    _extra
  ];
};

waitUntil {
  uiSleep 0.1;
  !isNil "RT_fnc_startRecovery" &&
  {!isNil "RT_fnc_nativePrecisionHover"} &&
  {missionNamespace getVariable ["RT_ACTIVE_PROC", false] isEqualTo false}
};
uiSleep 2;

// Verify the deployment default can suppress a message, then opt the harness
// into detailed telemetry for the actual recovery run.
RT_DEBUG_LOGGING = false;
private _debugDisabledResult = ["RT_E2E|DEBUG_DISABLED_SENTINEL"] call RT_fnc_debugLog;
RT_DEBUG_LOGGING = true;
private _debugEnabledResult = ["RT_E2E|EVENT|DEBUG_LOGGING_ENABLED"] call RT_fnc_debugLog;
if (_debugDisabledResult || {!_debugEnabledResult}) exitWith {
  ["FAIL", "DEBUG_LOGGING_SWITCH_FAILED"] call _logResult;
};
RT_ENABLE_FASTROPE = true;
RT_ALLOW_LANDING_FALLBACK = false;
RT_RECOVERY_MODE = "RESPAWN";
RT_AUTO_FACTION = true;
RT_HOVER_ALT = 30;
RT_CRUISE_ALT = 45;
RT_LIFT_ALT = 35;
RT_APPROACH_SLOW = true;
RT_ALLOW_ATTACH_FALLBACK = true;
RT_TRANSIT_TIMEOUT = 360;
RT_LANDING_TIMEOUT = 180;
RT_RIG_TIMEOUT = 120;
RT_RTB_TIMEOUT = 360;

if ((markerType "RT_Helicopter_Rally_Marker") isEqualTo "") exitWith {
  ["FAIL", "RALLY_MARKER_MISSING"] call _logResult;
};
if ((markerType "RT_Ready_Room_Marker") isEqualTo "") exitWith {
  ["FAIL", "READY_ROOM_MARKER_MISSING"] call _logResult;
};

private _baseAsset = missionNamespace getVariable ["RT_PERSISTENT_ASSET", []];
if ((count _baseAsset) < 5) then {
  [] call RT_fnc_initializeBase;
};
private _baseAssetDeadline = diag_tickTime + 120;
waitUntil {
  uiSleep 0.25;
  _baseAsset = missionNamespace getVariable ["RT_PERSISTENT_ASSET", []];
  (
    (count _baseAsset) >= 5 &&
    {!isNull (_baseAsset # 0)} &&
    {(_baseAsset # 0) getVariable ["RT_baseReady", false]}
  ) || {diag_tickTime >= _baseAssetDeadline}
};
if ((count _baseAsset) < 5) exitWith {
  ["FAIL", "PERSISTENT_BASE_ASSET_NOT_CREATED"] call _logResult;
};
private _baseHelo = _baseAsset # 0;
private _baseReadyCycleCountAtStart = _baseHelo getVariable ["RT_baseReadyCycleCount", 0];
private _basePersonnel =
  ((_baseHelo getVariable ["RT_crewAssignments", []]) apply {_x # 0}) +
  (_baseHelo getVariable ["RT_recoveryTeam", []]);
private _baseReadyAtStart =
  !isNull _baseHelo &&
  {alive _baseHelo} &&
  {_baseHelo distance2D _basePos < 25} &&
  {isTouchingGround _baseHelo} &&
  {!isEngineOn _baseHelo} &&
  {locked _baseHelo isEqualTo 3} &&
  {_basePersonnel isNotEqualTo []} &&
  {(_basePersonnel findIf {vehicle _x isNotEqualTo _x}) < 0};
diag_log format [
  "RT_E2E|EVENT|BASE_ASSET_READY|ready=%1|helicopter=%2|position=%3|personnel=%4|locked=%5|engineOn=%6",
  _baseReadyAtStart,
  _baseHelo,
  getPosATL _baseHelo,
  count _basePersonnel,
  locked _baseHelo,
  isEngineOn _baseHelo
];
if (!_baseReadyAtStart) exitWith {
  ["FAIL", "PERSISTENT_BASE_READY_STATE_INVALID"] call _logResult;
};

private _caller = playableUnits param [0, objNull];
if (isNull _caller) then {
  private _callerGroup = createGroup [west, true];
  _caller = _callerGroup createUnit ["B_Soldier_F", _basePos, [], 0, "NONE"];
};
_caller setPosATL _basePos;
for "_i" from 1 to 10 do {
  _caller addMagazine "SmokeShellBlue";
};

_caller setVariable ["RT_isRecoveryCrew", false, true];
_caller moveInCargo _baseHelo;
private _accessDeadline = diag_tickTime + 5;
waitUntil {
  uiSleep 0.1;
  vehicle _caller isNotEqualTo _baseHelo || {diag_tickTime >= _accessDeadline}
};
private _accessRestricted = vehicle _caller isNotEqualTo _baseHelo;
diag_log format [
  "RT_E2E|EVENT|VEHICLE_ACCESS_RESTRICTED|restricted=%1|vehicle=%2",
  _accessRestricted,
  vehicle _caller
];
if (!_accessRestricted) exitWith {
  ["FAIL", "NON_RT_PERSONNEL_NOT_EJECTED"] call _logResult;
};

private _fastRopeReady =
  isClass (configFile >> "CfgPatches" >> "ace_fastroping") &&
  {getNumber (configFile >> "CfgVehicles" >> "B_Heli_Transport_03_F" >> "ace_fastroping_enabled") > 0} &&
  {!isNil {missionNamespace getVariable "ace_fastroping_fnc_deployAI"}};
if (!_fastRopeReady) exitWith {
  ["FAIL", "FASTROPE_UNAVAILABLE"] call _logResult;
};

0 setOvercast 0;
0 setFog 0;
setWind [0, 0, true];

// These anchors are spread across a bounded test region. A rotating, shuffled
// subset plus bounded jitter produces a different layout each run. Wrecks may
// be obstructed; production must find a separate clear insertion corridor and
// send the engineers overland.
private _candidatePositions = [];
private _candidateRadius = (((worldSize * 0.125) max 1600) min 2200);
private _candidateStep = (((worldSize / 32) max 200) min 350);
private _minimumCandidateX = ((_basePos # 0) - _candidateRadius) max _candidateStep;
private _maximumCandidateX = ((_basePos # 0) + _candidateRadius) min (worldSize - _candidateStep);
private _minimumCandidateY = ((_basePos # 1) - _candidateRadius) max _candidateStep;
private _maximumCandidateY = ((_basePos # 1) + _candidateRadius) min (worldSize - _candidateStep);
for "_candidateX" from _minimumCandidateX to _maximumCandidateX step _candidateStep do {
  for "_candidateY" from _minimumCandidateY to _maximumCandidateY step _candidateStep do {
    _candidatePositions pushBack [_candidateX, _candidateY, 0];
  };
};
// Keep every randomized target far enough from the rally point to observe a
// meaningful loaded departure before the return leg reaches the base zone.
_candidatePositions = _candidatePositions select {
  !surfaceIsWater _x && {_x distance2D _basePos >= 450}
};
if ((count _candidatePositions) < _wreckCount) exitWith {
  ["FAIL", "INSUFFICIENT_LAND_LOCATION_CANDIDATES"] call _logResult;
};
private _clock = systemTimeUTC;
private _layoutSeed =
  ((_clock # 3) * 3600000) +
  ((_clock # 4) * 60000) +
  ((_clock # 5) * 1000) +
  floor ((diag_tickTime mod 1) * 1000);
private _rotation = _layoutSeed mod (count _candidatePositions);
if (_rotation > 0) then {
  _candidatePositions =
    (_candidatePositions select [_rotation]) +
    (_candidatePositions select [0, _rotation]);
};
for "_i" from ((count _candidatePositions) - 1) to 1 step -1 do {
  private _j = floor random (_i + 1);
  private _swap = _candidatePositions # _i;
  _candidatePositions set [_i, _candidatePositions # _j];
  _candidatePositions set [_j, _swap];
};

private _minimumRequiredSeparation = 100;
private _wreckPositions = [];
private _emptyCandidateCount = 0;
private _openHoverSiteCount = 0;
{
  if ((count _wreckPositions) < _wreckCount) then {
    private _anchor = +_x;
    private _angle = (_layoutSeed + (_forEachIndex * 137)) mod 360;
    private _radius = 12 + ((_layoutSeed + (_forEachIndex * 19)) mod 29);
    private _candidate = _anchor vectorAdd [
      _radius * sin _angle,
      _radius * cos _angle,
      0
    ];
    _candidate set [2, 0];
    private _empty = _candidate findEmptyPosition [0, 45, "B_MRAP_01_F"];
    if (_empty isNotEqualTo []) then {
      _emptyCandidateCount = _emptyCandidateCount + 1;
      _empty set [2, 0];
      // Look for a nearby point whose object-collision footprint can contain
      // the Huron. This checks rotor-scale clearance without requiring a flat
      // or otherwise landable surface at the wreck.
      private _hoverProbe = _empty findEmptyPosition [0, 25, "B_Heli_Transport_03_F"];
      private _hoverClear =
        _hoverProbe isNotEqualTo [] &&
        {!surfaceIsWater _hoverProbe};
      if (_hoverClear) then {
        _hoverProbe set [2, 0];
        _openHoverSiteCount = _openHoverSiteCount + 1;
        private _separated = (_wreckPositions findIf {
          (_x distance2D _hoverProbe) < _minimumRequiredSeparation
        }) < 0;
        if (_separated) then {
          _wreckPositions pushBack _hoverProbe;
        };
      };
    };
  };
} forEach _candidatePositions;
diag_log format [
  "RT_E2E|SITE_SELECTION|anchors=%1|landVehicleSites=%2|openHoverSites=%3|resolved=%4|helicopterLandingRequired=false",
  count _candidatePositions,
  _emptyCandidateCount,
  _openHoverSiteCount,
  count _wreckPositions
];
if ((count _wreckPositions) < _wreckCount) exitWith {
  [
    "FAIL",
    "INSUFFICIENT_RANDOMIZED_LAND_LOCATIONS",
    format [
      "|resolved=%1|required=%2|landVehicleSites=%3|openHoverSites=%4",
      count _wreckPositions,
      _wreckCount,
      _emptyCandidateCount,
      _openHoverSiteCount
    ]
  ] call _logResult;
};

private _minimumLocationSeparation = 1e9;
for "_i" from 0 to (_wreckCount - 2) do {
  for "_j" from (_i + 1) to (_wreckCount - 1) do {
    _minimumLocationSeparation = _minimumLocationSeparation min (
      (_wreckPositions # _i) distance2D (_wreckPositions # _j)
    );
  };
};
diag_log format [
  "RT_E2E|PREFLIGHT|fastRopeReady=%1|layoutSeed=%2|base=%3|wreckCount=%4|minimumLocationSeparation=%5|helicopterLandingRequired=false|positions=%6",
  _fastRopeReady,
  _layoutSeed,
  _basePos,
  _wreckCount,
  _minimumLocationSeparation toFixed 2,
  _wreckPositions
];
if (_minimumLocationSeparation < _minimumRequiredSeparation) exitWith {
  ["FAIL", "RANDOMIZED_LOCATIONS_TOO_CLOSE"] call _logResult;
};

private _wrecks = [];
for "_i" from 0 to (_wreckCount - 1) do {
  private _position = _wreckPositions # _i;
  private _wreck = createVehicle ["B_MRAP_01_F", _position, [], 0, "CAN_COLLIDE"];
  if (!isNull _wreck) then {
    _wreck setDir ((_layoutSeed + (_i * 43)) mod 360);
    _wreck setPosATL _position;
    _wreck allowDamage true;
    _wreck setVariable ["RT_E2E_ID", _i + 1, true];
  };
  _wrecks pushBack _wreck;
  diag_log format [
    "RT_E2E|EVENT|VEHICLE_CREATED|id=%1|object=%2|position=%3",
    _i + 1,
    _wreck,
    if (isNull _wreck) then {[0, 0, 0]} else {getPosATL _wreck}
  ];
};
if ((_wrecks findIf {isNull _x}) >= 0) exitWith {
  ["FAIL", "VEHICLE_CREATE_FAILED"] call _logResult;
};

// Control the destruction effects themselves so fire state is deterministic.
// setDamage's useEffects flag is what the engine and ACE Killed handler use to
// distinguish a burning wreck from a destroyed wreck without fire effects.
private _requestedFireStates = [];
{
  private _useFireEffects = if (_forEachIndex < 2) then {
    true
  } else {
    if (_forEachIndex < 4) then {false} else {random 1 >= 0.5}
  };
  _requestedFireStates pushBack _useFireEffects;
  _x setVariable ["RT_E2E_EXPECTED_FIRE", _useFireEffects, true];
  _x setDamage [1, _useFireEffects];
} forEach _wrecks;
private _destroyDeadline = diag_tickTime + 15;
waitUntil {
  uiSleep 0.1;
  (_wrecks findIf {alive _x}) < 0 || {diag_tickTime >= _destroyDeadline}
};
if ((_wrecks findIf {alive _x}) >= 0) exitWith {
  ["FAIL", "VEHICLE_DESTRUCTION_FAILED"] call _logResult;
};
diag_log format ["RT_E2E|EVENT|ALL_VEHICLES_DESTROYED|count=%1", count _wrecks];

// The first two wrecks have effects enabled, the next two do not, and the
// remaining six vary per run. Assert the engine's actual destruction state.
uiSleep 1;
private _burningWrecks = _wrecks select {_x getEntityInfo 13};
private _nonBurningWrecks = _wrecks select {!(_x getEntityInfo 13)};
diag_log format [
  "RT_E2E|EVENT|FIRE_PROFILE_READY|burning=%1|notBurning=%2|requestedStates=%3|actualStates=%4",
  count _burningWrecks,
  count _nonBurningWrecks,
  _requestedFireStates,
  _wrecks apply {_x getEntityInfo 13}
];
if ((count _burningWrecks) < 2 || {(count _nonBurningWrecks) < 2}) exitWith {
  [
    "FAIL",
    "FIRE_PROFILE_REQUIREMENT_FAILED",
    format ["|burning=%1|notBurning=%2", count _burningWrecks, count _nonBurningWrecks]
  ] call _logResult;
};

private _maxConcurrentHelicopters = 0;
private _simultaneousObservedOrder = [];
private _results = [];

private _observeRecovery = {
  params ["_wreck", "_id", "_phase", "_origin"];
  private _seenActive = false;
  private _seenHelicopter = false;
  private _seenTeamAboardInitially = false;
  private _seenPrecisionHover = false;
  private _seenTeamDeployed = false;
  private _seenRiggerAtWreck = false;
  private _seenTeamRecovered = false;
  private _seenWreckSecured = false;
  private _seenDeparture = false;
  private _seenBaseDeparture = false;
  private _seenBaseReturn = false;
  private _seenTouchdown = false;
  private _minimumHeliDistance = 1e9;
  private _maximumHoverDrift = 0;
  private _hoverOrigin = [];
  private _lastTelemetry = -1;
  private _deadline = diag_tickTime + _operationTimeout;
  private _failure = "";
  private _completed = false;

  waitUntil {
    uiSleep 0.25;
    private _now = diag_tickTime;
    private _state = if (isNull _wreck) then {
      "DELETED"
    } else {
      _wreck getVariable ["RT_recoveryState", "UNTRACKED"]
    };
    if (!_seenActive && {_state isEqualTo "ACTIVE"}) then {
      _seenActive = true;
      if (_phase isEqualTo "SIMULTANEOUS") then {
        _simultaneousObservedOrder pushBack _id;
      };
      diag_log format ["RT_E2E|EVENT|RECOVERY_ACTIVE|id=%1|phase=%2", _id, _phase];
    };

    private _helicopters = vehicles select {
      alive _x && {_x isKindOf "Helicopter"} && {typeOf _x isEqualTo "B_Heli_Transport_03_F"}
    };
    _maxConcurrentHelicopters = _maxConcurrentHelicopters max (count _helicopters);
    private _heli = if (_baseHelo in _helicopters) then {_baseHelo} else {objNull};
    private _team = allUnits select {alive _x && {typeOf _x isEqualTo "B_engineer_F"}};
    private _groundTeam = _team select {vehicle _x isEqualTo _x};
    private _aboardTeam = if (isNull _heli) then {[]} else {_team select {vehicle _x isEqualTo _heli}};

    // A persistent aircraft exists throughout the queue. Do not attribute the
    // previous call's RTB unloading or ready-room movement to a wreck that is
    // still QUEUED; begin all phase observations only when this wreck is ACTIVE.
    if (_seenActive) then {
      if (!_seenHelicopter && {!isNull _heli}) then {
        _seenHelicopter = true;
        diag_log format [
          "RT_E2E|EVENT|HELICOPTER_SPAWNED|id=%1|position=%2|engineOn=%3",
          _id,
          getPosATL _heli,
          isEngineOn _heli
        ];
      };
      if (
        !_seenBaseDeparture &&
        {_seenTeamAboardInitially} &&
        {!isNull _heli} &&
        {_heli distance2D _basePos > 150}
      ) then {
        _seenBaseDeparture = true;
        diag_log format ["RT_E2E|EVENT|BASE_DEPARTURE_OBSERVED|id=%1|position=%2", _id, getPosATL _heli];
      };
      if (
        !_seenTouchdown &&
        {_seenBaseDeparture} &&
        {!isNull _heli} &&
        {_heli distance2D _basePos > 200} &&
        {isTouchingGround _heli} &&
        {((getPosATL _heli) # 2) < 2}
      ) then {
        _seenTouchdown = true;
        _failure = "HELICOPTER_TOUCHED_DOWN";
        diag_log format [
          "RT_E2E|EVENT|HELICOPTER_TOUCHED_DOWN|id=%1|position=%2",
          _id,
          getPosATL _heli
        ];
      };
      if (
        !_seenTeamAboardInitially &&
        {!isNull _heli} &&
        {_team isNotEqualTo []} &&
        {count _aboardTeam isEqualTo count _team}
      ) then {
        _seenTeamAboardInitially = true;
        diag_log format ["RT_E2E|EVENT|TEAM_ABOARD_INITIAL|id=%1|aboard=%2", _id, count _aboardTeam];
      };

      if (!isNull _heli && {!isNull _wreck}) then {
        private _distance = _heli distance2D _wreck;
        _minimumHeliDistance = _minimumHeliDistance min _distance;
        private _velocity = velocity _heli;
        private _horizontalSpeed = sqrt (((_velocity # 0) ^ 2) + ((_velocity # 1) ^ 2));
        private _verticalSpeed = _velocity # 2;
        private _height = (getPosATL _heli) # 2;
        private _heightAccepted =
          (
            _height >= (RT_HOVER_ALT - 2.5) &&
            {_height <= (RT_HOVER_ALT + 3)}
          ) ||
          {
            _heli getVariable ["RT_nativeHoverFallback", false] &&
            {_height >= 7.25} &&
            {_height <= 12.9}
          };
        if (
          !_seenPrecisionHover &&
          {!_seenTeamDeployed} &&
          {_distance <= 625} &&
          {_heightAccepted} &&
          {_horizontalSpeed <= 2} &&
          {abs _verticalSpeed <= 1} &&
          {isEngineOn _heli}
        ) then {
          _seenPrecisionHover = true;
          _hoverOrigin = getPosATL _heli;
          diag_log format [
            "RT_E2E|EVENT|PRECISION_HOVER_OBSERVED|id=%1|phase=PRE_DEPLOYMENT|position=%2|distance=%3|velocity=%4|engineOn=%5|operatingHeight=%6",
            _id,
            getPosATL _heli,
            _distance toFixed 2,
            _velocity,
            isEngineOn _heli,
            _height toFixed 2
          ];
        };
        if (_seenPrecisionHover && {!_seenTeamDeployed} && {_hoverOrigin isNotEqualTo []}) then {
          _maximumHoverDrift = _maximumHoverDrift max (_heli distance2D _hoverOrigin);
        };
      };

      if (_seenTeamAboardInitially && {!_seenTeamDeployed} && {_groundTeam isNotEqualTo []}) then {
        _seenTeamDeployed = true;
        diag_log format ["RT_E2E|EVENT|TEAM_DEPLOYED|id=%1|ground=%2|total=%3", _id, count _groundTeam, count _team];
      };
      if (!_seenRiggerAtWreck && {!isNull _wreck} && {(_groundTeam findIf {_x distance2D _wreck < 8}) >= 0}) then {
        _seenRiggerAtWreck = true;
        diag_log format ["RT_E2E|EVENT|RIGGER_AT_WRECK|id=%1", _id];
      };
      if (
        _seenTeamDeployed &&
        {!_seenTeamRecovered} &&
        {_team isNotEqualTo []} &&
        {count _aboardTeam isEqualTo count _team}
      ) then {
        _seenTeamRecovered = true;
        diag_log format ["RT_E2E|EVENT|TEAM_RECOVERED|id=%1|aboard=%2|total=%3", _id, count _aboardTeam, count _team];
      };
      if (!_seenWreckSecured && {!isNull _wreck} && {!isNull attachedTo _wreck}) then {
        _seenWreckSecured = true;
        diag_log format ["RT_E2E|EVENT|WRECK_SECURED|id=%1|parent=%2", _id, attachedTo _wreck];
      };
      if (
        _seenWreckSecured &&
        {!_seenDeparture} &&
        {!isNull _wreck} &&
        {!isNull _heli} &&
        {_heli distance2D _origin > 100} &&
        {_heli distance2D _wreck < 25} &&
        {((getPosATL _wreck) # 2) > 2}
      ) then {
        _seenDeparture = true;
        diag_log format [
          "RT_E2E|EVENT|LOADED_DEPARTURE_OBSERVED|id=%1|helicopter=%2|wreck=%3|separation=%4",
          _id,
          getPosATL _heli,
          getPosATL _wreck,
          (_heli distance2D _wreck) toFixed 2
        ];
      };
      if (
        _seenDeparture &&
        {!_seenBaseReturn} &&
        {!isNull _heli} &&
        {_heli distance2D _basePos < 170}
      ) then {
        _seenBaseReturn = true;
        diag_log format ["RT_E2E|EVENT|BASE_RETURN_OBSERVED|id=%1|position=%2", _id, getPosATL _heli];
      };
    };

    if ((_now - _lastTelemetry) >= 5) then {
      diag_log format [
        "RT_E2E|TELEMETRY|id=%1|phase=%2|state=%3|queueDepth=%4|active=%5|heli=%6|heliPosition=%7|engineOn=%8|groundTeam=%9|aboardTeam=%10|wreckAttached=%11",
        _id,
        _phase,
        _state,
        count (missionNamespace getVariable ["RT_WRECK_QUEUE", []]),
        missionNamespace getVariable ["RT_ACTIVE_PROC", false],
        !isNull _heli,
        if (isNull _heli) then {[0, 0, 0]} else {getPosATL _heli},
        if (isNull _heli) then {false} else {isEngineOn _heli},
        count _groundTeam,
        count _aboardTeam,
        if (isNull _wreck) then {false} else {!isNull attachedTo _wreck}
      ];
      _lastTelemetry = _now;
    };

    if (_state isEqualTo "FAILED") then {
      _failure = "RECOVERY_STATE_FAILED";
    };
    if (isNull _wreck) then {
      _completed = true;
    };
    if (_now >= _deadline) then {
      _failure = "RECOVERY_TIMEOUT";
    };

    _completed || {_failure isNotEqualTo ""}
  };

  private _observedAllPhases =
    _seenActive &&
    {_seenHelicopter} &&
    {_seenTeamAboardInitially} &&
    {_seenPrecisionHover} &&
    {_seenTeamDeployed} &&
    {_seenRiggerAtWreck} &&
    {_seenTeamRecovered} &&
    {_seenWreckSecured} &&
    {_seenDeparture} &&
    {_seenBaseDeparture} &&
    {_seenBaseReturn} &&
    {!_seenTouchdown};
  private _passed = _completed && {_failure isEqualTo ""} && {_observedAllPhases};
  private _reason = if (_passed) then {
    "RECOVERY_COMPLETED"
  } else {
    if (_failure isEqualTo "") then {"REQUIRED_PHASE_NOT_OBSERVED"} else {_failure}
  };
  diag_log format [
    "RT_E2E|RECOVERY_RESULT|%1|id=%2|phase=%3|reason=%4|active=%5|helicopter=%6|precisionHover=%7|teamDeployed=%8|riggerAtWreck=%9|teamRecovered=%10|wreckSecured=%11|loadedDeparture=%12|baseDeparture=%13|baseReturn=%14|touchdown=%15|minimumHeliDistance=%16|maximumPreDeploymentHoverDrift=%17",
    ["FAIL", "PASS"] select _passed,
    _id,
    _phase,
    _reason,
    _seenActive,
    _seenHelicopter,
    _seenPrecisionHover,
    _seenTeamDeployed,
    _seenRiggerAtWreck,
    _seenTeamRecovered,
    _seenWreckSecured,
    _seenDeparture,
    _seenBaseDeparture,
    _seenBaseReturn,
    _seenTouchdown,
    _minimumHeliDistance toFixed 2,
    _maximumHoverDrift toFixed 2
  ];
  [_passed, _reason]
};

private _sequentialCompleted = 0;
for "_i" from 0 to (_sequentialCount - 1) do {
  private _wreck = _wrecks # _i;
  private _id = _i + 1;
  _caller setPosATL ((_wreckPositions # _i) vectorAdd [15, 0, 0]);
  [_wreck, _caller] call RT_fnc_startRecovery;
  diag_log format [
    "RT_E2E|EVENT|RECOVERY_REQUESTED|id=%1|phase=SEQUENTIAL|state=%2|queueDepth=%3",
    _id,
    _wreck getVariable ["RT_recoveryState", "UNTRACKED"],
    count (missionNamespace getVariable ["RT_WRECK_QUEUE", []])
  ];
  private _result = [_wreck, _id, "SEQUENTIAL", _wreckPositions # _i] call _observeRecovery;
  _results pushBack [_id, "SEQUENTIAL", _result # 0, _result # 1];
  if (_result # 0) then {
    _sequentialCompleted = _sequentialCompleted + 1;
  };
  // Sequential requests begin only after the persistent asset has completed
  // its controlled landing and returned the personnel to the ready room.
  private _settleDeadline = diag_tickTime + (RT_RTB_TIMEOUT max 120);
  waitUntil {
    uiSleep 0.25;
    (
      !(missionNamespace getVariable ["RT_ACTIVE_PROC", false]) &&
      {_baseHelo getVariable ["RT_baseReady", false]}
    ) || {diag_tickTime >= _settleDeadline}
  };
};

private _simultaneousExpectedOrder = [];
for "_i" from _sequentialCount to (_wreckCount - 1) do {
  private _wreck = _wrecks # _i;
  private _id = _i + 1;
  _caller setPosATL ((_wreckPositions # _i) vectorAdd [15, 0, 0]);
  [_wreck, _caller] call RT_fnc_startRecovery;
  _simultaneousExpectedOrder pushBack _id;
  diag_log format [
    "RT_E2E|EVENT|RECOVERY_REQUESTED|id=%1|phase=SIMULTANEOUS|state=%2|queueDepth=%3",
    _id,
    _wreck getVariable ["RT_recoveryState", "UNTRACKED"],
    count (missionNamespace getVariable ["RT_WRECK_QUEUE", []])
  ];
};
private _simultaneousInitialQueueDepth = count (missionNamespace getVariable ["RT_WRECK_QUEUE", []]);
// The FIFO worker may activate the first request during this same scheduler
// frame. Count that active wreck together with the requests still waiting.
private _simultaneousActiveWreck = missionNamespace getVariable ["RT_ACTIVE_WRECK", objNull];
private _simultaneousActiveId = if (isNull _simultaneousActiveWreck) then {
  -1
} else {
  _simultaneousActiveWreck getVariable ["RT_E2E_ID", -1]
};
private _simultaneousCapturedBatchSize =
  _simultaneousInitialQueueDepth +
  ([0, 1] select (_simultaneousActiveId in _simultaneousExpectedOrder));
private _simultaneousQueuedTogether =
  _simultaneousCapturedBatchSize isEqualTo (_wreckCount - _sequentialCount);
diag_log format [
  "RT_E2E|EVENT|SIMULTANEOUS_BATCH_QUEUED|requests=%1|queueDepth=%2|activeId=%3|capturedBatchSize=%4|queuedTogether=%5|expectedOrder=%6",
  _wreckCount - _sequentialCount,
  _simultaneousInitialQueueDepth,
  _simultaneousActiveId,
  _simultaneousCapturedBatchSize,
  _simultaneousQueuedTogether,
  _simultaneousExpectedOrder
];

private _simultaneousCompleted = 0;
for "_i" from _sequentialCount to (_wreckCount - 1) do {
  private _result = [
    _wrecks # _i,
    _i + 1,
    "SIMULTANEOUS",
    _wreckPositions # _i
  ] call _observeRecovery;
  _results pushBack [_i + 1, "SIMULTANEOUS", _result # 0, _result # 1];
  if (_result # 0) then {
    _simultaneousCompleted = _simultaneousCompleted + 1;
  };
};

private _finalReadyDeadline = diag_tickTime + (RT_RTB_TIMEOUT max 120);
waitUntil {
  uiSleep 0.25;
  (
    !(missionNamespace getVariable ["RT_ACTIVE_PROC", false]) &&
    {_baseHelo getVariable ["RT_baseReady", false]}
  ) || {diag_tickTime >= _finalReadyDeadline}
};

private _passedRecoveries = {_x # 2} count _results;
private _fifoOrderCorrect = _simultaneousObservedOrder isEqualTo _simultaneousExpectedOrder;
private _queueDrained =
  (missionNamespace getVariable ["RT_WRECK_QUEUE", []]) isEqualTo [] &&
  {!(missionNamespace getVariable ["RT_ACTIVE_PROC", false])};
private _singleAircraftInvariant = _maxConcurrentHelicopters <= 1;
private _registeredBaseAsset = missionNamespace getVariable ["RT_PERSISTENT_ASSET", []];
private _baseAssetReused =
  (count _registeredBaseAsset) >= 5 &&
  {(_registeredBaseAsset # 0) isEqualTo _baseHelo};
private _baseReadyAtEnd =
  _baseAssetReused &&
  {alive _baseHelo} &&
  {_baseHelo getVariable ["RT_baseReady", false]} &&
  {_baseHelo distance2D _basePos < 25} &&
  {isTouchingGround _baseHelo} &&
  {!isEngineOn _baseHelo} &&
  {(_basePersonnel findIf {vehicle _x isNotEqualTo _x}) < 0};
private _baseReadyCycleCountAtEnd = _baseHelo getVariable ["RT_baseReadyCycleCount", 0];
private _allBaseReadyCyclesObserved =
  (_baseReadyCycleCountAtEnd - _baseReadyCycleCountAtStart) isEqualTo _wreckCount;
private _allPassed =
  _passedRecoveries isEqualTo _wreckCount &&
  {_sequentialCompleted isEqualTo _sequentialCount} &&
  {_simultaneousCompleted isEqualTo (_wreckCount - _sequentialCount)} &&
  {_simultaneousQueuedTogether} &&
  {_fifoOrderCorrect} &&
  {_queueDrained} &&
  {_singleAircraftInvariant} &&
  {_baseAssetReused} &&
  {_baseReadyAtEnd} &&
  {_allBaseReadyCyclesObserved};
private _extra = format [
  "|wrecks=%1|randomized=true|landingFallback=false|targetTouchdowns=0|baseMode=RALLY|minimumLocationSeparation=%2|initialBurning=%3|initialNotBurning=%4|passedRecoveries=%5|sequentialCompleted=%6|simultaneousCompleted=%7|simultaneousInitialQueueDepth=%8|fifoOrderCorrect=%9|maxConcurrentHelicopters=%10|queueDrained=%11|baseAssetReused=%12|baseReadyAtEnd=%13|baseReadyCycles=%14|expectedBaseReadyCycles=%15",
  _wreckCount,
  _minimumLocationSeparation toFixed 2,
  count _burningWrecks,
  count _nonBurningWrecks,
  _passedRecoveries,
  _sequentialCompleted,
  _simultaneousCompleted,
  _simultaneousInitialQueueDepth,
  _fifoOrderCorrect,
  _maxConcurrentHelicopters,
  _queueDrained,
  _baseAssetReused,
  _baseReadyAtEnd,
  _baseReadyCycleCountAtEnd - _baseReadyCycleCountAtStart,
  _wreckCount
];

if (_allPassed) then {
  ["PASS", "TEN_WRECK_QUEUE_COMPLETED", _extra] call _logResult;
} else {
  diag_log format ["RT_E2E|FAILURE_DETAILS|results=%1|observedOrder=%2", _results, _simultaneousObservedOrder];
  ["FAIL", "TEN_WRECK_QUEUE_VALIDATION_FAILED", _extra] call _logResult;
};
