# v0.8.5 — native alarm notices and phone reply research

Target: ViceHook 0.38.1, offline story mode, game build 1.0.2.1. No extra loader.

## Native phone findings

| Route | What the source establishes | Release decision |
| --- | --- | --- |
| ViceHook `vh.phone.contacts`, `threads`, `messages`, `message_state`, `reminders` | Read-only game stores. Initial discovery can scan memory. | No fabricated writable contact or message API; explicit on-demand probe only. |
| ViceHook `vh.phone.text` | Native incoming text card, optional mod-owned phone layer, `phone_card` acknowledgement. Card not inserted into native message history/save. | Implement matching-card entry and two mod-owned reply actions, no new app in card mode. |
| VISE `phone.contact_add` and phone-comms library | Public API has a readiness check; implementation reports contact support unavailable until controller/list integration is mapped. Library has script-local custom threads; native SMS and reply paths require a valid native contact ID. | Not a proven persistent native contact provider; no new dependency or unverified native calls. |
| VISE `_ADD_TEXT_MESSAGE` | Accepts existing game-defined message records, not arbitrary custom text/contact, with persistent consequences. | Do not reuse story contact IDs or mutate save record. |
| Kerosene UI experiments | Borrowed/crafted game UI objects and presentation, not proof of durable custom contact registration. | Not adopted. |

Sources (reverse-engineering, not official game API):

- [ViceHook phone API](https://projects.ethanaldrich.net/vicehook/wiki/lua-hud-and-phone.html) and [phone events](https://projects.ethanaldrich.net/vicehook/wiki/lua-timers-and-events.html).
- [VISE native Contacts status](https://github.com/letilav0/VISE/blob/main/docs/re-deep/phone-contacts-1.0.2.1.md), [phone UI](https://github.com/letilav0/VISE/blob/main/docs/ui/phone.md), [phone-comms library](https://github.com/letilav0/VISE/blob/main/scripts/lib/phone_comms.luau), [phone-comms notes](https://github.com/letilav0/VISE/blob/main/docs/ui/phone-comms.md), [experimental SMS research](https://github.com/letilav0/VISE/blob/main/docs/re-deep/phone-sms-notifs-1021.md), [predefined message native](https://github.com/letilav0/VISE/blob/main/core/include/vise/text_messages.hpp).
- [Kerosene phone research](https://kerosene.gg/research/handbook/phone/).

## Implemented

- Existing app: Text P4sc4l opens a quote, the exact requested wording and two reply choices. Accept exactly once; decline does not start a job or debit. Preview versus experimental real payment is displayed separately.
- Optional no-app mode: set `"phoneMode": "native-card"`, use ViceMenu > Lua mods > P4sc4l > Request dispatch quote, close menu, open the in-game phone while the incoming P4sc4l text card is visible. The card opens a mod-owned reply layer inside the phone. A/Enter = yes, go ahead; B/Back = hold on. have to rethink this. The specific card ID must be acknowledged, and input must be released first. Missed card expires without charging; request again. No persistent Contacts/WhatUp row, native outgoing text, or native Reminders entry. Ready message remains a native incoming card.
- Native report events are emitted from the script fiber for fresh player-actor or exact player-site matches, including when no job is armed. The status reports what the detour actually did: held or passed through. Fixed 16-slot queue and 15-second site/outcome deduplication prevent spam; game worker never executes Lua or performs a heap scan. Idle native player/site sampling at ~200 ms. No new alarm mutation or police change.
- `Bank alarm raised, but intercepted` or `Bank alarm raised` for known bank site `175C7655` (prior bank test in ViceHook.log); unknown sites use Robbery alarm. Configurable `bankAlarmSites` lists verified eight-digit hashes. No universal bank classification API established. Messages indicate a native report call, not proof of the physical siren, alternate alarm path, actual dispatch, or police arrival. A replay of a held report is not counted as a new report.
- Protocol v7: replace Lua and ASI together. The original C# prototype remains historical. Real debit still off by default.

## Live test

1. Install matching files with game closed; disposable story save.
2. With no hack, trigger a bank robbery and check for the ordinary message and log site. Then commission a job, wait 60–120 gameplay seconds and trigger a robbery, observing intercepted notification, countdown, stars, police arrival and audible siren independently.
3. For no-app mode, request a quote and decline from the incoming card; no job should start. Repeat and accept; confirm preparation, single payment, native ready card. Test missing the card, closing phone without choosing and duplicate presses.
4. Send ViceHook.log with actual behavior, especially any unknown site or card that does not open its layer. Mock tests do not establish native in-game card presentation, input timing, idle sampling performance or police delay.

No game was launched here. Persistent native contact/message creation remains blocked pending a verified writable provider. The new alarm notification route does not fix alternate engine alarm or police paths.
