---
name: test-arma-recovery-server
description: Run and assess Recovery Team precision-flight and complete wreck-recovery workflows on a local Arma 3 dedicated server. Use for repeatability tests, full recovery validation, RPT-based diagnosis, or requests to test without launching the game client.
---

# Test Recovery Team on a Dedicated Server

Use the repository's dedicated-server harness. It starts `arma3server_x64.exe` with `-autoInit -nosplash`, loads CBA, ACE, and the deployed Recovery Team PBO, creates ten destroyed MRAPs at distinct randomized land locations, and treats the server RPT as the authoritative result. At least two wrecks begin burning and at least two begin extinguished. Wrecks 1–5 are requested sequentially; wrecks 6–10 are queued in the same server frame to test FIFO handling. The rally-mode mission requires one persistent Huron to start parked, board its ready-room personnel, complete every target operation without landing, return to the rally marker, land, and reset for the next call. A visual Arma client is not required.

## Harness

- Single full workflow: `tests/run_full_recovery_test.ps1`
- Markerless off-map workflow: `tests/run_offmap_recovery_test.ps1`
- Sequential repeatability batch: `tests/run_full_recovery_batch.ps1`
- Mission fixture: `tests/FullRecoveryWorkflow.Stratis`
- Tanoa mission fixture: `tests/FullRecoveryWorkflow.Tanoa`
- Off-map fixture: `tests/OffMapRecoveryWorkflow.Stratis`
- Server configuration: `tests/full-recovery-server.cfg`
- Tanoa server configuration: `tests/full-recovery-tanoa-server.cfg`
- Run artifacts: `tests/results/<timestamp>`
- Batch summaries: `tests/results/batch-<timestamp>/summary.log`

The harness currently expects Arma 3 under `C:\Program Files (x86)\Steam\steamapps\common\Arma 3` and loads `!Workshop\@CBA_A3`, `!Workshop\@ace`, and `@RecoveryTeam` from that installation. Confirm these paths when moving to another machine.

## Run

From the repository root, run one validation with:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tests\run_full_recovery_test.ps1
```

Run a requested repeatability set sequentially; for five runs:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tests\run_full_recovery_batch.ps1 -Runs 5 -TimeoutSeconds 7800 -BasePort 2317
```

Validate markerless spawn, loaded off-map exit, and despawn with:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tests\run_offmap_recovery_test.ps1
```

Run the same ten-wreck rally lifecycle on Tanoa with:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File .\tests\run_full_recovery_test.ps1 -TestMode Tanoa -Port 2327
```

Stratis and Tanoa may run concurrently on this test machine. Keep their base
ports at least five UDP ports apart (the standard pair is 2317 and 2327). The
single-run harness passes a unique timestamped directory through Arma's
`-profiles` startup option, which keeps each instance's RPT and crash files
inside its own `tests/results/<timestamp>/profiles` tree. Do not manually read
an instance's RPT until that instance and its runner have ended.

The Stratis and Tanoa rally fixtures share the same island-independent test
script. Randomized candidates are selected from dry, vehicle-compatible sites
within a bounded radius of the rally marker, so long Tanoa flights remain
inside the operation timeouts while still exercising jungle and over-water
transits.

Launching the server and copying the loose mission into Arma's `MPMissions` directory may require approval. Request that approval immediately before execution. Never broadly terminate Arma processes: each single-run script must stop only the server PID it created.

## Acceptance

Count a run as passed only when all of these are true:

- The RPT contains `RT_E2E|RESULT|PASS|reason=TEN_WRECK_QUEUE_COMPLETED`.
- `script-errors.log` is empty.
- `FIRE_PROFILE_READY` reports at least two burning and at least two non-burning wrecks.
- Each of all ten recoveries observed the helicopter, precision positioning, team deployment, rigger arrival, team recovery, wreck securing, a loaded departure with the wreck physically following the helicopter, and completed cleanup.
- No recovery emitted `HELICOPTER_TOUCHED_DOWN` outside the rally-base zone; `touchdown=false` is required in every per-recovery result. A controlled landing at `RT_Helicopter_Rally_Marker` is required after each persistent-base mission.
- The first five sequential requests completed, the final five requests were queued together and activated in FIFO order, the queue drained, and no more than one recovery helicopter existed at a time.
- The helicopter remained engine-on and airborne during observed precision flight; movement produced only by forcing position or velocity is not a valid flight test.
- The harness requests the configured 30 m hover first. Accept a 7.25–12.9 m pre-deployment hover only when the completed RPT also contains the controller's measured `altitude-avoidance fallback engaged` event; this is the native forced-hover workaround for a Huron AI that remains on a higher avoidance shelf. It must occur at a canopy-clear insertion corridor and must not touch down.
- Wreck placement must not be canopy-restricted. Fast-rope insertion may occur at a separate canopy-clear corridor within 600 m, followed by overland engineer movement. Sling pickup may log `high avoidance shelf accepted`; this is valid because native sling hookup is not limited by fast-rope length, and the low-hover fallback must not be used over an obstructed wreck.
- Rally mode reports `BASE_ASSET_READY`, rejects non-RT occupants, reuses the same helicopter for all ten calls, and ends parked engine-off with its personnel back in the ready room.

For the markerless harness, require `RT_OFFMAP_E2E|RESULT|PASS|reason=OFFMAP_RECOVERY_COMPLETED`, an initial helicopter position beyond the playable map boundary, a loaded exit beyond that boundary, no target/transit touchdown, and deletion of the helicopter, personnel, and wreck outside the playable area.

Do not infer success from intermediate events. `WRECK_SECURED` can describe the wreck attached to the hidden sling proxy before the helicopter has actually completed hookup and departure. Use `LOADED_DEPARTURE_OBSERVED`, which additionally requires the airborne wreck to remain within 25 metres of the departing helicopter.

For a requested multi-run reliability result, report the exact pass count and failure reasons. If a code fix is made, rebuild, sign, and deploy the PBO, then restart the requested batch from run 1; interrupted or pre-fix attempts do not count toward the final set.

## Diagnose failures

The mission sets `RT_DEBUG_LOGGING = true` so the detailed `[RT]` phase/controller messages are available in test RPTs. Normal deployment defaults this setting off.

Read `workflow.log`, `result.txt`, `script-errors.log`, and the saved RPT for the failed timestamp. Correlate the last `[RT]` phase message with `RT_E2E|TELEMETRY` rather than diagnosing from the final label alone. Distinguish:

- a harness/server startup failure before mission initialization;
- an SQF error;
- an AI flight-state stall or timeout;
- a validation-only telemetry miss;
- a genuine recovery-state failure.

Preserve failed artifacts. Keep fixes within native helicopter simulation (`engineOn`, AI movement, `flyInHeight`, `limitSpeed`, waypoints, and bounded command refreshes); do not use `setVelocity` or positional dragging as the normal flight controller.
