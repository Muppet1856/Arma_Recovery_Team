/*
  Native Huron flight regression.

  The aircraft is positioned once at test setup. After its engine starts, the
  test deliberately avoids setPos*, setVelocity*, and vector-orientation
  commands. Translation, descent, and hover are produced by the AI pilot.
*/
if (!isServer) exitWith {};

private _testStarted = diag_tickTime;
private _spawnPos = [2006.13, 5786.72, 55];
private _targetPos = [1695.91, 5381.09, 0];
// At 10 m and above Arma's collision avoidance can keep a rotary aircraft in
// the 20-35 m band even with forced flyInHeight. A value just below 10 m keeps
// the native flight model active while allowing a deterministic low hover at a
// safe position that has already been screened by the recovery workflow.
private _targetHeight = 9.9;
private _testTimeout = 150;
private _telemetryInterval = 0.5;
private _commandInterval = 1;

private _logResult = {
  params ["_status", "_reason", ["_heli", objNull, [objNull]], ["_extra", "", [""]]];

  private _pos = if (isNull _heli) then { [0, 0, 0] } else { getPosATL _heli };
  private _vel = if (isNull _heli) then { [0, 0, 0] } else { velocity _heli };
  private _horizontalSpeed = sqrt (((_vel # 0) ^ 2) + ((_vel # 1) ^ 2));
  private _distance = if (isNull _heli) then { -1 } else { _heli distance2D _targetPos };

  diag_log format [
    "PFLIGHT|RESULT|%1|reason=%2|elapsed=%3|distance=%4|height=%5|horizontalSpeed=%6|verticalSpeed=%7|engineOn=%8%9",
    _status,
    _reason,
    (diag_tickTime - _testStarted) toFixed 2,
    _distance toFixed 2,
    (_pos # 2) toFixed 2,
    _horizontalSpeed toFixed 2,
    (_vel # 2) toFixed 2,
    if (isNull _heli) then { false } else { isEngineOn _heli },
    _extra
  ];
};

diag_log format [
  "PFLIGHT|START|aircraft=B_Heli_Transport_03_F|spawn=%1|target=%2|targetHeight=%3",
  _spawnPos,
  _targetPos,
  _targetHeight
];

0 setOvercast 0;
0 setFog 0;
setWind [0, 0, true];

private _heli = createVehicle ["B_Heli_Transport_03_F", _spawnPos, [], 0, "FLY"];
if (isNull _heli) exitWith {
  ["FAIL", "HELICOPTER_CREATE_FAILED"] call _logResult;
};

_heli allowDamage false;
_heli setDir (_spawnPos getDir _targetPos);
_heli setPosATL _spawnPos;
createVehicleCrew _heli;

private _pilot = effectiveCommander _heli;
if (isNull _pilot) exitWith {
  ["FAIL", "PILOT_CREATE_FAILED", _heli] call _logResult;
};

private _heliGroup = group _pilot;
private _approachDelta = _targetPos vectorDiff _spawnPos;
private _approachDirection = vectorNormalized [
  _approachDelta # 0,
  _approachDelta # 1,
  0
];
private _throughPos = _targetPos vectorAdd (_approachDirection vectorMultiply 140);
_throughPos set [2, 0];
_heliGroup setBehaviourStrong "CARELESS";
_heliGroup setCombatMode "BLUE";
_heliGroup allowFleeing 0;
_heliGroup setFormation "COLUMN";
_pilot setSkill 1;

_heli engineOn true;
_heli flyInHeight [45, true];
// A helicopter considers a normal destination complete tens of metres early.
// Aim beyond the hover coordinate, then capture the aircraft ourselves only
// when telemetry says it is actually inside the terminal box.
_pilot doMove _throughPos;
_heliGroup setSpeedMode "LIMITED";
_heli limitSpeed 90;

private _engineDeadline = diag_tickTime + 12;
waitUntil {
  uiSleep 0.1;
  isEngineOn _heli || {diag_tickTime > _engineDeadline}
};
if (!isEngineOn _heli) exitWith {
  ["FAIL", "ENGINE_START_TIMEOUT", _heli] call _logResult;
};

// When Recovery Team is loaded, exercise the packaged function rather than
// the mission's reference implementation below.
if (!isNil "RT_fnc_nativePrecisionHover") exitWith {
  diag_log "PFLIGHT|CONTROLLER|MOD_FUNCTION";
  missionNamespace setVariable ["PFLIGHT_nativeMonitor", true];
  [_heli, _targetPos, _testStarted] spawn {
    params ["_monitoredHeli", "_monitoredTarget", "_monitorStarted"];
    while {missionNamespace getVariable ["PFLIGHT_nativeMonitor", false]} do {
      private _pos = getPosATL _monitoredHeli;
      private _velocity = velocity _monitoredHeli;
      diag_log format [
        "PFLIGHT|TELEMETRY|elapsed=%1|distance=%2|height=%3|horizontalSpeed=%4|verticalSpeed=%5|engineOn=%6",
        (diag_tickTime - _monitorStarted) toFixed 2,
        (_monitoredHeli distance2D _monitoredTarget) toFixed 2,
        (_pos # 2) toFixed 2,
        (sqrt (((_velocity # 0) ^ 2) + ((_velocity # 1) ^ 2))) toFixed 2,
        (_velocity # 2) toFixed 2,
        isEngineOn _monitoredHeli
      ];
      uiSleep 1;
    };
  };
  private _nativeResult = [
    _heli,
    _targetPos,
    _targetHeight,
    _testTimeout,
    12,
    "regression hover"
  ] call RT_fnc_nativePrecisionHover;
  missionNamespace setVariable ["PFLIGHT_nativeMonitor", false];

  if (isNil "_nativeResult") exitWith {
    ["FAIL", "MOD_CONTROLLER_RETURNED_NIL", _heli] call _logResult;
  };

  if (!(_nativeResult # 0)) exitWith {
    [
      "FAIL",
      "MOD_CONTROLLER_FAILED",
      _heli,
      format ["|minimumDistance=%1", (_nativeResult # 2) toFixed 2]
    ] call _logResult;
  };

  private _holdOrigin = getPosATL _heli;
  private _holdStarted = diag_tickTime;
  private _holdDuration = 12;
  private _maximumHoldDrift = 0;
  private _maximumHorizontalSpeed = 0;
  private _maximumVerticalSpeed = 0;
  private _lastModTelemetry = -1;

  waitUntil {
    uiSleep 0.1;
    private _now = diag_tickTime;
    private _pos = getPosATL _heli;
    private _velocity = velocity _heli;
    private _horizontalSpeed = sqrt (
      ((_velocity # 0) ^ 2) + ((_velocity # 1) ^ 2)
    );
    private _verticalSpeed = abs (_velocity # 2);
    private _drift = _heli distance2D _holdOrigin;

    _maximumHoldDrift = _maximumHoldDrift max _drift;
    _maximumHorizontalSpeed = _maximumHorizontalSpeed max _horizontalSpeed;
    _maximumVerticalSpeed = _maximumVerticalSpeed max _verticalSpeed;

    if ((_now - _lastModTelemetry) >= _telemetryInterval) then {
      diag_log format [
        "PFLIGHT|TELEMETRY|t=%1|phase=MOD_HOLD|x=%2|y=%3|height=%4|distance=%5|horizontalSpeed=%6|verticalSpeed=%7|engineOn=%8|holdDrift=%9",
        (_now - _testStarted) toFixed 2,
        (_pos # 0) toFixed 2,
        (_pos # 1) toFixed 2,
        (_pos # 2) toFixed 2,
        (_heli distance2D _targetPos) toFixed 2,
        _horizontalSpeed toFixed 2,
        (_velocity # 2) toFixed 2,
        isEngineOn _heli,
        _drift toFixed 2
      ];
      _lastModTelemetry = _now;
    };

    (_now - _holdStarted) >= _holdDuration ||
    {!alive _heli} ||
    {isNull _pilot}
  };

  private _finalPos = getPosATL _heli;
  private _pass =
    alive _heli &&
    {!isNull _pilot} &&
    {isEngineOn _heli} &&
    {_heli distance2D _targetPos <= 16} &&
    {abs ((_finalPos # 2) - _targetHeight) <= 3} &&
    {_maximumHoldDrift <= 5} &&
    {_maximumHorizontalSpeed <= 2} &&
    {_maximumVerticalSpeed <= 1};
  private _extra = format [
    "|minimumDistance=%1|maximumHoldDrift=%2|maximumHoldHorizontalSpeed=%3|maximumHoldVerticalSpeed=%4|controller=MOD_FUNCTION",
    (_nativeResult # 2) toFixed 2,
    _maximumHoldDrift toFixed 2,
    _maximumHorizontalSpeed toFixed 2,
    _maximumVerticalSpeed toFixed 2
  ];

  if (_pass) then {
    ["PASS", "MOD_NATIVE_AI_HOVER_STABLE", _heli, _extra] call _logResult;
  } else {
    ["FAIL", "MOD_HOLD_TOLERANCE_EXCEEDED", _heli, _extra] call _logResult;
  };
};

private _phase = "CAPTURE";
private _lastTelemetry = -1;
private _lastCommand = -1;
private _stableSince = -1;
private _captureCommanded = false;
private _minimumDistance = 1e9;
private _maximumHoldDrift = 0;
private _approachComplete = false;
private _deadline = diag_tickTime + _testTimeout;

waitUntil {
  uiSleep 0.1;

  private _now = diag_tickTime;
  private _pos = getPosATL _heli;
  private _vel = velocity _heli;
  private _distance = _heli distance2D _targetPos;
  private _horizontalSpeed = sqrt (((_vel # 0) ^ 2) + ((_vel # 1) ^ 2));
  private _verticalSpeed = _vel # 2;
  _minimumDistance = _minimumDistance min _distance;

  private _speedLimit = 8;
  private _desiredHeight = _targetHeight;

  if (_distance > 250) then {
    _phase = "CAPTURE";
    _speedLimit = 90;
    _desiredHeight = 45;
  } else {
    if (_distance > 100) then {
      _phase = "APPROACH";
      _speedLimit = 55;
      _desiredHeight = 30;
    } else {
      if (_distance > 30) then {
        _phase = "DECELERATE";
        _speedLimit = 25;
        _desiredHeight = 20;
      } else {
        if (_distance > 12) then {
          _phase = "TERMINAL";
          _speedLimit = 8;
          _desiredHeight = _targetHeight;
        } else {
          _phase = "CAPTURE";
          _speedLimit = 3;
          _desiredHeight = _targetHeight;
        };
      };
    };
  };

  if (
    !_captureCommanded &&
    {_distance <= 12} &&
    {_horizontalSpeed <= 1.5}
  ) then {
    doStop _pilot;
    _captureCommanded = true;
    _phase = "CAPTURE_HOLD";
    diag_log format [
      "PFLIGHT|CAPTURE|distance=%1|horizontalSpeed=%2|verticalSpeed=%3|height=%4",
      _distance toFixed 2,
      _horizontalSpeed toFixed 2,
      _verticalSpeed toFixed 2,
      (_pos # 2) toFixed 2
    ];
  };

  if (_captureCommanded) then {
    _phase = "CAPTURE_HOLD";
    _speedLimit = 3;
    _desiredHeight = _targetHeight;
  };

  if ((_now - _lastCommand) >= _commandInterval) then {
    // Do not refresh doMove here: repeated orders reset the helicopter's
    // maneuver state. Altitude and speed limits can change continuously.
    _heliGroup setSpeedMode "LIMITED";
    _heli limitSpeed _speedLimit;
    _heli flyInHeight [_desiredHeight, true];
    _lastCommand = _now;
  };

  private _withinCapture =
    _captureCommanded &&
    {_distance <= 12} &&
    {abs ((_pos # 2) - _targetHeight) <= 3} &&
    {_horizontalSpeed <= 1.5} &&
    {abs _verticalSpeed <= 0.8};

  if (_withinCapture) then {
    if (_stableSince < 0) then {
      _stableSince = _now;
    };
  } else {
    _stableSince = -1;
  };

  if (_stableSince >= 0 && {(_now - _stableSince) >= 4}) then {
    _approachComplete = true;
  };

  if ((_now - _lastTelemetry) >= _telemetryInterval) then {
    diag_log format [
      "PFLIGHT|TELEMETRY|t=%1|phase=%2|x=%3|y=%4|height=%5|distance=%6|horizontalSpeed=%7|verticalSpeed=%8|heading=%9|engineOn=%10|rotorH=%11|rotorV=%12",
      (_now - _testStarted) toFixed 2,
      _phase,
      (_pos # 0) toFixed 2,
      (_pos # 1) toFixed 2,
      (_pos # 2) toFixed 2,
      _distance toFixed 2,
      _horizontalSpeed toFixed 2,
      _verticalSpeed toFixed 2,
      (getDir _heli) toFixed 2,
      isEngineOn _heli,
      (_heli animationPhase "mainRotor") toFixed 4,
      (_heli animationPhase "tailRotor") toFixed 4
    ];
    _lastTelemetry = _now;
  };

  _approachComplete ||
  {!alive _heli} ||
  {isNull _pilot} ||
  {_now >= _deadline}
};

if (!_approachComplete) exitWith {
  private _reason = if (!alive _heli) then {
    "HELICOPTER_LOST"
  } else {
    if (isNull _pilot) then { "PILOT_LOST" } else { "APPROACH_TIMEOUT" }
  };
  [
    "FAIL",
    _reason,
    _heli,
    format ["|minimumDistance=%1", _minimumDistance toFixed 2]
  ] call _logResult;
};

// Capture the achieved hover using the AI's stop order. flyInHeight remains
// active, so the aircraft keeps flying rather than being frozen in space.
doStop _pilot;
_heli flyInHeight [_targetHeight, true];
_heli limitSpeed 3;
_phase = "HOLD";

private _holdStarted = diag_tickTime;
private _holdDuration = 12;
private _holdOrigin = getPosATL _heli;
private _maximumHorizontalSpeed = 0;
private _maximumVerticalSpeed = 0;

waitUntil {
  uiSleep 0.1;

  private _now = diag_tickTime;
  private _pos = getPosATL _heli;
  private _vel = velocity _heli;
  private _horizontalSpeed = sqrt (((_vel # 0) ^ 2) + ((_vel # 1) ^ 2));
  private _verticalSpeed = abs (_vel # 2);
  private _drift = _heli distance2D _holdOrigin;
  private _distance = _heli distance2D _targetPos;

  _maximumHoldDrift = _maximumHoldDrift max _drift;
  _maximumHorizontalSpeed = _maximumHorizontalSpeed max _horizontalSpeed;
  _maximumVerticalSpeed = _maximumVerticalSpeed max _verticalSpeed;

  if ((_now - _lastTelemetry) >= _telemetryInterval) then {
    diag_log format [
      "PFLIGHT|TELEMETRY|t=%1|phase=HOLD|x=%2|y=%3|height=%4|distance=%5|horizontalSpeed=%6|verticalSpeed=%7|heading=%8|engineOn=%9|holdDrift=%10|rotorH=%11|rotorV=%12",
      (_now - _testStarted) toFixed 2,
      (_pos # 0) toFixed 2,
      (_pos # 1) toFixed 2,
      (_pos # 2) toFixed 2,
      _distance toFixed 2,
      _horizontalSpeed toFixed 2,
      (_vel # 2) toFixed 2,
      (getDir _heli) toFixed 2,
      isEngineOn _heli,
      _drift toFixed 2,
      (_heli animationPhase "mainRotor") toFixed 4,
      (_heli animationPhase "tailRotor") toFixed 4
    ];
    _lastTelemetry = _now;
  };

  (_now - _holdStarted) >= _holdDuration ||
  {!alive _heli} ||
  {isNull _pilot}
};

private _finalPos = getPosATL _heli;
private _finalVelocity = velocity _heli;
private _finalDistance = _heli distance2D _targetPos;
private _finalHorizontalSpeed = sqrt (((_finalVelocity # 0) ^ 2) + ((_finalVelocity # 1) ^ 2));
private _pass =
  alive _heli &&
  {!isNull _pilot} &&
  {isEngineOn _heli} &&
  {_finalDistance <= 12} &&
  {abs ((_finalPos # 2) - _targetHeight) <= 3} &&
  {_maximumHoldDrift <= 5} &&
  {_maximumHorizontalSpeed <= 2} &&
  {_maximumVerticalSpeed <= 1};

private _extra = format [
  "|minimumDistance=%1|maximumHoldDrift=%2|maximumHoldHorizontalSpeed=%3|maximumHoldVerticalSpeed=%4",
  _minimumDistance toFixed 2,
  _maximumHoldDrift toFixed 2,
  _maximumHorizontalSpeed toFixed 2,
  _maximumVerticalSpeed toFixed 2
];

if (_pass) then {
  ["PASS", "NATIVE_AI_HOVER_STABLE", _heli, _extra] call _logResult;
} else {
  ["FAIL", "HOLD_TOLERANCE_EXCEEDED", _heli, _extra] call _logResult;
};
