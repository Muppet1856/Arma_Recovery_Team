/* Creates a faction-consistent helicopter, crew, and engineer team. */
if (!isServer) exitWith { [] };
params [["_wreck", objNull, [objNull]]];

private _effectiveSide = RT_SIDE;
if (RT_AUTO_FACTION && {!isNull _wreck}) then {
  _effectiveSide = _wreck getVariable ["RT_requestSide", RT_SIDE];
};

private _heliType = RT_HELI_CLASS;
private _unitClass = RT_TEAM_CLASS;
if (RT_AUTO_FACTION) then {
  switch (_effectiveSide) do {
    case east: {
      _heliType = RT_HELI_CLASS_EAST;
      _unitClass = RT_TEAM_CLASS_EAST;
    };
    case resistance: {
      _heliType = RT_HELI_CLASS_RESIST;
      _unitClass = RT_TEAM_CLASS_RESIST;
    };
    case civilian: {
      _heliType = RT_HELI_CLASS_CIV;
      _unitClass = RT_TEAM_CLASS_CIV;
    };
    default {
      _effectiveSide = west;
      _heliType = RT_HELI_CLASS_WEST;
      _unitClass = RT_TEAM_CLASS_WEST;
    };
  };
};

if (!isClass (configFile >> "CfgVehicles" >> _heliType)) exitWith {
  diag_log format ["[RT] Invalid helicopter class: %1.", _heliType];
  []
};
if (!isClass (configFile >> "CfgVehicles" >> _unitClass)) exitWith {
  diag_log format ["[RT] Invalid engineer class: %1.", _unitClass];
  []
};

private _targetPos = if (isNull _wreck) then {
  [worldSize / 2, worldSize / 2, 0]
} else {
  getPosATL _wreck
};

private _basePos = [0, 0, 0];
if ((getMarkerColor RT_BASE_MARKER) isNotEqualTo "") then {
  _basePos = getMarkerPos RT_BASE_MARKER;
} else {
  private _direction = random 360;
  private _distance = 1500 + random 500;
  _basePos = _targetPos vectorAdd [
    (sin _direction) * _distance,
    (cos _direction) * _distance,
    0
  ];
  _basePos set [0, ((_basePos # 0) max 100) min (worldSize - 100)];
  _basePos set [1, ((_basePos # 1) max 100) min (worldSize - 100)];
  diag_log format ["[RT] Base marker '%1' not found; using temporary base at %2.", RT_BASE_MARKER, _basePos];
};
_basePos set [2, 0];

private _heli = createVehicle [_heliType, _basePos, [], 0, "FLY"];
if (isNull _heli) exitWith {
  diag_log format ["[RT] Failed to create helicopter class %1.", _heliType];
  []
};

_heli setDir (random 360);
_heli setPosATL (_basePos vectorAdd [0, 0, 20]);
_heli allowCrewInImmobile true;
createVehicleCrew _heli;

private _commander = effectiveCommander _heli;
if (isNull _commander) exitWith {
  diag_log format ["[RT] Helicopter %1 has no usable crew.", _heliType];
  deleteVehicle _heli;
  []
};

private _heliGroup = group _commander;
_heliGroup setBehaviour "CARELESS";
_heliGroup setCombatMode "BLUE";
_heliGroup setSpeedMode "FULL";

private _cargoSeats = count (fullCrew [_heli, "cargo", true]);
if (_cargoSeats < 1) exitWith {
  diag_log format ["[RT] Helicopter %1 has no cargo seats for the recovery team.", _heliType];
  deleteVehicleCrew _heli;
  deleteVehicle _heli;
  deleteGroup _heliGroup;
  []
};

private _teamGroup = createGroup [_effectiveSide, true];
private _teamCount = (((round RT_TEAM_SIZE) max 1) min 8) min _cargoSeats;
for "_index" from 1 to _teamCount do {
  private _unit = _teamGroup createUnit [_unitClass, _basePos, [], 0, "NONE"];
  if (!isNull _unit) then {
    _unit setSkill 0.6;
    _unit assignAsCargo _heli;
    _unit moveInCargo _heli;
  };
};

if ((units _teamGroup) isEqualTo []) exitWith {
  diag_log format ["[RT] Failed to create recovery team class %1.", _unitClass];
  deleteVehicleCrew _heli;
  deleteVehicle _heli;
  deleteGroup _heliGroup;
  deleteGroup _teamGroup;
  []
};

_heli flyInHeight RT_CRUISE_ALT;
diag_log format [
  "[RT] Spawned %1 at %2 for wreck at %3; base=%4, side=%5.",
  _heliType,
  getPosATL _heli,
  _targetPos,
  _basePos,
  _effectiveSide
];
[_heli, _heliGroup, _teamGroup, _basePos, _effectiveSide]
