/* Ejects anyone who is not part of the server-created Recovery Team asset. */
params [
  ["_unit", objNull, [objNull]],
  ["_heli", objNull, [objNull]]
];

if (
  isNull _unit ||
  {isNull _heli} ||
  {_unit getVariable ["RT_isRecoveryCrew", false]}
) exitWith { false };

if (local _unit && {vehicle _unit isEqualTo _heli}) then {
  moveOut _unit;
  unassignVehicle _unit;
  if (hasInterface && {_unit isEqualTo player}) then {
    ["This aircraft is reserved for the AI Recovery Team."] call RT_fnc_notify;
  };
};

true
