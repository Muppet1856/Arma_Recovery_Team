/* Dedicated-server markerless spawn, loaded exit, and cleanup regression. */
if (!isServer) exitWith {};

private _startedAt = diag_tickTime;
private _wreckPos = [2000, 5200, 0];
private _logResult = {
  params ["_status", "_reason", ["_extra", "", [""]]];
  diag_log format [
    "RT_OFFMAP_E2E|RESULT|%1|reason=%2|elapsed=%3%4",
    _status,
    _reason,
    (diag_tickTime - _startedAt) toFixed 2,
    _extra
  ];
};
private _insidePlayableArea = {
  params ["_position"];
  (_position # 0) >= 0 &&
  {(_position # 0) <= worldSize} &&
  {(_position # 1) >= 0} &&
  {(_position # 1) <= worldSize}
};

waitUntil {
  uiSleep 0.1;
  !isNil "RT_fnc_startRecovery" &&
  {!isNil "RT_fnc_spawnHelo"} &&
  {missionNamespace getVariable ["RT_ACTIVE_PROC", false] isEqualTo false}
};

deleteMarker "RT_Helicopter_Rally_Marker";
deleteMarker "RT_Ready_Room_Marker";
RT_DEBUG_LOGGING = true;
RT_ENABLE_FASTROPE = true;
RT_ALLOW_LANDING_FALLBACK = false;
RT_RECOVERY_MODE = "REPAIR";
RT_AUTO_FACTION = true;
RT_HOVER_ALT = 30;
RT_CRUISE_ALT = 45;
RT_LIFT_ALT = 35;
RT_ALLOW_ATTACH_FALLBACK = true;
RT_TRANSIT_TIMEOUT = 300;
RT_LANDING_TIMEOUT = 180;
RT_RIG_TIMEOUT = 120;
RT_RTB_TIMEOUT = 300;
[] call RT_fnc_initializeBase;

private _preexistingAsset = missionNamespace getVariable ["RT_PERSISTENT_ASSET", []];
private _preexistingHelicopters = vehicles select {
  alive _x && {_x isKindOf "Helicopter"} && {typeOf _x isEqualTo "B_Heli_Transport_03_F"}
};
if (_preexistingAsset isNotEqualTo [] || {_preexistingHelicopters isNotEqualTo []}) exitWith {
  ["FAIL", "MARKERLESS_MODE_PRESPAWNED_AIRCRAFT"] call _logResult;
};

private _caller = playableUnits param [0, objNull];
if (isNull _caller) then {
  private _callerGroup = createGroup [west, true];
  _caller = _callerGroup createUnit ["B_Soldier_F", _wreckPos, [], 0, "NONE"];
};
_caller setPosATL (_wreckPos vectorAdd [15, 0, 0]);
_caller addMagazine "SmokeShellBlue";

private _wreck = createVehicle ["B_MRAP_01_F", _wreckPos, [], 0, "CAN_COLLIDE"];
if (isNull _wreck) exitWith {
  ["FAIL", "VEHICLE_CREATE_FAILED"] call _logResult;
};
_wreck setPosATL _wreckPos;
_wreck setDamage [1, true];
private _destroyDeadline = diag_tickTime + 15;
waitUntil {uiSleep 0.1; !alive _wreck || {diag_tickTime >= _destroyDeadline}};
if (alive _wreck) exitWith {
  ["FAIL", "VEHICLE_DESTRUCTION_FAILED"] call _logResult;
};

[_wreck, _caller] call RT_fnc_startRecovery;
diag_log "RT_OFFMAP_E2E|EVENT|RECOVERY_REQUESTED";

private _seenOffMapSpawn = false;
private _seenEnteredMap = false;
private _seenTeamAboard = false;
private _seenPrecisionHover = false;
private _seenTeamDeployed = false;
private _seenTeamRecovered = false;
private _seenWreckSecured = false;
private _seenLoadedDeparture = false;
private _seenLoadedOffMapExit = false;
private _seenTouchdown = false;
private _seenCleanup = false;
private _maxConcurrentHelicopters = 0;
private _failure = "";
private _deadline = diag_tickTime + 900;

waitUntil {
  uiSleep 0.1;
  private _helicopters = vehicles select {
    alive _x && {_x isKindOf "Helicopter"} && {typeOf _x isEqualTo "B_Heli_Transport_03_F"}
  };
  _maxConcurrentHelicopters = _maxConcurrentHelicopters max (count _helicopters);
  private _heli = _helicopters param [0, objNull];
  private _team = allUnits select {alive _x && {typeOf _x isEqualTo "B_engineer_F"}};
  private _groundTeam = _team select {vehicle _x isEqualTo _x};
  private _aboardTeam = if (isNull _heli) then {[]} else {_team select {vehicle _x isEqualTo _heli}};

  if (!_seenOffMapSpawn && {!isNull _heli}) then {
    _seenOffMapSpawn = !([getPosATL _heli] call _insidePlayableArea);
    diag_log format [
      "RT_OFFMAP_E2E|EVENT|OFFMAP_SPAWN|observed=%1|position=%2|engineOn=%3",
      _seenOffMapSpawn,
      getPosATL _heli,
      isEngineOn _heli
    ];
  };
  if (!_seenTeamAboard && {!isNull _heli} && {_team isNotEqualTo []} && {count _aboardTeam isEqualTo count _team}) then {
    _seenTeamAboard = true;
  };
  if (!_seenEnteredMap && {!isNull _heli} && {[getPosATL _heli] call _insidePlayableArea}) then {
    _seenEnteredMap = true;
    diag_log format ["RT_OFFMAP_E2E|EVENT|ENTERED_PLAYABLE_AREA|position=%1", getPosATL _heli];
  };
  if (
    _seenEnteredMap &&
    {!_seenTouchdown} &&
    {!isNull _heli} &&
    {[getPosATL _heli] call _insidePlayableArea} &&
    {isTouchingGround _heli} &&
    {((getPosATL _heli) # 2) < 2}
  ) then {
    _seenTouchdown = true;
    _failure = "HELICOPTER_TOUCHED_DOWN";
  };

  if (!isNull _heli && {!isNull _wreck}) then {
    private _velocity = velocity _heli;
    private _horizontalSpeed = sqrt (((_velocity # 0) ^ 2) + ((_velocity # 1) ^ 2));
    private _height = (getPosATL _heli) # 2;
    if (
      !_seenPrecisionHover &&
      {_heli distance2D _wreck <= 45} &&
      {_height >= (RT_HOVER_ALT - 2.5)} &&
      {_height <= (RT_HOVER_ALT + 3)} &&
      {_horizontalSpeed <= 2} &&
      {abs (_velocity # 2) <= 1} &&
      {isEngineOn _heli}
    ) then {
      _seenPrecisionHover = true;
      diag_log format ["RT_OFFMAP_E2E|EVENT|PRECISION_HOVER|position=%1", getPosATL _heli];
    };
  };
  if (_seenTeamAboard && {!_seenTeamDeployed} && {_groundTeam isNotEqualTo []}) then {
    _seenTeamDeployed = true;
  };
  if (
    _seenTeamDeployed &&
    {!_seenTeamRecovered} &&
    {_team isNotEqualTo []} &&
    {!isNull _heli} &&
    {count _aboardTeam isEqualTo count _team}
  ) then {
    _seenTeamRecovered = true;
  };
  if (!_seenWreckSecured && {!isNull _wreck} && {!isNull attachedTo _wreck}) then {
    _seenWreckSecured = true;
  };
  if (
    _seenWreckSecured &&
    {!_seenLoadedDeparture} &&
    {!isNull _wreck} &&
    {!isNull _heli} &&
    {_heli distance2D _wreckPos > 100} &&
    {_heli distance2D _wreck < 25} &&
    {((getPosATL _wreck) # 2) > 2}
  ) then {
    _seenLoadedDeparture = true;
    diag_log format ["RT_OFFMAP_E2E|EVENT|LOADED_DEPARTURE|helicopter=%1|wreck=%2", getPosATL _heli, getPosATL _wreck];
  };
  if (
    _seenLoadedDeparture &&
    {!_seenLoadedOffMapExit} &&
    {!isNull _wreck} &&
    {!isNull _heli} &&
    {!([getPosATL _heli] call _insidePlayableArea)} &&
    {_heli distance2D _wreck < 25}
  ) then {
    _seenLoadedOffMapExit = true;
    diag_log format ["RT_OFFMAP_E2E|EVENT|LOADED_OFFMAP_EXIT|helicopter=%1|wreck=%2", getPosATL _heli, getPosATL _wreck];
  };

  if (
    isNull _wreck &&
    {_helicopters isEqualTo []} &&
    {!(missionNamespace getVariable ["RT_ACTIVE_PROC", false])}
  ) then {
    _seenCleanup = true;
  };
  if (!isNull _wreck && {(_wreck getVariable ["RT_recoveryState", ""]) isEqualTo "FAILED"}) then {
    _failure = "RECOVERY_STATE_FAILED";
  };
  if (diag_tickTime >= _deadline) then {
    _failure = "RECOVERY_TIMEOUT";
  };

  _seenCleanup || {_failure isNotEqualTo ""}
};

private _passed =
  _failure isEqualTo "" &&
  {_seenOffMapSpawn} &&
  {_seenEnteredMap} &&
  {_seenTeamAboard} &&
  {_seenPrecisionHover} &&
  {_seenTeamDeployed} &&
  {_seenTeamRecovered} &&
  {_seenWreckSecured} &&
  {_seenLoadedDeparture} &&
  {_seenLoadedOffMapExit} &&
  {!_seenTouchdown} &&
  {_seenCleanup} &&
  {_maxConcurrentHelicopters <= 1};
private _extra = format [
  "|offMapSpawn=%1|enteredMap=%2|teamAboard=%3|precisionHover=%4|teamDeployed=%5|teamRecovered=%6|wreckSecured=%7|loadedDeparture=%8|loadedOffMapExit=%9|touchdown=%10|cleanup=%11|maxConcurrentHelicopters=%12",
  _seenOffMapSpawn,
  _seenEnteredMap,
  _seenTeamAboard,
  _seenPrecisionHover,
  _seenTeamDeployed,
  _seenTeamRecovered,
  _seenWreckSecured,
  _seenLoadedDeparture,
  _seenLoadedOffMapExit,
  _seenTouchdown,
  _seenCleanup,
  _maxConcurrentHelicopters
];

if (_passed) then {
  ["PASS", "OFFMAP_RECOVERY_COMPLETED", _extra] call _logResult;
} else {
  ["FAIL", if (_failure isEqualTo "") then {"OFFMAP_VALIDATION_FAILED"} else {_failure}, _extra] call _logResult;
};
