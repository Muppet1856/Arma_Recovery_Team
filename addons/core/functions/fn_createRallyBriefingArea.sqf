/*
  Creates the persistent briefing post and returns the personnel ready slots.
  Local offsets use X as right and Y as forward from the ready-room heading.
*/
if (!isServer) exitWith { [[], [], []] };
params [
  ["_anchor", [0, 0, 0], [[]], 3],
  ["_direction", 0, [0]],
  ["_personnelCount", 1, [0]],
  ["_side", west]
];

_anchor = +_anchor;
_anchor set [2, 0];
_personnelCount = (round _personnelCount) max 1;

private _objects = [];
private _worldPosition = {
  params ["_offset", ["_height", 0]];
  _anchor vectorAdd [
    ((_offset # 0) * sin (_direction + 90)) + ((_offset # 1) * sin _direction),
    ((_offset # 0) * cos (_direction + 90)) + ((_offset # 1) * cos _direction),
    _height
  ]
};
private _spawnProp = {
  params ["_class", "_offset", ["_directionOffset", 0], ["_height", 0]];
  if (!isClass (configFile >> "CfgVehicles" >> _class)) exitWith {
    diag_log format ["[RT] Briefing-area prop class is unavailable: %1.", _class];
    objNull
  };

  private _position = [_offset, _height] call _worldPosition;
  private _object = createVehicle [_class, _position, [], 0, "CAN_COLLIDE"];
  if (!isNull _object) then {
    _object setDir (_direction + _directionOffset);
    _object setPosATL _position;
    _object allowDamage false;
    _objects pushBack _object;
  };
  _object
};

private _shelterClass = switch (_side) do {
  case east: {"CamoNet_OPFOR_F"};
  case resistance: {"CamoNet_INDP_F"};
  default {"CamoNet_BLUFOR_F"};
};
[_shelterClass, [0, 0], 0] call _spawnProp;

private _largestSide = ceil (_personnelCount / 2);
private _tableCount = ceil (_largestSide / 2);
private _tables = [];
for "_index" from 0 to (_tableCount - 1) do {
  private _tableX = (_index - ((_tableCount - 1) / 2)) * 1.9;
  private _table = ["Land_CampingTable_F", [_tableX, 0], 0] call _spawnProp;
  if (!isNull _table) then {
    _tables pushBack _table;
  };
};

private _mapClass = switch (toLower worldName) do {
  case "altis": {"MapBoard_altis_F"};
  case "stratis": {"MapBoard_stratis_F"};
  default {"Land_MapBoard_F"};
};
private _mapX = -((((_tableCount - 1) * 1.9) / 2) + 1.9);
[_mapClass, [_mapX, 0], 270] call _spawnProp;

if (_tables isNotEqualTo []) then {
  private _radioTable = _tables # ((count _tables) - 1);
  private _radio = ["Land_SatellitePhone_F", [0, 0], 0] call _spawnProp;
  if (!isNull _radio) then {
    private _tableBounds = boundingBoxReal _radioTable;
    private _radioBounds = boundingBoxReal _radio;
    private _tableTop = (_tableBounds # 1) # 2;
    private _radioBottom = (_radioBounds # 0) # 2;
    _radio attachTo [_radioTable, [0.35, 0, _tableTop - _radioBottom + 0.01]];
    _radio setDir 180;
  };
};

private _readyPositions = [];
private _readyDirections = [];
private _readyChairs = [];
private _rearCount = ceil (_personnelCount / 2);
private _frontCount = _personnelCount - _rearCount;
for "_index" from 0 to (_personnelCount - 1) do {
  private _rearSide = _index < _rearCount;
  private _sideCount = [_frontCount, _rearCount] select _rearSide;
  private _seatIndex = [_index - _rearCount, _index] select _rearSide;
  private _seatX = (_seatIndex - ((_sideCount - 1) / 2)) * 1.45;
  private _seatY = [1.6, -1.6] select _rearSide;
  private _seatDirectionOffset = [180, 0] select _rearSide;
  private _readyPosition = [[_seatX, _seatY]] call _worldPosition;
  private _readyDirection = _direction + _seatDirectionOffset;

  _readyPositions pushBack _readyPosition;
  _readyDirections pushBack _readyDirection;
  private _chair = [
    "Land_CampingChair_V2_F",
    [_seatX, _seatY],
    _seatDirectionOffset + 180
  ] call _spawnProp;
  _readyChairs pushBack _chair;
};

[format [
  "[RT] Rally briefing area created at %1: personnel seats=%2, props=%3.",
  _anchor,
  count _readyPositions,
  count _objects
]] call RT_fnc_debugLog;

[_readyPositions, _readyDirections, _objects, _readyChairs]
