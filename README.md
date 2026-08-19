# Recovery Team for Arma 3

Recovery Team turns destroyed land vehicles, aircraft, and ships into recoverable wrecks. Players can request a recovery team from an action on the wreck, an optional CBA keybind, or an Eden/Zeus module.

The server processes one FIFO recovery queue. Each operation:

1. Selects a helicopter and engineer team matching the requesting player's faction.
2. Flies from the configured recovery base to a safe landing zone.
3. Uses ACE Fastroping or Advanced Rappelling when available, otherwise lands safely.
4. Sends engineers to ground wrecks; water wrecks use aerial rigging with the team aboard.
5. Uses native sling loading with a controlled attach fallback.
6. Returns to base and either deletes or places the recovered wreck.

All flight and ground phases have timeouts. A destroyed or stuck helicopter fails only the current operation, makes the wreck requestable again, and allows the queue to continue.

## Mission setup

Load `@RecoveryTeam` on the server and every client. For the best result, create a marker named `mrk_recovery_base` at the helicopter spawn and return point. If the marker is absent, the server selects a temporary base 1.5–2 km from the first requested wreck.

Requests are available through:

- An action within 25 meters of a destroyed vehicle.
- The optional CBA keybind, unbound by default.
- `Call Recovery (Nearest Wreck)` under the Recovery Team Eden/Zeus module category.

ACE Fastroping, Advanced Rappelling, and CBA are optional. Without a fast-rope mod, the helicopter lands before deploying the team.

### Strict remote-execution whitelists

Missions using `CfgRemoteExec` function mode `1` must allow the three mod functions below:

```cpp
class CfgRemoteExec
{
  class Functions
  {
    mode = 1;
    jip = 1;
    class RT_fnc_startRecovery { allowedTargets = 2; jip = 0; };
    class RT_fnc_addWreckAction { allowedTargets = 0; jip = 1; };
    class RT_fnc_notify { allowedTargets = 1; jip = 0; };
  };
};
```

Client requests are validated on the server against the caller's network owner, target type, destroyed state, and 30-meter interaction range.

## Settings

When CBA is loaded, use `Options → Addon Options → Recovery Team`. CBA settings are authoritative.

Without CBA, edit `userconfig/RT/RT_settings.sqf`. Copy `userconfig` beside the Arma executable if your launcher or server does not preserve the `@RecoveryTeam` folder name.

Important settings include faction-specific classes, base marker, team size, wreck retention, flight altitudes, per-phase timeouts, sling fallback, and whether recovered wrecks are deleted at base.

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

## Version

Current source version: **1.9.0**. Keep `mod.cpp`, `addons/core/config.cpp`, and `addons/core/script_version.hpp` synchronized when releasing a new version.
