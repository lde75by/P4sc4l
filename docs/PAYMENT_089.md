# v0.8.9 — separate multi-stack BuckMe payment

**Scope:** GTA VI offline story mode, build 1.0.2.1 (build ID 1794606036), ViceHook 0.38.1. No changes to alarm or dispatch behavior; the release ships the identical v0.8.8 alarm binary and 90–240 second configuration.

## Architecture

- `P4sc4lPayment.asi` is a standalone native script fiber, built separately from `P4sc4lAlarm.asi`. It subscribes only to payment events. The Lua module sends one request with a unique session token and fee.
- Checks build ID and expected instruction signatures before enabling the transaction ABI. No raw writes to inventory or money balances.
- Query the engine for the complete removal plan across checking stacks. Reject missing or incomplete plans; verify the total is precisely 10,000. Submit all removal rows in one engine transaction, abort before commit if an append fails.
- Require a valid engine receipt and exact total checking-balance reduction within six seconds. Native rejection before commit produces no assignment. An uncertain result locks further offers; no retry or fallback.
- The existing Core persists pending intent before payment and uses the same assignment lifecycle after verification. A crash or game save rollback cannot be made atomically consistent with an external Lua store.
- Payment is disabled during unsupported game states; phone overlay is permitted. Mission gating uses the existing mission event state (not proof of mission detection after loading directly into one).
- This release does not read actual bank balances into the phone UI; the displayed 10,000 is a fee, not a balance.

## Installation and test
1. Close game, back up save and mod store. Use a disposable free-roam save.
2. Replace the Lua script folder from the release. Keep the existing v0.8.8 alarm ASI or use the identical included binary. Install and enable the new Payment ASI next to ViceHook.dll **before launch**.
3. Check log for `P4sc4lPayment: multi-stack transaction ABI verified`. Open the app and request the assignment. Accept once. Observe the actual checking balance before and after.
4. Expected: exactly 10,000 deducted even with multiple stacks; the app initially says payment submitted and then starts preparation only on receipt confirmation. The native log includes before, after and receipt.
5. If refused or uncertain, send the complete ViceHook.log and before/after balance. Do not retry an uncertain payment, reload the Lua mod or delete its store to force a new assignment. The new implementation has not been tested against the live game here.
6. Retest the ordinary gameplay window only after verified payment; alarm/dispatch controls remain identical.

## Research and provenance
Inspired by the Car Slots mod's multi-stack engine transaction design (its `src/buckme.hpp`), independently implemented in this isolated adapter. ABI/layout research also uses [VISE transaction implementation](https://github.com/letilav0/vise/blob/55d46f99bba3b9fd47bdf99e0f54cf17b2fecd41/core/src/cash.cpp), MIT notice included with this module. No third-party mod binary or game files included. Exact game ABI and actual settlement remain experimental.
