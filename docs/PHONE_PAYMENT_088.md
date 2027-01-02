# v0.8.8 — conversations and payment

## Changes approved 2027-01-02
The user reported that the v0.8.7 alarm and police delay worked well, but nearly five minutes was too long. New assignments now randomly select 90–240 gameplay seconds. Preparation (60–120 seconds), one paid assignment, one shared window, five-game-hour cooldown, report matching, direct sightings, replay, spawn/incident ownership, cleanup and native protocol v8 are unchanged.

The prior implementation hard-coded a 120-second lower bound in three production files. The only approved engine modifications are the literal minimum in core.lua (including persistence validation), alarm_gate.hpp and alarm_hook.cpp. Do not copy the v0.8.6/0.8.7 ASI over this version. Old already-paid windows retain their original duration, including up to 300 seconds, to avoid invalidating them. The 300-second compatibility ceiling is not used by newly commissioned jobs with the shipped settings.

## Phone
- Default P4sc4l app opens a conversation list, with one contact initially. Enter opens a conversation; Request assignment sends the request and quote; select the yes/no reply. Back returns to the list, then closes the app. Older/Newer messages navigate the conversation history.
- Distinct dark UI with incoming/outgoing bubbles, timestamps and unread badge. Up to 80 messages per contact, persisted in a dedicated mod store key `p4sc4l_chat_v1`; existing ready inbox state is migrated once. No game Contacts or native chat database modifications. There is a registry and per-contact history; additional contacts can be registered as read-only threads, and their own gameplay services need separate implementation. The native phone card is still used for ready notification.
- Timestamp uses local HH:MM where exposed by the sandbox; otherwise session elapsed HH:MM. No game-native calls to obtain timestamps.
- No custom home title layer at all, so it cannot cover Settings or the native chat app. Home tile logo remains the optional archive texture; no new archive dependency. One reusable content layer, cached badge, deferred discovery, no focus-state polling when the mod app is unselected. First-use synchronous ViceHook discovery may still spike; actual game performance not measured.

## Actual BuckMe
The flat 10,000 fee now calls the existing experimental adapter by default. It requires both native service readiness flags, checks checking balance (at least fee + 1), requests exactly -10,000, and verifies the exact balance change and successful return. Refused/insufficient payments do not start a job. Uncertain results persist a pending intent and block retries; never fall back to simulated money automatically. ViceHook can refuse the debit when funds span multiple checking stacks or the game is on a mission; large balances may therefore be unsupported. Real payment has been mock-tested, not verified in the game. Do not reset store state to retry an ambiguous transaction without reconciling the balance.

## Freeze
The release guard compares the 13 original engine/test files and runtime wiring against locked checksums. For the three modified production files it reconstructs the exact allowed change from the v0.8.7 tag and rejects every other difference. The new main.lua contains only the phone/history wiring changes; mechanical callbacks, timing, event order and payment implementation remain intact. The approved setting changes are minimum 90, maximum 240 and real debit true; all other gameplay defaults stay unchanged. Native C++ tests add boundary assertions. Future CI reads the v0.8.8 tagged verifier and compares the lock with the published manifest. Branch protection must still be configured by the repository owner if mandatory enforcement is desired.

## Test in game
1. Close the game and back up the save and mod files. Replace **both** `scripts/p4sc4l` and `P4sc4lAlarm.asi` from the release. Do not test online. Keep the old store if you want to retain the previous paid assignment; use a fresh disposable save/assignment for the new delay range.
2. Open P4sc4l, open its conversation, request an assignment and confirm. Check the game checking balance and log for `P4sc4l payment: debit result=true; balance delta=10000`. If refused, share the log; no job should start. If uncertain, do not retry before reconciling.
3. Close the app and highlight Settings or the native chat. The custom P4sc4l bar must be absent. Reopen the conversation to confirm history and unread notification. If registration was not ready on first phone opening, reopen once.
4. After the ready message, test the usual free-roam in-game scenario. For a newly commissioned assignment the initial countdown should be within 01:30–04:00. Verify the same behavior as 0.8.7. No changes were made to dispatch mechanics beyond the approved bounds.
5. Check for the ViceHook >5 ms warning and send the complete ViceHook.log if it returns.
