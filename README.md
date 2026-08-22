# Recovery Team for Arma 3

Recovery Team turns destroyed land vehicles, aircraft, and ships into recoverable wrecks. Players can request a recovery team from an action on the wreck, an optional CBA keybind, or an Eden/Zeus module.

If the caller is carrying any smoke grenade, an accepted request consumes one and deploys its configured smoke type at the wreck as an immediate extraction marker. The wreck remains burning during transit; once the recovery aircraft completes its target-area approach, it suppresses the ACE fire source and removes local destruction emitters before exposing the recovery team.

The server processes one FIFO recovery queue. Each operation:

1. Dispatches the persistent rally-base aircraft, or spawns a faction-matched aircraft beyond the nearest map edge when no rally marker exists.
2. Flies to a precision hover near the wreck.
3. Uses ACE Fastroping or Advanced Rappelling to deploy the team without landing.
4. Sends one engineer to rig the wreck while the rest of the squad forms a defensive perimeter.
5. Holds the hover while the squad rigs the wreck, raises the team back aboard on ACE ropes, and then uses a native sling-load pickup without touching down.
6. Returns to the rally base, lands, and restores its crew to ready status; or exits beyond the playable map with the wreck and despawns in markerless mode.

All flight and ground phases have timeouts. A destroyed or stuck helicopter fails only the current operation, makes the wreck requestable again, and allows the queue to continue.

## Mission setup

Load `@RecoveryTeam` on the server and every client. The addon adds a `Recovery Team` marker category to Eden with `Recovery Team: Helicopter Rally` and `Recovery Team: Ready Room` marker types.

For a persistent base, place the helicopter-rally marker and set its variable name exactly to `RT_Helicopter_Rally_Marker`. Its position and rotation define the parked helicopter's position and take-off/RTB heading. At server start, one Huron is created on the ground with its engine off. Its AI flight crew and engineers wait outside the aircraft, board when the FIFO queue dispatches them, return after each recovery, land at the marker, and resume their ready state. The aircraft is locked against player use and ejects any unit not created as part of the Recovery Team.

Optionally place the ready-room marker with variable name `RT_Ready_Room_Marker`. Personnel wait there on generated chairs. If it is absent, the addon creates the ready area beside the helicopter-rally marker.

If `RT_Helicopter_Rally_Marker` is absent, no idle aircraft or personnel are created. Each recovery aircraft spawns 750 metres beyond the nearest map edge, flies the mission, carries the wreck back beyond the playable area, and despawns there. Markerless mode always uses the mission-respawn outcome because there is no repair bay.

Requests are available through:

- An action within 25 meters of a destroyed vehicle.
- The optional CBA keybind, unbound by default.
- `Call Recovery (Nearest Wreck)` under the Recovery Team Eden/Zeus module category.

ACE Fastroping or Advanced Rappelling is required for the default hover-only workflow; CBA is optional. Fast-rope insertion separates the high approach from a native recovery-hover capture. Wrecks may be anywhere, including below jungle canopy: the addon searches a distance-ordered local lattice up to 600 m for the nearest canopy-clear rotor-and-rope corridor, deploys there, and sends the engineers overland to the wreck. The corridor includes both the Huron's rotor footprint and the controller's measured terminal offset. The controller steers the AI pilot with movement, altitude, and speed commands, then holds the telemetry-confirmed hover point inside a measured terminal box. It never freezes or translates the helicopter with forced position or velocity changes, so the engine, rotors, and flight model remain active. The requested recovery hover is configurable from 24–32 m and defaults to 30 m. ACE AI deployment uses 34.5 m ropes by default, and team ascent explicitly uses 36 m ropes. On airframes or terrain where Arma's rotary-wing avoidance refuses the requested shelf, the controller detects the stable high-altitude refusal and logs a fallback to a forced 9.9 m native hover; this remains airborne and is used only at the selected canopy-clear insertion corridor. Sling hookup over the wreck never uses that low fallback: native `setSlingLoad` does not require rope reach, so the controller may accept Arma's stable high avoidance shelf above foliage or obstructions. Measured height and vertical speed trigger a temporary native descent-arrest command before the hover is accepted. If rope insertion or recovery cannot complete, the call fails and cleans up instead of landing. The legacy `RT_ALLOW_LANDING_FALLBACK` option can explicitly restore landing fallback when required by another mission.

### Strict remote-execution whitelists

Missions using `CfgRemoteExec` function mode `1` must allow the mod functions below:

```cpp
class CfgRemoteExec
{
  class Functions
  {
    mode = 1;
    jip = 1;
    class RT_fnc_startRecovery { allowedTargets = 2; jip = 0; };
    class RT_fnc_addWreckAction { allowedTargets = 0; jip = 1; };
    class RT_fnc_deployRequestSmoke { allowedTargets = 1; jip = 0; };
    class RT_fnc_extinguishWreckVisuals { allowedTargets = 0; jip = 0; };
    class RT_fnc_enforceVehicleAccess { allowedTargets = 0; jip = 0; };
    class RT_fnc_notify { allowedTargets = 1; jip = 0; };
  };
};
```

Client requests are validated on the server against the caller's network owner, target type, destroyed state, and 30-meter interaction range.

## Settings

When CBA is loaded, use `Options → Addon Options → Recovery Team`. CBA settings are authoritative.

Without CBA, edit `userconfig/RT/RT_settings.sqf`. Copy `userconfig` beside the Arma executable if your launcher or server does not preserve the `@RecoveryTeam` folder name.

Important settings include faction-specific classes, rally and ready-room marker names, team size, wreck retention, flight altitudes, per-phase timeouts, sling fallback, the default-off target-area landing fallback, and the `Outcome → Recovery Outcome` selector for mission-respawn or automatic repair-bay mode. `Diagnostics → Enable Debug Logging` writes detailed recovery phase and flight-controller telemetry to the server RPT; it defaults off and should normally stay off outside test sessions. Critical failures remain logged when it is disabled.

## Building

The only addon source is `addons/core`. Do not edit generated files under `@RecoveryTeam`.

### HEMTT

Use a current HEMTT release:

```text
hemtt build
hemtt release
```

`hemtt build` writes a test mod to `.hemttout/build`. `hemtt release` creates signed, installable archives in `releases`, including the PBO, `.bisign`, `.bikey`, metadata, and userconfig.

### Arma 3 Tools

On Windows, run `make_pbo.bat`. On Linux with Wine, run `make_pbo.sh` and override `WINE_BIN` or `TOOLS_DIR` if necessary. Both scripts build the canonical `addons/core` source, stage `@RecoveryTeam`, and sign with `keys/RecoveryTeam.biprivatekey`.

If no manual-build key exists, the scripts ask `DSCreateKey` to create one. Keep every `.biprivatekey` private; distribute only the matching `.bikey`.

### Precision-flight regression test

On a Windows Arma installation, run `tools/run_precision_flight_test.ps1`. It builds and deploys the mod, launches a deterministic Stratis dedicated-server test with CBA and ACE, and stores the RPT, telemetry, and verdict under `tests/results`. Use `-BaseGameOnly` to exercise the mission's reference controller without loading the mod.

## Version

Current source version: **1.10.0**. Keep `mod.cpp`, `addons/core/config.cpp`, and `addons/core/script_version.hpp` synchronized when releasing a new version.
