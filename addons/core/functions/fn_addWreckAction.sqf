params [["_wreck", objNull, [objNull]]];

if (!hasInterface || {isNull _wreck}) exitWith {};
if ((_wreck getVariable ["RT_localActionId", -1]) >= 0) exitWith {};

private _actionId = _wreck addAction [
  "Call Recovery Team",
  {
    params ["_target", "_caller"];
    [_target, _caller] remoteExecCall ["RT_fnc_startRecovery", 2];
  },
  nil,
  2,
  true,
  true,
  "",
  "!alive _target && {(_target getVariable ['RT_recoveryState', 'AVAILABLE']) in ['AVAILABLE', 'FAILED']}",
  25
];

_wreck setVariable ["RT_localActionId", _actionId];
