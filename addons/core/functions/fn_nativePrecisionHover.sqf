/*
  Moves an AI-flown helicopter into a stable hover without forcing vehicle
  position, velocity, or orientation. Returns:

  [success, achievedPositionATL, minimumDistance, maximumCaptureDrift, commandedHeight]
*/
if (!isServer) exitWith { [false, [0, 0, 0], -1, -1, -1] };

params [
  ["_heli", objNull, [objNull]],
  ["_targetPos", [0, 0, 0], [[]], 3],
  ["_requestedHeight", 30, [0]],
  ["_timeout", 120, [0]],
  ["_captureRadius", 12, [0]],
  ["_label", "precision hover", [""]],
  ["_allowLowFallback", true, [true]],
  ["_acceptHighAvoidanceShelf", false, [true]]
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

// Fast-rope insertion requests a 30 m shelf and may explicitly fall back below
// 10 m only at a canopy-clear corridor. Sling hookup can instead accept Arma's
// stable high collision-avoidance shelf because setSlingLoad does not require
// the aircraft to descend to rope reach over the wreck.
private _commandedHeight = ((_requestedHeight min 32) max 7);
private _minimumMeasuredATL = ((_commandedHeight - 2.5) max 7.25);
private _maximumMeasuredATL = _commandedHeight + 3;
private _descentArrestHeight = ((_commandedHeight + 10) min 45);
// Fast-rope calls use a tight box. Native sling calls may use a wider box
// because setSlingLoad repositions viable cargo beneath the aircraft and is not
// constrained by the personnel rope corridor.
private _radius = (_captureRadius max 8) min 50;
// The Huron needs roughly one airframe length to brake without a low-level
// orbit. Callers retain separate insertion and sling envelopes through the
// base capture radius.
private _stopRadius = _radius + 15;
private _startPos = getPosATL _heli;
private _startDistance = _heli distance2D _target;
// A helicopter handed over from landing/team recovery can already be just
// outside the normal terminal gate. Widen that first gate slightly and keep
// the initial speed low so a close pickup cannot begin a large circling pass.
if (_startDistance <= (_stopRadius + 6)) then {
  _stopRadius = _stopRadius + 6;
};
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
_heli setVariable ["RT_nativeHoverFallback", false];
_heli setVariable ["RT_nativeHoverAvoidanceShelf", false];
_pilot enableAI "MOVE";
_group setSpeedMode "LIMITED";
_pilot doMove _throughPos;
_heli limitSpeed ([90, 5] select (_startDistance <= 40));

private _deadline = diag_tickTime + (_timeout max 30);
private _lastControlUpdate = -1;
private _captureCommanded = false;
private _captureOrigin = [0, 0, 0];
private _captureAim = +_target;
private _lastCaptureMoveCommand = -1;
private _horizontalCentered = false;
private _horizontalCenteredSince = -1;
private _descentStartedAt = -1;
private _altitudeAvoidanceFallback = false;
private _descentStage = 0;
private _descentStageStableSince = -1;
private _stableSince = -1;
private _minimumDistance = 1e9;
private _maximumCaptureDrift = 0;
private _success = false;
private _approachAttempt = 1;
private _passMinimumDistance = 1e9;
private _lastApproachCommand = diag_tickTime;

[format [
  "[RT] Native %1 started: helicopter=%2, from=%3, target=%4, forcedHeight=%5m, captureRadius=%6m.",
  _label,
  typeOf _heli,
  _startPos,
  _target,
  _commandedHeight,
  _radius
]] call RT_fnc_debugLog;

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
        _desiredHeight = 45;
      } else {
        if (_distance > 80) then {
          _speedLimit = 30;
          _desiredHeight = 45;
        } else {
          // Stay well above the terrain and canopy until the Huron is centered
          // over the verified hover point. Low descent begins vertically.
          _desiredHeight = 45;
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
      [format [
        "[RT] Native %1 reacquiring after missed pass: attempt=%2, position=%3, distance=%4m, nextThroughPoint=%5.",
        _label,
        _approachAttempt,
        _pos,
        _distance toFixed 2,
        _throughPos
      ]] call RT_fnc_debugLog;
    };

    // Begin native braking immediately on entering the terminal gate. Speed
    // is reduced well before this point; an additional speed condition here
    // can still let a heavy airframe cross the gate before Arma applies it.
    if (_distance <= _stopRadius) then {
      private _captureDelta = _target vectorDiff _pos;
      private _captureDirection = if (_distance < 1) then {
        _approachDirection
      } else {
        vectorNormalized [_captureDelta # 0, _captureDelta # 1, 0]
      };
      // Arma's heavy-helicopter AI normally declares a doMove point complete
      // roughly 60 m early. Aim beyond the verified hover point so the physical
      // aircraft centers over it before beginning the vertical descent.
      _captureAim = _target vectorAdd (_captureDirection vectorMultiply 60);
      _captureAim set [2, 0];
      // Re-task the vehicle itself. A second pilot-level doMove is ignored by
      // Arma after the heavy helicopter declares the approach leg complete,
      // while vehicle move remains authoritative for the current airframe.
      _heli move _captureAim;
      _captureCommanded = true;
      _captureOrigin = +_pos;
      _lastCaptureMoveCommand = _now;
      [format [
        "[RT] Native %1 captured: position=%2, distance=%3m, horizontalSpeed=%4m/s, verticalSpeed=%5m/s, centeringAim=%6.",
        _label,
        _pos,
        _distance toFixed 2,
        _horizontalSpeed toFixed 2,
        _verticalSpeed toFixed 2,
        _captureAim
      ]] call RT_fnc_debugLog;
    };
  } else {
    _maximumCaptureDrift = _maximumCaptureDrift max (_heli distance2D _captureOrigin);
  };

  // Center at a native 45 m shelf before descending. This prevents a Huron
  // that normally stops one airframe short from descending into terrain or
  // canopy beside an otherwise clear insertion point.
  if (_captureCommanded) then {
    _speedLimit = [5, 3] select _horizontalCentered;
    if (!_horizontalCentered) then {
      _desiredHeight = 45;
      private _centeredNow =
        _distance <= _radius &&
        {_horizontalSpeed <= 3};
      if (_centeredNow) then {
        if (_horizontalCenteredSince < 0) then {
          _horizontalCenteredSince = _now;
        };
        if ((_now - _horizontalCenteredSince) >= 1) then {
          // The vehicle-level centering move deliberately aims beyond the
          // hover coordinate so the Huron cannot declare the leg complete
          // early. Cancel that temporary leg as soon as telemetry confirms
          // the airframe is centered; otherwise it keeps flying through the
          // target while the vertical controller is trying to descend.
          doStop _pilot;
          _horizontalCentered = true;
          _descentStartedAt = _now;
          _descentStage = 0;
          _descentStageStableSince = -1;
          [format [
            "[RT] Native %1 horizontally centered: position=%2, distance=%3m, height=%4m; beginning vertical descent.",
            _label,
            _pos,
            _distance toFixed 2,
            (_pos # 2) toFixed 2
          ]] call RT_fnc_debugLog;
        };
      } else {
        _horizontalCenteredSince = -1;
        // Heavy helicopters can declare a vehicle move complete one airframe
        // short of its aim. When that leaves the aircraft fully stopped outside
        // the terminal box, issue one measured second leg through the target.
        // The ten-second gate prevents continuous movement-order spam.
        if (
          (_now - _lastCaptureMoveCommand) >= 10 &&
          {_distance > _radius} &&
          {_horizontalSpeed <= 1.5}
        ) then {
          private _recenterDelta = _target vectorDiff _pos;
          private _recenterDirection = vectorNormalized [
            _recenterDelta # 0,
            _recenterDelta # 1,
            0
          ];
          _captureAim = _target vectorAdd (
            _recenterDirection vectorMultiply 30
          );
          _captureAim set [2, 0];
          _heli move _captureAim;
          _lastCaptureMoveCommand = _now;
          [format [
            "[RT] Native %1 bounded recenter ordered: position=%2, distance=%3m, aim=%4.",
            _label,
            _pos,
            _distance toFixed 2,
            _captureAim
          ]] call RT_fnc_debugLog;
        };
      };
    } else {
      if (
        !_altitudeAvoidanceFallback &&
        {_commandedHeight >= 10} &&
        {_descentStartedAt >= 0} &&
        {(_now - _descentStartedAt) >= 10} &&
        {(_pos # 2) > (_maximumMeasuredATL + 8)} &&
        {abs _verticalSpeed <= 1} &&
        {_allowLowFallback || _acceptHighAvoidanceShelf}
      ) then {
        private _refusedHeight = _pos # 2;
        _altitudeAvoidanceFallback = true;
        if (_acceptHighAvoidanceShelf) then {
          // Sling hookup is a native command, not a physical rope constraint.
          // Keep the stable avoidance altitude over an obstructed wreck rather
          // than driving a heavy helicopter down into the canopy.
          _heli setVariable ["RT_nativeHoverAvoidanceShelf", true];
          _commandedHeight = _refusedHeight;
          _minimumMeasuredATL = (_refusedHeight - 3) max 10;
          _maximumMeasuredATL = _refusedHeight + 3;
          _descentArrestHeight = _refusedHeight + 10;
          _descentStage = 2;
          _descentStageStableSince = -1;
          [format [
            "[RT] Native %1 high avoidance shelf accepted: requestedHeight=%2m, operatingHeight=%3m.",
            _label,
            _requestedHeight,
            _commandedHeight toFixed 2
          ]] call RT_fnc_debugLog;
        } else {
          _heli setVariable ["RT_nativeHoverFallback", true];
          _commandedHeight = 9.9;
          _minimumMeasuredATL = 7.25;
          _maximumMeasuredATL = 12.9;
          _descentArrestHeight = 19.9;
          // The forced sub-10 syntax preserves native AI flight but bypasses
          // the rotary-wing avoidance shelf. The canopy-clear site selected by
          // the caller makes this a safe hover fallback, never a landing order.
          _descentStage = 2;
          _descentStageStableSince = -1;
          [format [
            "[RT] Native %1 altitude-avoidance fallback engaged: requestedHeight=%2m, refusedHeight=%3m, fallbackHeight=%4m.",
            _label,
            _requestedHeight,
            _refusedHeight toFixed 2,
            _commandedHeight
          ]] call RT_fnc_debugLog;
        };
      };
      if (_descentStage isEqualTo 0) then {
        _desiredHeight = _commandedHeight;
        if ((_pos # 2) <= (_commandedHeight + 8) && {_verticalSpeed < -1.2}) then {
          _descentStage = 1;
          _descentStageStableSince = -1;
          [format [
            "[RT] Native %1 descent arrest started at %2m ATL, verticalSpeed=%3m/s.",
            _label,
            (_pos # 2) toFixed 2,
            _verticalSpeed toFixed 2
          ]] call RT_fnc_debugLog;
        } else {
          if ((_pos # 2) <= _maximumMeasuredATL && {abs _verticalSpeed <= 0.5}) then {
            _descentStage = 2;
          };
        };
      };
      if (_descentStage isEqualTo 1) then {
        _desiredHeight = _descentArrestHeight;
        private _descentArrested =
          (_pos # 2) >= (_commandedHeight + 0.25) && {_verticalSpeed >= -0.4};
        if (_descentArrested) then {
          if (_descentStageStableSince < 0) then {
            _descentStageStableSince = _now;
          };
          if ((_now - _descentStageStableSince) >= 1) then {
            _descentStage = 2;
            _descentStageStableSince = -1;
            [format [
              "[RT] Native %1 descent arrested at %2m ATL, verticalSpeed=%3m/s; resuming terminal hover.",
              _label,
              (_pos # 2) toFixed 2,
              _verticalSpeed toFixed 2
            ]] call RT_fnc_debugLog;
          };
        } else {
          _descentStageStableSince = -1;
        };
      };
      if (_descentStage isEqualTo 2) then {
        _desiredHeight = _commandedHeight;
        if ((_pos # 2) < _minimumMeasuredATL && {_verticalSpeed < -0.5}) then {
          _descentStage = 1;
          _descentStageStableSince = -1;
        };
      };
    };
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
    {_horizontalCentered} &&
    {_descentStage >= 2} &&
    {_distance <= _radius} &&
    {(_pos # 2) >= _minimumMeasuredATL} &&
    {(_pos # 2) <= _maximumMeasuredATL} &&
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
  [format [
    "[RT] Native %1 failed: position=%2, distance=%3m, minimumDistance=%4m, velocity=%5, engineOn=%6, canMove=%7, damage=%8, hitPointDamage=%9.",
    _label,
    getPosATL _heli,
    (_heli distance2D _target) toFixed 2,
    _minimumDistance toFixed 2,
    velocity _heli,
    isEngineOn _heli,
    canMove _heli,
    damage _heli,
    getAllHitPointsDamage _heli
  ]] call RT_fnc_debugLog;
} else {
  [format [
    "[RT] Native %1 stable: position=%2, distance=%3m, minimumDistance=%4m, maximumCaptureDrift=%5m, engineOn=%6.",
    _label,
    getPosATL _heli,
    (_heli distance2D _target) toFixed 2,
    _minimumDistance toFixed 2,
    _maximumCaptureDrift toFixed 2,
    isEngineOn _heli
  ]] call RT_fnc_debugLog;
};

[
  _success,
  getPosATL _heli,
  _minimumDistance,
  _maximumCaptureDrift,
  _commandedHeight
]
