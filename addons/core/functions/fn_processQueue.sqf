/* Processes the server-owned FIFO queue one wreck at a time. */
if (!isServer) exitWith {};
if (missionNamespace getVariable ["RT_ACTIVE_PROC", false]) exitWith {};

missionNamespace setVariable ["RT_ACTIVE_PROC", true];

while { true } do {
  private _queue = (missionNamespace getVariable ["RT_WRECK_QUEUE", []]) select { !isNull _x };
  if (_queue isEqualTo []) exitWith {};

  private _wreck = _queue deleteAt 0;
  missionNamespace setVariable ["RT_WRECK_QUEUE", _queue];
  missionNamespace setVariable ["RT_ACTIVE_WRECK", _wreck];
  _wreck setVariable ["RT_recoveryState", "ACTIVE", true];

  [format ["[RT] Recovery started for %1 at %2.", typeOf _wreck, getPosWorld _wreck]] call RT_fnc_debugLog;
  private _requestOwner = _wreck getVariable ["RT_requestOwner", -1];
  private _success = ([_wreck] call RT_fnc_recoverWreck) isEqualTo true;

  if (_success) then {
    if (!isNull _wreck) then {
      _wreck setVariable ["RT_recoveryState", "COMPLETED", true];
      _wreck setVariable ["BIS_fnc_GC_ignore", false, true];
    };
    private _tagged = (missionNamespace getVariable ["RT_WRECK_TAGGED", []]) - [_wreck, objNull];
    missionNamespace setVariable ["RT_WRECK_TAGGED", _tagged];
    if (_requestOwner in [0, 2] && {hasInterface}) then {
      ["Recovery completed."] call RT_fnc_notify;
    } else {
      if (_requestOwner > 2) then {
        ["Recovery completed."] remoteExecCall ["RT_fnc_notify", _requestOwner];
      };
    };
    ["[RT] Recovery completed."] call RT_fnc_debugLog;
  } else {
    if (!isNull _wreck) then {
      _wreck setVariable ["RT_recoveryState", "FAILED", true];
      _wreck setVariable ["BIS_fnc_GC_ignore", false, true];
    };
    if (_requestOwner in [0, 2] && {hasInterface}) then {
      ["Recovery failed. The wreck can be requested again."] call RT_fnc_notify;
    } else {
      if (_requestOwner > 2) then {
        ["Recovery failed. The wreck can be requested again."] remoteExecCall ["RT_fnc_notify", _requestOwner];
      };
    };
    diag_log "[RT] Recovery failed; queue processing will continue.";
  };

  missionNamespace setVariable ["RT_ACTIVE_WRECK", objNull];
};

missionNamespace setVariable ["RT_ACTIVE_WRECK", objNull];
missionNamespace setVariable ["RT_ACTIVE_PROC", false];

// Close the small race where a request arrives as the worker is stopping.
if ((missionNamespace getVariable ["RT_WRECK_QUEUE", []]) isNotEqualTo []) then {
  [] spawn RT_fnc_processQueue;
};
