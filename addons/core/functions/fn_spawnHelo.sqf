/* Creates or dispatches a faction-consistent recovery aircraft and team. */
if (!isServer) exitWith { [] };
params [
  ["_wreck", objNull, [objNull]],
  ["_dispatch", true, [true]]
];

private _rallyMode = (markerType RT_BASE_MARKER) isNotEqualTo "";
missionNamespace setVariable ["RT_BASE_MODE", ["OFFMAP", "RALLY"] select _rallyMode, true];
if (!_rallyMode && {!_dispatch}) exitWith { [] };

private _existingAsset = missionNamespace getVariable ["RT_PERSISTENT_ASSET", []];
private _reuseHandled = false;
private _reuseResult = [];
if (_rallyMode && {(count _existingAsset) >= 5}) then {
  private _existingHeli = _existingAsset # 0;
  if (!isNull _existingHeli && {alive _existingHeli} && {canMove _existingHeli}) then {
    _reuseHandled = true;
    if (!_dispatch || {[_existingAsset] call RT_fnc_dispatchBaseAsset}) then {
      _reuseResult = _existingAsset;
    };
  } else {
    if (!isNull _existingHeli) then {
      _existingHeli setVariable ["RT_isPersistentBaseAsset", false];
    };
    private _oldExtras = if (isNull _existingHeli) then {[]} else {
      +(_existingHeli getVariable ["RT_readyRoomObjects", []]) +
      [_existingHeli getVariable ["RT_baseHelipad", objNull]]
    };
    [
      _existingHeli,
      _existingAsset # 1,
      _existingAsset # 2,
      objNull,
      objNull,
      false,
      _oldExtras
    ] call RT_fnc_cleanup;
    missionNamespace setVariable ["RT_PERSISTENT_ASSET", []];
  };
};
if (_reuseHandled) exitWith { _reuseResult };

private _effectiveSide = if (_rallyMode) then {RT_SIDE} else {
  if (RT_AUTO_FACTION && {!isNull _wreck}) then {
    _wreck getVariable ["RT_requestSide", RT_SIDE]
  } else {
    RT_SIDE
  }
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
private _baseDir = 0;
if (_rallyMode) then {
  _basePos = getMarkerPos RT_BASE_MARKER;
  _baseDir = markerDir RT_BASE_MARKER;
} else {
  private _targetX = _targetPos # 0;
  private _targetY = _targetPos # 1;
  private _edgeDistances = [
    _targetX,
    worldSize - _targetX,
    _targetY,
    worldSize - _targetY
  ];
  private _nearestEdge = _edgeDistances find (selectMin _edgeDistances);
  private _margin = 750;
  _basePos = switch (_nearestEdge) do {
    case 0: {[-_margin, _targetY, 0]};
    case 1: {[worldSize + _margin, _targetY, 0]};
    case 2: {[_targetX, -_margin, 0]};
    default {[_targetX, worldSize + _margin, 0]};
  };
  _baseDir = _basePos getDir _targetPos;
  [format [
    "[RT] Rally marker '%1' is absent; off-map spawn selected at %2 for target %3.",
    RT_BASE_MARKER,
    _basePos,
    _targetPos
  ]] call RT_fnc_debugLog;
};
_basePos set [2, 0];

private _placement = ["FLY", "NONE"] select _rallyMode;
private _heli = createVehicle [_heliType, _basePos, [], 0, _placement];
if (isNull _heli) exitWith {
  diag_log format ["[RT] Failed to create helicopter class %1.", _heliType];
  []
};

_heli setDir _baseDir;
if (_rallyMode) then {
  _heli setPosATL _basePos;
  _heli setVectorUp (surfaceNormal _basePos);
} else {
  // "FLY" supplies a safe airborne start with the rotor simulation already
  // established. Preserve that engine-selected height outside the terrain
  // boundary; lowering a newly spawned heavy helicopter here can make it lose
  // lift before its crew and flight model finish initializing.
  _heli flyInHeight RT_CRUISE_ALT;
};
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

private _crewAssignments = (fullCrew [_heli, "", false]) apply {
  [_x # 0, _x # 1, _x # 3]
};
private _crewUnits = _crewAssignments apply {_x # 0};
private _teamUnits = +(units _teamGroup);
{
  _x setVariable ["RT_isRecoveryCrew", true, true];
} forEach (_crewUnits + _teamUnits);

_heli setVariable ["RT_recoveryTeam", _teamUnits];
_teamGroup setVariable ["RT_recoveryTeam", _teamUnits];
_heli setVariable ["RT_crewAssignments", _crewAssignments];
_heli setVariable ["RT_basePosition", _basePos];
_heli setVariable ["RT_baseDirection", _baseDir];
_heli setVariable ["RT_isPersistentBaseAsset", _rallyMode, true];
_heli setVariable ["RT_baseReady", false, true];
_heli lock 3;
_heli addEventHandler ["GetIn", {
  params ["_vehicle", "_role", "_unit"];
  if (!(_unit getVariable ["RT_isRecoveryCrew", false])) then {
    [_unit, _vehicle] remoteExecCall ["RT_fnc_enforceVehicleAccess", owner _unit];
  };
}];

private _asset = [_heli, _heliGroup, _teamGroup, _basePos, _effectiveSide];
private _assetUsable = true;
private _persistentExtras = [];
if (_rallyMode) then {
  private _readyAnchor = if ((markerType RT_READY_ROOM_MARKER) isNotEqualTo "") then {
    getMarkerPos RT_READY_ROOM_MARKER
  } else {
    _basePos vectorAdd [
      30 * sin (_baseDir + 90),
      30 * cos (_baseDir + 90),
      0
    ]
  };
  private _readyDir = if ((markerType RT_READY_ROOM_MARKER) isNotEqualTo "") then {
    markerDir RT_READY_ROOM_MARKER
  } else {
    _baseDir
  };
  _readyAnchor set [2, 0];

  private _readyPositions = [];
  private _readyDirections = [];
  private _readyObjects = [];
  private _personnel = _crewUnits + _teamUnits;
  {
    private _column = _forEachIndex mod 4;
    private _row = floor (_forEachIndex / 4);
    private _rightOffset = (_column - 1.5) * 2;
    private _backOffset = _row * 2;
    private _readyPos = _readyAnchor vectorAdd [
      (_rightOffset * sin (_readyDir + 90)) - (_backOffset * sin _readyDir),
      (_rightOffset * cos (_readyDir + 90)) - (_backOffset * cos _readyDir),
      0
    ];
    _readyPos set [2, 0];
    _readyPositions pushBack _readyPos;
    _readyDirections pushBack _readyDir;

    private _chair = createVehicle ["Land_CampingChair_V2_F", _readyPos, [], 0, "CAN_COLLIDE"];
    if (!isNull _chair) then {
      _chair setDir _readyDir;
      _chair allowDamage false;
      _readyObjects pushBack _chair;
    };
  } forEach _personnel;

  private _basePad = createVehicle ["Land_HelipadEmpty_F", _basePos, [], 0, "CAN_COLLIDE"];
  _heli setVariable ["RT_readyPositions", _readyPositions];
  _heli setVariable ["RT_readyDirections", _readyDirections];
  _heli setVariable ["RT_readyRoomObjects", _readyObjects];
  _heli setVariable ["RT_baseHelipad", _basePad];
  missionNamespace setVariable ["RT_PERSISTENT_ASSET", _asset];
  _persistentExtras = _readyObjects + [_basePad];

  uiSleep 0.25;
  _assetUsable = [_heli, _heliGroup, _teamGroup] call RT_fnc_returnBaseAsset;
  if (_assetUsable && {_dispatch}) then {
    _assetUsable = [_asset] call RT_fnc_dispatchBaseAsset;
  };
} else {
  {
    _x assignAsCargo _heli;
    _x moveInCargo _heli;
  } forEach _teamUnits;
  _heli engineOn true;
  _heli flyInHeight RT_CRUISE_ALT;
};

if (!_assetUsable) exitWith {
  diag_log "[RT] Persistent rally asset could not enter or leave its ready state.";
  _heli setVariable ["RT_isPersistentBaseAsset", false];
  [_heli, _heliGroup, _teamGroup, objNull, objNull, false, _persistentExtras] call RT_fnc_cleanup;
  missionNamespace setVariable ["RT_PERSISTENT_ASSET", []];
  []
};

[format [
  "[RT] %1 recovery asset %2 at %3 for target %4; side=%5.",
  ["Spawned off-map", "Prepared persistent"] select _rallyMode,
  _heliType,
  getPosATL _heli,
  _targetPos,
  _effectiveSide
]] call RT_fnc_debugLog;

_asset
