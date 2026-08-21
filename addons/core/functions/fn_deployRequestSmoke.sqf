/* Consumes and deploys one smoke grenade on the requesting player's client. */
params [
  ["_wreck", objNull, [objNull]],
  ["_caller", objNull, [objNull]]
];

if (!hasInterface || {isNull _wreck} || {isNull _caller} || {!local _caller}) exitWith { false };

private _smokeMagazine = "";
private _smokeAmmo = "";
{
  private _ammo = getText (configFile >> "CfgMagazines" >> _x >> "ammo");
  if (
    _ammo isNotEqualTo "" &&
    {_ammo isKindOf ["SmokeShell", configFile >> "CfgAmmo"]}
  ) exitWith {
    _smokeMagazine = _x;
    _smokeAmmo = _ammo;
  };
} forEach magazines _caller;

if (_smokeMagazine isEqualTo "") exitWith {
  ["[RT] Recovery request accepted; caller had no smoke grenade to deploy."] call RT_fnc_debugLog;
  false
};

_caller removeMagazine _smokeMagazine;
private _smokePos = getPosATL _wreck;
_smokePos set [2, (_smokePos # 2) + 0.2];
private _smoke = createVehicle [_smokeAmmo, _smokePos, [], 0, "CAN_COLLIDE"];
if (isNull _smoke) exitWith {
  _caller addMagazine _smokeMagazine;
  diag_log format ["[RT] Request smoke %1 could not be deployed; magazine restored.", _smokeMagazine];
  false
};

_smoke setVelocity [0, 0, 0];
[format [
  "[RT] Caller deployed request smoke: magazine=%1, ammo=%2, wreck=%3.",
  _smokeMagazine,
  _smokeAmmo,
  _wreck
]] call RT_fnc_debugLog;
true
