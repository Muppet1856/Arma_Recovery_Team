/* Deletes operation assets without leaving vehicle crew or groups behind. */
params [
  ["_heli", objNull, [objNull]],
  ["_heliGroup", grpNull, [grpNull]],
  ["_teamGroup", grpNull, [grpNull]],
  ["_wreck", objNull, [objNull]],
  ["_dummy", objNull, [objNull]],
  ["_deleteWreck", false, [false]],
  ["_extras", [], [[]]],
  ["_repairWreck", objNull, [objNull]]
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

private _persistentAsset =
  !isNull _heli &&
  {_heli getVariable ["RT_isPersistentBaseAsset", false]};
private _persistentReturned = false;
if (_persistentAsset) then {
  // Keep a surviving rally aircraft recoverable after AI hover/landing scrapes.
  // Engineers service this persistent asset before it is judged mobile enough
  // to return; otherwise a minor rotor or wheel hit deletes the whole base.
  if (alive _heli) then {
    _heli setDamage 0;
    _heli setFuel 1;
    _heli setVehicleAmmo 1;
  };
  _persistentReturned =
    alive _heli &&
    {canMove _heli} &&
    {[_heli, _heliGroup, _teamGroup, _repairWreck] call RT_fnc_returnBaseAsset};
};
if (_persistentReturned) exitWith { true };

if (_persistentAsset) then {
  diag_log "[RT] Persistent rally asset could not return; removing the damaged asset.";
  _heli setVariable ["RT_isPersistentBaseAsset", false];
  {
    if (!isNull _x) then {
      deleteVehicle _x;
    };
  } forEach (
    +(_heli getVariable ["RT_readyRoomObjects", []]) +
    [_heli getVariable ["RT_baseHelipad", objNull]]
  );
  private _registeredAsset = missionNamespace getVariable ["RT_PERSISTENT_ASSET", []];
  if ((count _registeredAsset) >= 1 && {(_registeredAsset # 0) isEqualTo _heli}) then {
    missionNamespace setVariable ["RT_PERSISTENT_ASSET", []];
  };
};

private _teamUnits = if (!isNull _heli) then {
  +(_heli getVariable ["RT_recoveryTeam", []])
} else {
  []
};
if (_teamUnits isEqualTo [] && {!isNull _teamGroup}) then {
  _teamUnits = +(_teamGroup getVariable ["RT_recoveryTeam", units _teamGroup]);
};
private _teamGroups = [];
if (_teamUnits isNotEqualTo []) then {
  {
    if (!isNull _x) then {
      _teamGroups pushBackUnique (group _x);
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
{
  if (!isNull _x && {_x isNotEqualTo _heliGroup} && {_x isNotEqualTo _teamGroup}) then {
    deleteGroup _x;
  };
} forEach _teamGroups;

true
