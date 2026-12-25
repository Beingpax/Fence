# Fence for iPhone and iPad

The iOS version of Fence. Same ideas as the Mac app, rebuilt on Apple's Screen Time tools,
which can do things a Mac app can't: cover any app, and stop apps being deleted or installed.

Needs iOS 26.5 or later. Everything stays on the phone: no account, no server. Maps and place
search come from Apple.

## How it works

1. You open something blocked. iOS covers it with Fence's shield: **Close**, or **I want to open it**.
2. "I want to open it" brings you to Fence: one breath, then "What brought you here?"
3. Five of the six answers lead straight to Close, with nothing to write.
4. "I need it" costs 20 words (the same word counts four times at most) and a 15-second wait, then opens that one app for 2 or 5 minutes. If
   iOS only says which category an app is in, the whole category opens, and Fence says so first.

A block has a list (apps, categories, sites), a schedule (always, set hours, a timer, or **at a
place**) and a lock (none, for a while, until a time, a 32-letter typing code, or **until I
leave**). While it's locked it can only get stricter.

### Places

A block can follow a place: on when you get there, off when you leave. iOS does the watching and
wakes Fence at each, so Fence doesn't track you or keep where you've been.

- It needs Location set to **Always**, with Precise Location on. "Where I am now" asks to see where
  you are; "Use this place" asks for Always. Say no and Fence tells you the block can't follow you.
- Fence listens to two of iOS's services, a circle around the place and a low-power word when you've
  gone some distance, in case one misses it.
- Circles are 100 m to 1 km. iOS can't tell an arrival at anything smaller, and can take a few
  minutes to notice one.
- With an "Until I leave" lock, turning Location off doesn't let you out: the block stays locked
  until Fence can see again. Fence only learns of it once it next runs, though.

## Protection

While any block is locked, iOS also holds whatever is switched on in **Protection**:

| Limit | On by default |
|---|---|
| No deleting apps, Fence included | Yes |
| No installing apps | Yes |
| No changing the clock | Yes |
| No in-app purchases | |

They let go by themselves when nothing is locked.

### What can still get past it

- **Settings.** iOS lets the owner of a phone turn off an app's Screen Time access. No app can
  prevent that. A Screen Time passcode kept by someone else helps close the gap.
- **Erasing the phone.**

## Limits set by iOS

- Whole sites only, never single pages, and 50 typed sites at once.
- Typed sites get Apple's "restricted" page, not Fence's shield, so there's no pause for them. Sites
  picked through Apple's picker do get the shield.
- 50 single apps at once. Whole categories have no limit.
- Both 50s are for all blocks together. When there's more, locked blocks come first and Today says so.
- Blocking a website leaves its app open, and iOS won't let Fence choose apps for you. Add both.
- Schedules shorter than 15 minutes aren't possible.
- No "Until restart" lock: iOS gives apps no approved way to notice a restart.

## Build and run

Open `FenceiOS.xcodeproj`, choose the **Fence** scheme and run.

- **Before TestFlight or the App Store**, Apple has to approve the
  [Family Controls entitlement](https://developer.apple.com/contact/request/family-controls-distribution)
  for the app and its three Screen Time extensions (`.shield`, `.shieldaction`, `.monitor`).
  Running on your own devices from Xcode doesn't need it.
- **The simulator** can show shields, stop apps being deleted and run the whole app, but doesn't
  list single apps in the picker, tell the shield which app it covers, filter Safari or watch
  circles around places (only the second location service works). Check those on a phone.

Tests: ⌘U. The unit tests cover schedules, locks, places and what iOS is asked to hold. The UI
tests walk Fence's own screens with files of their own (`Shared.isTrial`), so they never touch
your blocks or hold anything on the device. `AuditTests` runs
Apple's accessibility audit on every main screen.

Debug builds take launch arguments for looking at one screen: see `App/DebugLaunch.swift`.

## Where things are

```
Shared/               Blocks, schedules, locks, journal, and EnforcementPlan + Enforcer
App/                  The app: Today, Blocks, Place, Protection, Journal, Pause, Onboarding, Settings
ShieldConfiguration/  What covers a blocked app
ShieldAction/         What the shield's two buttons do
Monitor/              Wakes when a schedule, timer, lock or access ends, and applies the plan again
Widgets/              Home and Lock Screen widgets, and the Live Activity
Tools/                Redraws the shield's pictures of Lumi
```

`EnforcementPlan` works out what iOS should be holding from the saved blocks and the clock, and
nothing else. The app and the monitor both apply it, so they always agree. If the saved blocks
can't be read (just after a restart, say), what's held stays held.

Lumi, the breath, the pause's words and the landscapes come straight from the Mac app's files
(the "From the Mac app" group), so a change there reaches both.
