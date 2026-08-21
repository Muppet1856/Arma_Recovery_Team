/* Validates and queues a recovery request on the server. */
if (!isServer) exitWith {};
params [
  ["_wreck", objNull, [objNull]],
  ["_caller", objNull, [objNull]]
];

private _requestOwner = if (isNull _caller) then { -1 } else { owner _caller };
private _notify = {
  params ["_message"];
  if (!isNull _caller && {hasInterface} && {local _caller}) then {
    [_message] call RT_fnc_notify;
  } else {
    if (_requestOwner > 0) then {
      [_message] remoteExecCall ["RT_fnc_notify", _requestOwner];
    };
  };
};

if (isNull _wreck) exitWith { ["The wreck is no longer available."] call _notify; };

if (isRemoteExecuted) then {
  if (isNull _caller || {_requestOwner isNotEqualTo remoteExecutedOwner}) exitWith {
    diag_log format ["[RT] Rejected spoofed recovery request from owner %1.", remoteExecutedOwner];
  };
  if ((_caller distance _wreck) > 30) exitWith {
    ["Move within 30 meters of the wreck."] call _notify;
  };
};

if (alive _wreck) exitWith { ["Only destroyed vehicles can be recovered."] call _notify; };
if !(
  (_wreck isKindOf "LandVehicle") ||
  (_wreck isKindOf "Air") ||
  (_wreck isKindOf "Ship")
) exitWith { ["That object is not a recoverable vehicle."] call _notify; };

if ((_wreck getVariable ["RT_recoveryState", "UNTRACKED"]) isEqualTo "UNTRACKED") then {
  [_wreck] call RT_fnc_tagWreck;
};

private _state = _wreck getVariable ["RT_recoveryState", "AVAILABLE"];
if (_state in ["QUEUED", "ACTIVE"]) exitWith {
  ["That wreck is already queued for recovery."] call _notify;
};
if (_state isEqualTo "COMPLETED") exitWith {
  ["That wreck has already been recovered."] call _notify;
};

private _queue = missionNamespace getVariable ["RT_WRECK_QUEUE", []];
if (_wreck in _queue) exitWith {
  ["That wreck is already queued for recovery."] call _notify;
};

private _requestSide = if (isNull _caller) then { RT_SIDE } else { side group _caller };
_wreck setVariable ["RT_requestSide", _requestSide];
_wreck setVariable ["RT_requestOwner", _requestOwner];
_wreck setVariable ["RT_recoveryState", "QUEUED", true];
_wreck setVariable ["BIS_fnc_GC_ignore", true, true];

_queue pushBack _wreck;
missionNamespace setVariable ["RT_WRECK_QUEUE", _queue];

["Recovery requested. Team is en route."] call _notify;
if (!isNull _caller) then {
  if (hasInterface && {local _caller}) then {
    [_wreck, _caller] call RT_fnc_deployRequestSmoke;
  } else {
    if (_requestOwner > 0) then {
      [_wreck, _caller] remoteExecCall ["RT_fnc_deployRequestSmoke", _requestOwner];
    };
  };
};
[] spawn RT_fnc_processQueue;
