/*
  Moves an AI-flown helicopter into a stable low hover without forcing vehicle
  position, velocity, or orientation. Returns:

  [success, achievedPositionATL, minimumDistance, maximumCaptureDrift, commandedHeight]
*/
if (!isServer) exitWith { [false, [0, 0, 0], -1, -1, -1] };

params [
  ["_heli", objNull, [objNull]],
  ["_targetPos", [0, 0, 0], [[]], 3],
  ["_requestedHeight", 9.9, [0]],
  ["_timeout", 120, [0]],
  ["_captureRadius", 12, [0]],
  ["_label", "precision hover", [""]]
];

if (isNull _heli || {!alive _heli} || {!canMove _heli}) exitWith {
  [false, [0, 0, 0], -1, -1, -1]
};

private _pilot = effectiveCommander _heli;
if (isNull _pilot || {!alive _pilot}) exitWith {
  [false, getPosATL _heli, -1, -1, -1]
};

private _group = group _pilot;
private _target = +_targetPos;
_target set [2, 0];

// Arma 3 collision avoidance can hold rotary aircraft in a 20-35 m shelf for
// flyInHeight values >= 10. A sub-10 command retains the native flight model
// but allows the pilot to establish the low hover needed for rope operations.
private _commandedHeight = ((_requestedHeight min 9.9) max 7.5);
private _radius = (_captureRadius max 8) min 20;
private _stopRadius = _radius + 4;
private _startPos = getPosATL _heli;
private _approachDelta = _target vectorDiff _startPos;
private _approachDirection = if ((_heli distance2D _target) < 1) then {
  [sin (getDir _heli), cos (getDir _heli), 0]
} else {
  vectorNormalized [_approachDelta # 0, _approachDelta # 1, 0]
};
private _throughPos = _target vectorAdd (_approachDirection vectorMultiply 140);
_throughPos set [2, 0];

_heli engineOn true;
_heli land "NONE";
_pilot enableAI "MOVE";
_group setSpeedMode "LIMITED";
_pilot doMove _throughPos;
_heli limitSpeed 90;

private _deadline = diag_tickTime + (_timeout max 30);
private _lastControlUpdate = -1;
private _captureCommanded = false;
private _captureOrigin = [0, 0, 0];
private _stableSince = -1;
private _minimumDistance = 1e9;
private _maximumCaptureDrift = 0;
private _success = false;
private _approachAttempt = 1;
private _passMinimumDistance = 1e9;
private _lastApproachCommand = diag_tickTime;

diag_log format [
  "[RT] Native %1 started: helicopter=%2, from=%3, target=%4, commandedHeight=%5m, captureRadius=%6m.",
  _label,
  typeOf _heli,
  _startPos,
  _target,
  _commandedHeight,
  _radius
];

waitUntil {
  uiSleep 0.1;

  private _now = diag_tickTime;
  private _operational = alive _heli && {canMove _heli} && {alive _pilot};
  private _pos = getPosATL _heli;
  private _velocity = velocity _heli;
  private _distance = _heli distance2D _target;
  private _horizontalSpeed = sqrt (
    ((_velocity # 0) ^ 2) + ((_velocity # 1) ^ 2)
  );
  private _verticalSpeed = _velocity # 2;
  _minimumDistance = _minimumDistance min _distance;
  _passMinimumDistance = _passMinimumDistance min _distance;

  private _speedLimit = 3;
  private _desiredHeight = _commandedHeight;
  if (!_captureCommanded) then {
    if (_distance > 250) then {
      _speedLimit = 90;
      _desiredHeight = 45;
    } else {
      if (_distance > 120) then {
        _speedLimit = 55;
        _desiredHeight = 30;
      } else {
        if (_distance > 80) then {
          _speedLimit = 30;
          _desiredHeight = 20;
        } else {
          if (_distance > 40) then {
            _speedLimit = 12;
          } else {
            _speedLimit = 5;
          };
        };
      };
    };

    // Arma can curve around a point for terrain avoidance and then consider
    // the through-point complete tens of metres beyond it. When that happens,
    // make a bounded reverse pass from the settled position. Commands are not
    // refreshed continuously because repeated doMove calls can pin the pilot.
    private _missedPass =
      _distance > _stopRadius &&
      {_approachAttempt < 4} &&
      {(_now - _lastApproachCommand) >= 8} &&
      {
        (_horizontalSpeed <= 0.75 && {_distance < 150}) ||
        {
          _passMinimumDistance < 80 &&
          {_distance >= (_passMinimumDistance + 15)} &&
          {_horizontalSpeed <= 2.5}
        }
      };
    if (_missedPass) then {
      private _retryDelta = _target vectorDiff _pos;
      private _retryDirection = vectorNormalized [
        _retryDelta # 0,
        _retryDelta # 1,
        0
      ];
      _throughPos = _target vectorAdd (_retryDirection vectorMultiply 140);
      _throughPos set [2, 0];
      _pilot enableAI "MOVE";
      _pilot doMove _throughPos;
      _approachAttempt = _approachAttempt + 1;
      _passMinimumDistance = _distance;
      _lastApproachCommand = _now;
      diag_log format [
        "[RT] Native %1 reacquiring after missed pass: attempt=%2, position=%3, distance=%4m, nextThroughPoint=%5.",
        _label,
        _approachAttempt,
        _pos,
        _distance toFixed 2,
        _throughPos
      ];
    };

    // Begin native braking immediately on entering the terminal gate. Speed
    // is reduced well before this point; an additional speed condition here
    // can still let a heavy airframe cross the gate before Arma applies it.
    if (_distance <= _stopRadius) then {
      doStop _pilot;
      _captureCommanded = true;
      _captureOrigin = +_pos;
      diag_log format [
        "[RT] Native %1 captured: position=%2, distance=%3m, horizontalSpeed=%4m/s, verticalSpeed=%5m/s.",
        _label,
        _pos,
        _distance toFixed 2,
        _horizontalSpeed toFixed 2,
        _verticalSpeed toFixed 2
      ];
    };
  } else {
    _maximumCaptureDrift = _maximumCaptureDrift max (_heli distance2D _captureOrigin);
  };

  private _controlInterval = [1, 0.25] select (_distance <= 100);
  if ((_now - _lastControlUpdate) >= _controlInterval) then {
    _group setSpeedMode "LIMITED";
    _heli limitSpeed _speedLimit;
    _heli flyInHeight [_desiredHeight, true];
    _lastControlUpdate = _now;
  };

  private _stable =
    _captureCommanded &&
    {_distance <= _stopRadius} &&
    {abs ((_pos # 2) - _commandedHeight) <= 3} &&
    {_horizontalSpeed <= 1.5} &&
    {abs _verticalSpeed <= 1};
  if (_stable) then {
    if (_stableSince < 0) then {
      _stableSince = _now;
    };
    if ((_now - _stableSince) >= 3) then {
      _success = true;
    };
  } else {
    _stableSince = -1;
  };

  _success || {!_operational} || {_now >= _deadline}
};

if (!_success) then {
  _pilot enableAI "MOVE";
  private _maxSpeed = getNumber (configOf _heli >> "maxSpeed");
  _heli limitSpeed (2 * _maxSpeed);
  diag_log format [
    "[RT] Native %1 failed: position=%2, distance=%3m, minimumDistance=%4m, velocity=%5, engineOn=%6.",
    _label,
    getPosATL _heli,
    (_heli distance2D _target) toFixed 2,
    _minimumDistance toFixed 2,
    velocity _heli,
    isEngineOn _heli
  ];
} else {
  diag_log format [
    "[RT] Native %1 stable: position=%2, distance=%3m, minimumDistance=%4m, maximumCaptureDrift=%5m, engineOn=%6.",
    _label,
    getPosATL _heli,
    (_heli distance2D _target) toFixed 2,
    _minimumDistance toFixed 2,
    _maximumCaptureDrift toFixed 2,
    isEngineOn _heli
  ];
};

[
  _success,
  getPosATL _heli,
  _minimumDistance,
  _maximumCaptureDrift,
  _commandedHeight
]
