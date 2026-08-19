/* Deletes operation assets without leaving vehicle crew or groups behind. */
params [
  ["_heli", objNull, [objNull]],
  ["_heliGroup", grpNull, [grpNull]],
  ["_teamGroup", grpNull, [grpNull]],
  ["_wreck", objNull, [objNull]],
  ["_dummy", objNull, [objNull]],
  ["_deleteWreck", false, [false]],
  ["_extras", [], [[]]]
];

if (!isNull _heli) then {
  _heli setSlingLoad objNull;
};

if (!isNull _wreck) then {
  if (!isNull _heli) then {
    _wreck enableCollisionWith _heli;
  };
  if (!isNull _dummy) then {
    _wreck enableCollisionWith _dummy;
  };
  detach _wreck;
  _wreck setVelocity [0, 0, 0];
  if (_deleteWreck) then {
    deleteVehicle _wreck;
  } else {
    _wreck setVariable ["BIS_fnc_GC_ignore", false, true];
  };
};

if (!isNull _dummy) then {
  detach _dummy;
  deleteVehicle _dummy;
};

{
  if (!isNull _x) then {
    detach _x;
    deleteVehicle _x;
  };
} forEach _extras;

private _teamUnits = [];
if (!isNull _teamGroup) then {
  _teamUnits = units _teamGroup;
  {
    if (!isNull _x) then {
      private _vehicle = vehicle _x;
      if (_vehicle isEqualTo _x) then {
        deleteVehicle _x;
      } else {
        _vehicle deleteVehicleCrew _x;
      };
    };
  } forEach _teamUnits;
};

if (!isNull _heli) then {
  {
    if !(_x in _teamUnits) then {
      _heli deleteVehicleCrew _x;
    };
  } forEach crew _heli;
};

if (!isNull _heli) then {
  deleteVehicle _heli;
};
uiSleep 0.01;
if (!isNull _heliGroup) then {
  deleteGroup _heliGroup;
};
if (!isNull _teamGroup) then {
  deleteGroup _teamGroup;
};

true
