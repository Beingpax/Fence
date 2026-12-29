# Fence for iPhone and iPad

The iOS version of Fence. Same ideas as the Mac app, rebuilt on Apple's Screen Time tools,
which can do things a Mac app can't: cover any app, stop apps being deleted and hide the App Store.

Needs iOS 26.5 or later. Everything stays on the phone: no account, no server. Maps and place
search come from Apple.

## How it works

1. You open something blocked. iOS covers it with Fence's shield: **Close**, or **I want to open it**.
2. "I want to open it" brings you to Fence: one breath, then "What brought you here?"
3. Five of the six answers lead straight to Close, with nothing to write.
4. "I need it" costs 20 words (the same word counts four times at most) and a 15-second wait, then opens that one app for 2 or 5 minutes. If
   iOS only says which category an app is in, the whole category opens, and Fence says so first.

A block says **what** (apps, categories, sites) and **when**: always, a timer, or set hours and **a
place**, alone or together. Hours are drawn on a week: drag to add, drag to move, tap to set exact
times. With VoiceOver, Switch Control or very large text it's a list of days and times instead.

How strong it is isn't up to each block. That's one lock, in Protection.

Settings has two mascots to pick from, Lumi and the Sunflower. The shield shows the same one.

### Places

A block can follow a place: on when you get there, off when you leave. iOS does the watching and
wakes Fence at each, so Fence doesn't track you or keep where you've been.

- With set hours as well, you choose whether it's on when **both** are true or when **either** is.
- It needs Location set to **Always**, with Precise Location on. "Where I am now" asks to see where
  you are; "Use this place" asks for Always. Say no and the block can't be switched on.
- If Fence can't see where you are, it counts you as there: the block stays on (during its hours, if it
  needs both) and Today asks for Location. iOS doesn't tell a closed app that Location went off, so
  this starts when Fence next runs.
- Fence listens to two of iOS's services, a circle around the place and a low-power word when you've
  gone some distance, in case one misses it.
- Circles are 100 m to 1 km. iOS can't tell an arrival at anything smaller, and can take a few
  minutes to notice one.
- With "No way out until it ends", such a block stays locked until Fence can see again.

## Protection

One lock for every block. The Protection tab says whether it's locked and what it's set to; all its
settings are one screen behind that. While it's locked, no block that's on can be switched off, deleted or
made weaker, and neither can the lock.

**When it's locked**

| Choice | What it means |
|---|---|
| While a block is on | Each block is locked during its own hours, and free outside them. The default. |
| On a schedule | Hours of its own, drawn on the same week |
| When I lock it | Slide to lock, for an hour up to 30 days, or until a time |
| Always | Blocks waiting for their hours are held too |

**How you get out**

- **Type a long code**: 32 letters, new every time. From a block it switches off that block. From
  Protection it unlocks everything for 10 minutes, so it can be changed, then locks again by itself.
  Blocks stay on meanwhile.
- **No way out until it ends.** Whatever never ends (a block that's always on, or Always itself)
  still takes the code, so nothing can be locked for good.

Locks that were put on single blocks before there was one for all of them hold until they end
(`RetiredLock`).

While anything is locked, iOS also holds whatever is switched on here:

| Limit | On by default |
|---|---|
| No deleting apps, Fence included | Yes |
| No App Store: it's hidden | Yes |
| No installing apps, from anywhere | |
| No changing the clock | Yes |
| No in-app purchases | |

They let go by themselves when nothing is locked.

"No installing apps" very likely stops installs from Xcode and app updates too, so it starts off.

### What can still get past it

- **Settings.** iOS lets the owner of a phone turn off an app's Screen Time access. No app can
  prevent that, but since iOS 26.4 a Screen Time passcode can: Settings → Screen Time → Lock Screen
  Time Settings. It works best if someone else picks and keeps it. Fence can't set it or tell whether
  it's on. Some versions were reported to ask for Face ID instead under Settings → Apps.
- **Erasing the phone.**

## Limits set by iOS

- Whole sites only, never single pages, and 50 typed sites at once.
- Typed sites get Apple's "restricted" page, not Fence's shield, so there's no pause for them. Sites
  picked through Apple's picker do get the shield.
- 50 single apps at once. Whole categories have no limit.
- Both 50s are for all blocks together. When there's more, locked blocks come first and Today says so.
- Blocking a website doesn't reliably block its app, and iOS won't let Fence choose apps for you. Add both.
- A website can take related apps down with it: `m.facebook.com` was seen blocking Messenger, with Apple's
  "Restricted" page instead of Fence's shield. Other blockers report the same, and none has a fix.
- iOS 26 and later draw the shield's main button label white, whatever colour Fence asks for.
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

Tests: ⌘U. The unit tests cover schedules, the lock, the calendar, places and what iOS is asked to hold. The UI
tests walk Fence's own screens with files of their own (`Shared.isTrial`), so they never touch
your blocks or hold anything on the device. `AuditTests` runs
Apple's accessibility audit on every main screen.

Debug builds take launch arguments for looking at one screen: see `App/DebugLaunch.swift`.

## Where things are

```
Shared/               Blocks, schedules, the lock, journal, and EnforcementPlan + Enforcer
App/                  The app: Today, Blocks, Week, Place, Protection, Journal, Pause, Onboarding, Settings
ShieldConfiguration/  What covers a blocked app
ShieldAction/         What the shield's two buttons do
Monitor/              Wakes when a schedule, timer, lock or access ends, and applies the plan again
Widgets/              Home and Lock Screen widgets, and the Live Activity
Tools/                Redraws the shield's pictures of the mascots
```

`EnforcementPlan` works out what iOS should be holding from the saved blocks and the clock, and
nothing else. The app and the monitor both apply it, so they always agree. If the saved blocks
can't be read (just after a restart, say), what's held stays held.

The mascots, the breath, the padlock, the pause's words and the landscapes come straight from the Mac app's files
(the "From the Mac app" group), so a change there reaches both.
