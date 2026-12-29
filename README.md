# HomeWay

A free, open-source iPhone and Apple Watch app idea to help people with dementia
get home, and to help family and police find them if something goes wrong.

> **Status: early prototype (v0).** This is not a safety product yet. It has not
> been tested with real users, and it must never replace supervision. If someone
> is missing, call your local emergency number (911 in Canada) first.

## What the app does (goal)

- The caregiver sets up a home location, safe zones and a **support level**
  (A early, B middle, C advanced) on the iPhone.
- The watch tracks location and decides, using time of day and distance from
  home, when to prompt the wearer automatically
  ("It's getting late. Let's walk home together.").
- It can speak walking directions home, one short step at a time.
- It tells the caregiver when the wearer goes outside the safe zone.
- Later: voice commands, Missing mode, and a secure live-location link for police.

The full product spec is in `docs/` once you add it (export it from Claude Docs).

## What is in this repo

| Path | What it is |
|---|---|
| `Packages/HomewayCore` | Shared Swift package: models, the alert engine (distance, late, stopped, low battery, no response), prompt wording by support level, natural phrasing. No UI or location code, with unit tests. |
| `HomeWay/` | iPhone app: caregiver setup (profile, home, zones, support level, "late" time), sends the profile to the watch, shows alerts as notifications. |
| `HomeWayWatch/` | Watch app: location stream, automatic spoken prompts, walking directions home, "Take me home", "I'm fine", "Help", Level C one-message screen. |
| `project.yml` | XcodeGen spec that generates the Xcode project. |

## Build it

You need a Mac with a recent Xcode (iOS 17 and watchOS 10 or later).

### Option A: generate the project (quickest)

```bash
brew install xcodegen
xcodegen generate
open HomeWay.xcodeproj
```

In Xcode: select the **HomeWay** and **HomeWayWatch** targets, set your Team under
Signing & Capabilities, and change `com.example` in `project.yml` (and regenerate)
or in the Bundle Identifier fields to your own prefix. The watch bundle ID must be
the phone's bundle ID plus `.watchkitapp`.

### Option B: create the project by hand

1. Xcode > File > New > Project > **iOS > App** (SwiftUI), name it HomeWay.
2. File > New > Target > **watchOS > App** (name HomeWayWatch, "Watch App for Existing iOS App").
3. Delete the template Swift files, then drag in `HomeWay/*.swift` and `HomeWayWatch/*.swift` to the matching targets.
4. File > Add Package Dependencies > Add Local > `Packages/HomewayCore`, and add the library to both targets.
5. Add `NSLocationWhenInUseUsageDescription` to both targets' Info, and `WKBackgroundModes` = `location` on the watch.

### Run the unit tests

```bash
cd Packages/HomewayCore
swift test
```

## Try it in the simulator

1. Run the iPhone app, fill in the setup, tap "Use my current location as home" and save.
2. Run the watch app. In the simulator choose Features > Location > Custom Location, then move to a point a few hundred metres from home, or use "City Run".
3. Watch the status, the spoken prompt and the guidance. Speech in the simulator is a poor stand-in for a real watch.

## Not working yet, or unverified

This code was written without being compiled, so expect to fix some build errors on the first run.

- **Background tracking on the watch** (`LocationService`): needs a full-day test on a real cellular watch. Fallback: an `HKWorkoutSession`.
- **Speaking with the wrist down / screen off** (`Speaker`): needs testing on a real watch, with Do Not Disturb and silent mode on.
- **Caregiver alerts when the phone is out of range**: v0 relays through the phone over WatchConnectivity. Real alerts need a backend (CloudKit plus push) and Critical Alerts, which needs an Apple entitlement request.
- **Voice commands**: not built yet. Check which speech input options watchOS allows (Siri and App Intents, dictation, short recordings).
- Not built yet: Missing mode, police link and information pack, learned routes, family voice clips, daylight (`isDark` is a TODO), re-routing after a wrong turn, safer-route preferences.
- Directions use Apple's instruction text as it is. Simplifying them for people with dementia is a next step.

## Privacy and safety

- Do not commit real home addresses, coordinates, names or phone numbers.
- Location of a vulnerable person is very sensitive. Any real release needs a privacy policy, consent flow and review under PIPEDA (Canada) and other applicable law.
- Describe the app as an aid, never as something that prevents wandering.

## Contributing

Feedback is very welcome from caregivers, clinicians, occupational therapists, police and developers. Open an issue.

## License

MIT, see `LICENSE`. Replace `[Your name]` first.
