params [
  ["_logic", objNull, [objNull]],
  ["_units", [], [[]]],
  ["_activated", true, [true]]
];

if (!isServer || {!_activated} || {isNull _logic}) exitWith {};

private _radius = ((_logic getVariable ["Radius", 50]) max 5) min 500;
private _position = getPosATL _logic;
private _candidates = (nearestObjects [_position, ["LandVehicle", "Air", "Ship"], _radius]) select { !alive _x };

if (_candidates isNotEqualTo []) then {
  private _wreck = _candidates # 0;
  [_wreck] call RT_fnc_tagWreck;
  [_wreck, objNull] call RT_fnc_startRecovery;
};

deleteVehicle _logic;
