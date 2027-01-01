# v0.8.3 alarm integration research

Target: GTA VI offline build 1.0.2.1 / ViceHook 0.38.1. No external ASI dependency.
Sources: [Bank Heist Mod by SIEMIPIER](https://github.com/SIEMIPIER/Bank-Heist-Mod), [ViceHook build-specific base NativeDB](https://github.com/0x000NULL/vicehook/blob/v0.38.1/data/natives-1794606036.json), [inferred native names](https://github.com/0x000NULL/vicehook/blob/v0.38.1/data/native-names.json), [ViceHook debit release](https://github.com/0x000NULL/vicehook/releases/tag/v0.38.0), [phone rendering improvements](https://github.com/0x000NULL/vicehook/releases/tag/v0.39.0).

Analysis: the other mod targets the same robbery alarm native, scopes its guard by player proximity, separately observes site state and ped reaction, and applies a wanted-level/incident clearing workaround. P4sc4l intentionally retains normal wanted levels and existing incidents, and uses exact game-native site identity instead of a broad proximity guard. No code or assets from the other mod were copied. The native database contains inferred signatures; in-game validation remains necessary.

Test the actual audible bank alarm and the logged boolean separately. Compare the observed/held/site-matched counters, witness state, sighting and incident release. If an alarm sounds while the getter reports active despite held calls, the two additional read-only observers can help distinguish an alternate game-native path; they never suppress it. No universal emergency report interception has been established.
