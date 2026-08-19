if (!hasInterface) exitWith {};
private _obj = cursorObject;
if (isNull _obj) exitWith { hint "No target."; };
if (!(_obj isKindOf "LandVehicle" || _obj isKindOf "Air" || _obj isKindOf "Ship")) exitWith { hint "Look at a vehicle."; };
if (alive _obj) exitWith { hint "Vehicle not destroyed."; };
if ((player distance _obj) > 30) exitWith { hint "Move within 30 meters of the wreck."; };

[_obj, player] remoteExecCall ["RT_fnc_startRecovery", 2];
