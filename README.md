# Vantage

[![Build](https://github.com/pmaxhogan/vantage/actions/workflows/build.yml/badge.svg)](https://github.com/pmaxhogan/vantage/actions/workflows/build.yml)
[![Latest release](https://img.shields.io/github/v/release/pmaxhogan/vantage?label=release)](https://github.com/pmaxhogan/vantage/releases/latest)

Vantage builds patched YouTube, YouTube Music, and Twitter/X APKs, signs them with
a stable key, and publishes them as GitHub Releases. [Obtainium](https://github.com/ImranR98/Obtainium)
installs them and keeps them updated. The YouTube variants need
[MicroG-RE](https://github.com/MorpheApp/MicroG-RE) on the phone, an unrooted
replacement for Google Play Services, and the bundled config installs it for you.
It also builds Claude clones - renamed, recolored copies of the Claude Android
app for several accounts signed in at once (see [Claude clones](#claude-clones)).
And it builds Postbox, a locked-down Instagram for talking to friends without the
feed (see [Postbox](#postbox-instagram)).

## Install

Each release ships an `obtainium-config.json` that sets up nine apps in one
import: MicroG-RE, the four Vantage apps (Vantage, Vantage Alt, Vantage Music,
Vantage X), Postbox, and the three Claude clones (Claude 2, Claude 3, Claude 4),
each already configured with the right APK filter and update settings.

1. Install [Obtainium](https://github.com/ImranR98/Obtainium/releases).
2. Download `obtainium-config.json` from the
   [latest release](https://github.com/pmaxhogan/vantage/releases/latest).
3. In Obtainium, open the menu, choose Import/Export, then Import from file, and
   pick it. All nine apps appear.
4. Install MicroG-RE first, since the YouTube-family Vantage apps need it at
   runtime. Then install whichever Vantage apps you want. Vantage X needs no
   MicroG-RE, but it does replace a stock X install (see below). Postbox needs
   no MicroG-RE and installs next to stock Instagram; it has one manual step
   after install so Instagram links open in it (see [Postbox](#postbox-instagram)).
   The Claude clones need no MicroG-RE either, and the first install of each is
   manual (see [Claude clones](#claude-clones)).

Obtainium auto-updates all nine as new releases land. The Vantage apps track the
release date and MicroG-RE tracks its version. The settings you'd otherwise have
to toggle by hand are baked into the patches, so a fresh install already hides
Shorts, comments, and community posts, opens on Subscriptions, and has DeArrow
thumbnails and titles and copy-URL buttons. SponsorBlock, Return YouTube Dislike, and ad
hiding are on as RVX defaults.

Vantage M is left out of the config on purpose. It's the extra Morphe variant;
install it by hand from the release assets if you want it.

Vantage X is in the config, but it builds on its own cadence and publishes its own
`x-v...` release rather than riding the YouTube one - so the newest release in the
repo often carries no X APK. Obtainium's fallback-to-older-releases handles that
and finds the last X build; see [Vantage X](#vantage-x-twitterx) below. Postbox
works the same way with its own `postbox-v...` releases.

## The four YouTube-family variants

| Variant | App | Package | Label | Patch source |
|---|---|---|---|---|
| Vantage | YouTube | `app.vantage.youtube` | Vantage | anddea fork (Reseam bundle), 24-patch curated set |
| Vantage Alt | YouTube | `app.vantage.youtube.alt` | Vantage Alt | anddea fork, same 24-patch set as Vantage |
| Vantage Music | YouTube Music | `app.vantage.youtube.music` | Vantage Music | anddea fork, recommended set, plus the fork's own `Keep playback on activity destroy`, `Play videos Music marks unavailable`, `Seek buttons for long tracks` and `Stream past cut-off downloads` |
| Vantage M | YouTube | `app.vantage.youtube.morphe` | Vantage M | Morphe official, default set |

Vantage Alt is the same build as Vantage, identical patch set and options, with a
different name, package, settings label, and icon (amber instead of cyan). The
separate package lets you run two copies of patched YouTube side by side, for
example with two accounts. Its config is `config/reseam/youtube-alt.json`.

The three anddea variants are patched with the [Reseam](https://reseam.app) CLI
from the fork's signed `.reseam` bundle (anddea moved off Morphe in 5.0.0); Vantage
M still goes through morphe-cli. Each one has a selection file,
`config/reseam/<variant>.json`: a `preset` (`none` for the curated YouTube set,
`recommended` for Music), the patches to `enable` and `disable` on top of it, and
the option values. An unknown patch name or option key stops the build before it
patches anything. The Reseam CLI only signs with ECDSA keys and the Vantage key
is RSA, so `patch-reseam.sh` lets the CLI sign with a throwaway key and then
re-signs with the Vantage keystore (a BouncyCastle BKS file) through `apksigner`; the certificate pin in
`assert.sh` checks the result.

Vantage Music carries four patches that upstream anddea does not have. They live
in the fork (they were a separate bundle, vantage-patches, while anddea was a
Morphe bundle). One is `Keep playback on activity destroy`. When Android reclaims memory it can destroy
the Music screen while a track is playing in the background, and stock YouTube
Music reacts by stopping the player and dropping its playback service, so the
next memory sweep kills it. The patch keeps the player running through a
system-initiated destroy; closing the app yourself still stops playback.

`Stream past cut-off downloads` is for a song whose download ended early. Stock YouTube
Music stops with an error each time it reaches the end of the saved part, even when
online. The patch streams the rest, and removes the incomplete download so the song can be
saved again. It removes nothing while offline, and a song that is in a downloaded album or
playlist keeps its file.

Vantage M is a Morphe-based YouTube build with two gaps versus Vantage: no comment
hiding and no Return YouTube Username. It has its own package so it can sit
alongside Vantage.

Patches come from a [fork of anddea/revanced-patches](https://github.com/pmaxhogan/revanced-patches)
(dev channel) that bakes the setting defaults into the bundle itself, so a fresh
install is already configured with nothing to import in-app. A nightly workflow
keeps the fork current with anddea. Patching runs through
[morphe-cli](https://github.com/MorpheApp/morphe-cli), and the Vantage M variant
builds from the official [morphe-patches](https://github.com/MorpheApp/morphe-patches)
set. Target versions auto-resolve to the newest in the top compatibility tier,
currently YouTube 20.51.39 and YouTube Music 9.15.51.

## Vantage X (Twitter/X)

Vantage X is a patched Twitter/X build from the [piko](https://github.com/crimera/piko)
patch set (the morphe patches for X). It's a first-class variant, in the one-tap
Obtainium config alongside the YouTube apps, but it builds on a separate track from
them - its own workflow (`build-x.yml`) and its own GitHub release tagged `x-v...`
rather than riding the YouTube release - because X ships no single universal APK.
It is distributed as a split APKM bundle, which morphe patches directly (merging the
splits, then patching), and the download gate verifies every split's signing cert
before patching. Since X 12.5.0 piko patches the app on its own; the x-shim
compatibility layer that older X versions needed is no longer part of the build.

X keeps pairip (its Play-integrity anti-tamper) and CI cannot log in to X on a
phone, so a green build proves the APK patched and signed; the app itself is
checked by hand on a Pixel 6 (Android 16) after each meaningful change - it
launches, logs in, the timeline loads, and the verified-user filter and the daily
limit behave as described below. X releases are published with `--latest=false`,
so the repo's "latest release" slot stays on a YouTube build - that's the one
carrying `obtainium-config.json`, which the install link above points at.

| Variant | App | Package | Label | Patch source |
|---|---|---|---|---|
| Vantage X | Twitter/X | `com.twitter.android` | X | piko fork (default set + `Hide verified users` + `Daily time limit`) |

### Daily time limit

Vantage X enforces a **mandatory daily time limit**. It is always on, cannot be
disabled, and counts every second the app is in the foreground.

- **Default 30 minutes a day**, configurable from 1 minute up to the build's ceiling
  (see the four builds below), in hours and minutes.
- **The day resets at 5:00 AM** in the phone's time zone, not at midnight.
- **Lowering the limit applies immediately** (a limit below today's usage locks X on
  the spot). **Raising it starts tomorrow at 5:00 AM.** If you change it several
  times, the last value you saved is tomorrow's limit.
- Toasts warn once each at 15, 10, 5 and 1 minutes remaining (a threshold within
  5 minutes of the limit is skipped, and skipped warnings are never stacked).
- When the limit is up, every screen of the app bounces to a lock screen showing
  time used, the countdown to 5:00 AM, a **Change daily limit** button and a
  **Close X** button. Only the limit screen is reachable until the reset.
- The limit screen shows today's usage, a 7-day bar graph, the current limit, a
  short explanation, and hour/minute pickers with a prominent **Save limit** button;
  nothing applies until you save and confirm. It is reachable from X's settings list
  (the row above Piko), from the top of the Piko settings screen, from the lock
  screen, and from the app icon's long-press shortcut.
- **It survives force-close, the back button, deep links, share targets, shortcuts,
  reboot, clearing cache or storage, and reinstalling the app.** Time spent comes
  from Android's own usage statistics (kept by the system, not the app) merged with
  an in-app timer, and both the limit history and the daily counters are written as
  signed records to several places outside the app's data and merged back on read,
  so the strictest surviving copy always wins. Setting the clock forward or back
  does not reset the day either: within a boot the app trusts elapsed time, and the
  day never moves backwards. On first launch X asks for two one-time special
  permissions (Usage access and All files access) and does nothing until both are
  granted. A factory reset, root, or replacing Vantage X
  with a different build clears it - that is the intended ceiling.

Each X release carries **four APKs** that differ only in the highest limit a user can
set (a build-time option, hard-capped at 2 hours):

| APK | Max daily limit | Default limit |
|---|---|---|
| `vantage-x-<ver>-max2h.apk` | 2 hours | 30 minutes |
| `vantage-x-<ver>-max1h.apk` | 1 hour | 30 minutes |
| `vantage-x-<ver>-max30m.apk` | 30 minutes | 30 minutes |
| `vantage-x-<ver>-max15m.apk` | 15 minutes | 15 minutes |

`obtainium-config.json` tracks the `max2h` build; to run a stricter ceiling, install
that APK by hand (same package and key, so it installs over the current one) and
change the Obtainium APK filter to match it. The pure limit rules (5am day keys,
decrease-now / increase-tomorrow, warning de-duplication, record signing and
merging, clock-tamper handling) are covered by JUnit tests in the piko fork.

### Hide verified users

Vantage X's other addition is **Hide verified users**: it hides every tweet and reply
whose author has a verified check - the blue X Premium badge (including a badge the
user has hidden in-UI, since the underlying `is_blue_verified` flag stays set), plus
gold/grey org and legacy verified. It also hides tweets that **reply to, retweet, or
quote-tweet** a verified account (so a reply to a blue-check is hidden even when the
replier is not), and it catches pinned tweets and "show more replies" pagination, not
just the main feed. Upstream piko has no such patch (it is an open, unimplemented
request there), so Vantage X builds from a
[fork of piko](https://github.com/pmaxhogan/piko) that adds it. The patch filters the
raw JSON server response at the same hook piko's own "Log server response" uses,
before the app parses it, so it is independent of the app's per-version obfuscation
and covers the home timeline, profiles, conversations, and search alike. It fails
safe: if a response is not the shape it expects, it is passed through untouched, and
the JSON filter logic is unit-tested. (The reply-to-verified match needs the verified
account present in the same response, so it is reliable inside a tweet's reply thread
and best-effort in the home feed.)

The filter accepts both the current X GraphQL field names (`tweetResult`,
`user_result`, `content`) and the older ones (`tweet_results`, `user_results`,
`itemContent`), and it was re-checked on-device on X 12.19.1: a verified profile
with 108K posts renders an empty Posts tab. Vantage X also **defaults the home tab
to Following** (the For You tab is removed via piko's "Customize timeline top bar"
with the `customisation_timeline_tabs` default set to `hide_forYou`). It stays a
setting, so For You can be restored to "Show both" in piko settings.

### Build details

The package stays `com.twitter.android`, so Vantage X replaces a stock X install
rather than sitting beside it (piko has no package-rename patch for X). The fork
syncs with upstream piko nightly (a sync PR that auto-merges when clean and rebuilds
the `.mpp` on every push), and the X build floats to the fork's latest release and
to the newest X version those patches support, so base and patch versions keep up
without manual bumps - the same shape as the anddea fork the YouTube builds use.
piko's `Block update screen` is on, so an old base never shows X's "update your app"
nag even between bumps.

Its config is the four `config/x-options-max*.json` files, which enable piko's
recommended default set plus the two Vantage patches and differ only in
`maxLimitMinutes`. Four piko patches are left off because they are off upstream for
good reason (`Bring back twitter`, `Dynamic color`, `Export all activities`, and the
debug-only `Browse tweet object`). Every X patch is listed explicitly in the options
files, so flipping any is a one-line change. The target version auto-resolves to the
newest non-`ripped` compatible build, currently X 12.19.1-release.0.

## Postbox (Instagram)

Postbox is Instagram for people who do not want to be on social media but still
want to talk to their friends. It is a patched, renamed copy of the Instagram
Android app that keeps direct messages, stories, your own profile and the links
people send you, and takes away the places Instagram pulls you into scrolling:
the home feed, the Reels tab, Explore and Search, and the suggested content
around them. Like Vantage X it comes from the [piko fork](https://github.com/pmaxhogan/piko)
and builds on its own track - its own workflow (`build-postbox.yml`) and its own
GitHub release tagged `postbox-v...`, published with `--latest=false` so the
repo's "latest release" slot stays on a YouTube build.

| Variant | App | Package | Label | Patch source |
|---|---|---|---|---|
| Postbox | Instagram | `app.vantage.postbox` (stock Instagram is `com.instagram.android`) | Postbox | piko fork (ten piko patches + the six Postbox patches, `--exclusive`) |

Postbox installs **alongside** stock Instagram, because piko's `Clone` patch gives
it its own package and label, and it is signed with the Vantage key like every
other app here. The build with piko `3.10.0-vantage.3` was installed on a Pixel 6
(Android 16) and driven by hand on a logged-in account on 2026-10-12; what was
and was not checked is listed under [Checked on a device](#checked-on-a-device).

### What you get, and what is blocked

Stays available:

- **Messages**, in full: the inbox, group chats, replies, and the posts and reels
  people send you, opened as single items. The app opens on this tab.
- **Home reduced to the stories tray**, with your own-story "+" and the header's
  create "+" and notifications heart. The feed under the tray is empty.
- **Your own profile** (grid, followers, following), posting stories and posts, and
  the account pages: login, logout, 2FA and settings.
- **Links people send you**: a post, reel, story, profile or chat link opens as a
  single item with nothing scrollable beneath it. Other people's profiles open
  too (header, bio, highlights, follower and following lists), without their
  post and reel grid.

Blocked, and how:

| Surface | How it is closed | Patch |
|---|---|---|
| Bottom bar, Reels and Search tabs | The bar is fixed to Home, Messages and Profile and filtered again on every path where piko would fall back to Instagram's own tab list | `Postbox settings lock` |
| Settings toggles | Explore, Reels scrolling, suggested content, suggested accounts and swipe-to-create are forced on at build time, so no setting, backup restore or Focus Lock state can switch them back; the dead rows are removed from the settings screen | `Postbox settings lock` |
| Startup intents | A startup-tab extra naming Reels or Search lands on Messages instead | `Postbox settings lock` |
| Launcher long-press shortcuts | Static shortcuts are stripped from the manifest. Instagram publishes its dynamic ones when the app goes to the background, so its publish calls are redirected to code that publishes nothing, and whatever exists is cleared on launch, on resume and when the app leaves the screen. Shortcuts already pinned to the home screen are disabled | `Postbox shortcut lock` |
| Deep links and notification taps | Links and intents for Home, Explore, the Reels tab, search, hashtag and location pages land on Messages; single items, DMs and the account pages open as usual. A `/reel/<code>` or `/reels/<code>` link is opened as `/p/<code>`, because Instagram's own reel viewer loads even its first item through the blocked Reels feed | `Postbox link router` |
| Hashtag, audio and place pages reached by a tap inside the app | A hashtag in a caption opens the search results, a post's audio label the audio page, a post's location the place page. Each is recognised by a view of its own once it is on screen and bounced to Messages. The friend map itself is left alone | `Postbox surface lock` |
| Home feed switcher and loading placeholder | The "Instagram" title on Home no longer opens the Following / Favorites menu, and the placeholder that would shimmer forever under the stories tray is hidden | `Postbox surface lock` |
| Home feed, Explore, Reels tab, search results, "more like this" | The requests behind them fail, so the surface renders empty however it was reached, and a few more suggested and ad units are dropped at the parser. The reels grids behind an audio, a place, a hashtag and a keyword are on the list too | `Postbox network block` |
| Posts and reels grid on other people's profiles | The tab strip and the pager under the header are hidden on any profile that is not yours, and the requests that fill them fail | `Postbox profile grid` |
| Suggested accounts, swipe-to-create, Reels paging | piko's own patches, enabled | `Disable discover people`, `Disable swipe to create`, `Disable Reels scrolling` |

Left out on purpose: piko's download, anonymous-viewing (ghost mode), typing-status,
read-receipt, ad-block, theme and font patches, and Focus Lock (its 24-hour cool-off
is a bypass of the lock-down). They are on the forbidden list the build asserts
against (see below).

### Checked on a device

Pixel 6, Android 16, release `postbox-v2026.10.13-piko3.10.0-vantage.3`, installed
over the previous build with `adb install -r` (the login survived), 2026-10-12.

Checked and working:

- Cold start lands on Messages; the bar is Home, Message, Profile.
- Home is the stories tray with the own-story "+", the create "+" and the heart;
  the area below is blank; tapping or long-pressing the title opens nothing.
- A friend's story opens from the tray, advances on a tap and returns to Home.
- New Message and the inbox search still find people as you type (the search-results
  block does not touch them).
- A reel opened from a chat stays one reel after two swipes; a post opened from a
  chat shows the post and nothing below it.
- From outside the app, a `/p/` link opens the post, a `/reel/` and a `/reels/` link
  play in the post viewer (cold and with the app already running), a profile link
  opens the profile.
- Your own profile has its grid and the follower lists; another account's profile
  shows header, bio and follower lists with no grid.
- The activity feed opens with no "Suggested for you" rows.
- `/explore/`, `/reels/`, `/`, `/explore/tags/<tag>/`, `instagram://explore` and
  `instagram://reels` each log `bounce <link>` and land on Messages. The startup-tab
  extras for Reels and Search land on Messages, the one for Home on the stories tray.
- Launcher shortcuts: `dumpsys shortcut` lists none in the foreground and none 1, 3,
  10 and 30 seconds after HOME (before the fix: seven within 3 seconds).
- A hashtag, "View song details" and a place's "See more" each bounce to Messages;
  "See location" (the friend map) and the inbox search do not.
- The piko settings screen has no row that can bring Reels, Explore or suggested
  content back; a horizontal swipe from Home opens neither the camera nor a hidden tab.

Not checked:

- Posting a story, sending a message, logging out and back in with 2FA.
- Push notifications. The notification permission was granted afterwards
  (`adb shell pm grant app.vantage.postbox android.permission.POST_NOTIFICATIONS`),
  but nobody sent a message while the app was closed, and a renamed, re-signed app
  is exactly the kind that can lose push. The push components in the manifest are
  the same as stock Instagram's; that is all that is known.
- A reel opened from a notification or a profile highlight.
- `/share/reel/<id>` and `instagram://reel?...` links: they carry no shortcode to
  rewrite and will most likely show the reel viewer's error page.

Known trade-offs:

- No dynamic shortcut means no Postbox contacts in Android's share sheet, and
  message notifications may not be grouped as conversations. The three conversation
  targets Instagram publishes are dropped with the camera and new-post shortcuts.
- A bounce restarts the app on Messages, so a hashtag tapped inside a chat also
  closes that chat.
- The Following and Favorites feeds are empty rather than unreachable in principle:
  the menu is locked and both requests are blocked.

### Installing

1. Import `obtainium-config.json` from a release as in [Install](#install) and
   install **Postbox** from Obtainium. Obtainium keys on the release date and
   falls back to older releases, so it finds the last `postbox-v...` build even
   when the newest release in the repo is a YouTube one.
2. Open Postbox and log in yourself. Nothing in this repo ever holds Instagram
   credentials.
3. One-time step so Instagram links open in Postbox: Instagram's
   `assetlinks.json` lists only Meta's own package and signing cert, so Android can
   never auto-verify a clone for instagram.com links. On Android 12 and later, open
   Settings, Apps, Postbox, **Open by default**, and add the instagram.com links by
   hand (the screens differ a little between phones). Stock Instagram, if it is
   installed too, is verified for those links and will usually keep opening them
   until you do.

### Account risk

Using a modified client is against Instagram's terms and carries a small, nonzero
risk that the account gets suspended; that is why Postbox uses only structural
blocking patches and none of the download or ghost-mode ones that some users of
the upstream patch set report suspensions around.

### How it is built and released

`.github/workflows/build-postbox.yml` runs `scripts/build-postbox.sh`, the same
shape as the X build:

1. Resolve the piko fork's latest non-prerelease `.mpp` and the newest morphe-cli
   that loads it.
2. Resolve the Instagram version. It is whatever the bundle supports (piko pins
   exactly one version, 447.0.0.55.81 today, arm64-v8a), unless `IG_VERSION_PIN`
   in `config/build.env` says otherwise.
3. Get the stock split APKM (see [Stock-APK download](#stock-apk-download)) and run
   the signing-cert gate on it.
4. Patch with `config/postbox-options.json`, then `assert.sh variant` with the
   Postbox lists, then publish.

There is **no cron**. A release is cut by any of three triggers:

- a push to `main` that touches a Postbox build file (the workflow, the build
  scripts, `config/build.env`, `config/expected-signatures.txt`,
  `config/postbox-options.json` or `config/assertions/postbox-*`);
- a `repository_dispatch` of type `piko-release`, which the fork's `build-mpp.yml`
  sends after it publishes a new bundle (it needs a `VANTAGE_DISPATCH_TOKEN`
  secret on the fork and skips with a warning while that is absent);
- a manual run of the workflow.

Push and dispatch runs always build; only a manual run honours the
skip-if-piko-unchanged check, and its `force` box overrides that too. The tag is
`postbox-v<YYYY.MM.DD>-piko<ver>`, never "latest", and the assets are
`postbox-<igver>.apk`, `built-versions-postbox.json` and `obtainium-config.json`.
A second build on the same day with the same piko version updates that release in
place; Obtainium keys on the release date, so it will not offer that rebuild to
phones that already have the day's build.

A Dependabot merge made by the auto-merge workflow does not trigger push
workflows, so a bot merge releases nothing by itself; the next human push to a
Postbox path does.

### Patches and assertion lists

The patch selection is entirely `config/postbox-options.json`: every patch in the
bundle is listed with an explicit `enabled`, and the build passes `--exclusive`, so
a patch that piko turns on by default later cannot sneak in. The enabled set is
piko's `Add settings`, `Clone` (package `app.vantage.postbox`, label `Postbox`),
`Customize navigation bar`, `Disable explore`, `Disable Reels scrolling`,
`Hide suggested content`, `Disable discover people`, `Disable swipe to create`,
`Sanitize share links` and `Disable Play Store updates` (so a store can never offer the
clone an update), plus the six Postbox-only patches that live in the
fork (all default off in the bundle, so a plain piko user never gets them):

| Patch | What it does |
|---|---|
| Postbox settings lock | Fixes the bottom bar and the blocking prefs, guards the startup tab, prunes the settings screen. |
| Postbox shortcut lock | Removes launcher shortcuts: static, dynamic (never published, and cleared) and pinned. |
| Postbox link router | Sends Home, Explore, Reels-tab, search, hashtag and location links and intents to Messages; opens single-reel links in the post viewer. |
| Postbox network block | Fails the requests behind the feed, Explore, Reels, the search results and "more like this". |
| Postbox profile grid | Hides the posts and reels grid on other people's profiles and blocks the requests that fill it. |
| Postbox surface lock | Bounces the search results, audio and place pages reached by a tap inside the app; locks the Home title menu and hides the Home loading placeholder. |

The Postbox patches carry no fingerprints for Instagram's obfuscated code. They edit
piko's own extension code by class and method name, with one exception: the shortcut
lock rewrites Instagram's calls to the framework's `ShortcutManager`, which it finds
by the framework method name (five calls on 447.0.0.55.81; zero fails the build).
The surface lock goes by view id names read off the running app. So they follow
Instagram version bumps without a fingerprint to re-find, and a piko rename fails
the build instead of shipping an unlocked app. A renamed view id does not fail the
build: it shows as `UNRESOLVED` in the `surface: watching, ids[...]` logcat line. `traceNetwork`, an option of the network block that logs request
paths for endpoint discovery, is never enabled in a release: `build-postbox.sh`
refuses to build when any enabled option whose key contains `test`, `debug` or
`trace` is on, or when a patch named in `postbox-forbidden.txt` is enabled.

The assertion lists are in `config/assertions/`: `postbox-nonnegotiable.txt` (the
ten piko patches and the six Postbox patches that must apply),
`postbox-forbidden.txt` (patches that must not apply) and
`postbox-inert-allowlist.txt` (empty on 447.0.0.55.81). Edit those, not the script.

## Claude clones

Claude clones are renamed, recolored copies of the stock Claude Android app for
several accounts signed in at once. Each clone gets its own package id, so it
installs next to the original Claude app and next to the other clones rather
than replacing anything. Each clone shows its number in a small pill pinned to
the top corner of every screen while you use it, and its launcher icon carries
the same number on a recolored background, so the copies are easy to tell apart.

| App | Package | Label | Badge |
|---|---|---|---|
| Claude 2 | `com.anthropic.claude.two` | Claude 2 | 2 |
| Claude 3 | `com.anthropic.claude.three` | Claude 3 | 3 |
| Claude 4 | `com.anthropic.claude.four` | Claude 4 | 4 |

Installing:

1. Download the clone's APK from the latest `claude-v...` release (see the
   table above for the file name pattern, `claude-<N>-<ver>.apk`) and install it
   like any sideloaded app.
2. If an earlier hand-built copy with the same name is already installed,
   uninstall it first - the signing key is different, so Android refuses to
   install over the mismatch.
3. After that first manual install, Obtainium tracks and updates the clone like
   any other app in the bundled config (see [Install](#install) above).
4. No MicroG-RE and no other setup is needed; the clone behaves exactly like a
   normal Claude install once it's on the device.

Like Vantage X, Claude clones build on their own cadence (their own workflow,
`build-claude.yml`) and publish their own release tagged `claude-v...` rather
than riding the YouTube release, since Claude ships new builds roughly daily -
far more often than the YouTube-family patches move. The build downloads
Claude's split bundle (base + arm64-v8a + language + density APKs, since the
app has no single universal APK) from apkcombo or Uptodown, verifies every
split's signing cert individually, merges them into one APK with
[APKEditor](https://github.com/REAndroid/APKEditor), then patches with the
`Clone with badge` patch from a separate bundle,
[vantage-patches](https://github.com/pmaxhogan/vantage-patches), which sets the
package name, label, badge number, and icon color per clone.

## Enabled patches (Vantage / Vantage Alt)

These patches are the curated set (`preset: none` plus an explicit `enable` list), so
only they and the patches they depend on run.
Vantage and Vantage Alt use the exact same set. Vantage Music and Vantage M use
different sets and aren't listed here.

<details>
<summary>Ads and sponsors</summary>

| Patch | What it does |
|---|---|
| Hide ads | Removes video, feed, and Shorts ads plus promo shelves. |
| SponsorBlock | Skips sponsor and self-promo segments from the SponsorBlock database. |

</details>

<details>
<summary>Shorts</summary>

| Patch | What it does |
|---|---|
| Shorts components | Hides and reworks the Shorts UI. |
| Disable resuming Shorts on startup | Stops the app reopening a Short on launch. |
| Hide shortcuts | Removes the Shorts long-press launcher shortcut. |

</details>

<details>
<summary>Comments</summary>

| Patch | What it does |
|---|---|
| Hide comments components | Hides the comments section and its preview. |

</details>

<details>
<summary>Feeds and navigation</summary>

| Patch | What it does |
|---|---|
| Hide feed components | Strips feed clutter like breaking news, watch cards, and community posts. |
| Change start page | Opens on the Subscriptions tab. |
| Navigation bar components | Cleans up the bottom navigation bar. |

</details>

<details>
<summary>Player and controls</summary>

| Patch | What it does |
|---|---|
| Overlay buttons | Adds player buttons including download and copy video URL. |
| Swipe controls | Swipe gestures for brightness and volume. |
| Player components | Declutters the video player. |
| Description components | Declutters the video description panel. |
| Video playback | Default quality and playback-speed controls. |

</details>

<details>
<summary>Restored functionality</summary>

| Patch | What it does |
|---|---|
| Return YouTube Dislike | Restores the dislike count via the RYD API. |
| Return YouTube Username | Shows original @handles instead of display names. |
| Remove background playback restrictions | Allows background and PiP playback for everything. |
| DeArrow | Swaps clickbait thumbnails and titles for crowd-sourced DeArrow ones (thumbnails can use still frames instead). |
| AI titles for DeArrow | Optional and off by default: for a video DeArrow has no title for, shows a title written from the captions by a [retitle](https://github.com/pmaxhogan/retitle) server you run or were invited to, marked with a star. Set the server address and token under Settings > Vantage > DeArrow. These titles are never submitted to DeArrow. |
| Sanitize sharing links | Strips tracking params like `si=` from shared links. |
| Set transcript cookies | Fixes transcript and caption retrieval used by other features. |

</details>

<details>
<summary>Branding and setup</summary>

| Patch | What it does |
|---|---|
| Custom branding for YouTube | Applies the Vantage launcher icon and app name. |
| Settings for YouTube | Adds the in-app settings menu, labeled Vantage. |
| GmsCore support | Routes the app through MicroG-RE so it runs unrooted. |

</details>

There's also a golden-settings reset file (`vantage-youtube.json`,
`vantage-music.json`) attached to each release. A normal install doesn't need it,
since the defaults are baked in. It's there to restore the baseline if you've
changed settings and want to reset: in the app, avatar, Settings, Vantage,
Import, then pick the JSON.

## How the build works

`.github/workflows/build.yml` runs `scripts/build.sh`, which:

1. `resolve-versions.sh` finds the latest anddea fork release (its `.reseam`
   bundle) and the latest Morphe stable release. It reads the newest existing
   Release's `built-versions.json` manifest, and if neither patch version changed
   (and `--force` wasn't passed) it exits early. The latest Release is the state;
   there's no committed state file.
2. Decodes the signing keystore from the `VANTAGE_KEYSTORE_B64` secret to a
   runtime file, then downloads both bundles, the morphe-cli jar and the Reseam
   CLI that matches the fork bundle's engine version. The fork bundle must be
   signed by the key pinned in `config/build.env` (`ANDDEA_BUNDLE_PUBKEY`).
3. Resolves each variant's target app version from its bundle (`reseam bundle
   list` / `morphe-cli list-versions`), taking the newest in the top patch-count
   tier unless pinned in `config/build.env`.
4. Runs the keystore pre-flight check (`assert.sh`).
5. For each variant, runs `download-apk.sh`, then `patch-reseam.sh` (anddea
   variants) or `patch.sh` (Vantage M), then `assert.sh`.
6. Creates one Release with all four APKs, `built-versions.json`, the Obtainium
   config, and the golden settings files. The tag encodes the date and patch
   versions, for example `v2026.12.08-anddea5.0.0-dev.2-vantage.1-morphe1.33.0`.

Old releases stay put, so a rollback is just pointing Obtainium at an earlier tag.
Since the repo is public, GitHub disables the scheduled workflow after 60 days
with no commits (cron runs and releases don't reset that timer). See the
limitations below.

Vantage X builds separately. `.github/workflows/build-x.yml` runs
`scripts/build-x.sh` on its own daily schedule, so a flaky X build (single-source
APKM download, piko churn) never blocks the YouTube nightly. It resolves the piko
fork's latest release, skips early when it is unchanged (state is the newest
`x-v...` release's `built-versions-x.json`), downloads the split APKM through the
same signature gate, patches it once per daily-limit ceiling (four options files),
asserts each APK, and publishes a release tagged `x-v<date>-piko<v>` (with
`--latest=false`, so the "latest release" slot stays on a YouTube build).
Conversely, the YouTube skip logic ignores `x-v*` tags when it looks for the last
build's manifest. The shared scripts (`lib.sh`, `download-apk.sh`, `patch.sh`,
`assert.sh`) are reused; only the orchestrator and options differ. The fork's own
`sync-upstream.yml` and `build-mpp.yml` keep its `.mpp` current with crimera/piko.

Claude clones build separately too. `.github/workflows/build-claude.yml` runs
`scripts/build-claude.sh` on its own daily schedule. Since Claude's package has
no version gate in the patch bundle, the target version is resolved from
whichever download source answers first (not `morphe-cli list-versions`, which
is built for a curated compatibility tier); the build skips early when both that
version and the vantage-patches bundle are unchanged (state is the newest
`claude-v...` release's `built-versions-claude.json`). It downloads Claude's
split bundle (`download-apk.sh`'s `bundle` container - see
[Stock-APK download](#stock-apk-download)), merges it with APKEditor, patches
once per clone with vantage-patches' `Clone with badge`, asserts each APK
(package, label, the original app's provider authority absent, patch result),
and publishes a release tagged `claude-v<ver>-vp<ver>` (with `--latest=false`,
same reason as X). `lib.sh`, `download-apk.sh`, and `assert.sh` are shared with
the other builds; `build-claude.sh` is its own orchestrator.

Postbox builds separately as well, but on events instead of a schedule.
`.github/workflows/build-postbox.yml` runs `scripts/build-postbox.sh` when a
Postbox build file is pushed to `main`, when the piko fork announces a new bundle
with a `repository_dispatch`, or by hand; state is the newest `postbox-v...`
release's `built-versions-postbox.json`, and the YouTube and X skip logic ignore
its tags. See [Postbox](#postbox-instagram) for the details.

### CI guards

morphe-cli only warns on a renamed or removed patch, and it counts a
version-incompatible-but-inert patch as applied. So `assert.sh` checks the result
independently:

- every non-negotiable patch name must appear in `appliedPatches[]`
- `failedPatches` must be empty
- the curated YouTube set must apply exactly the expected number of selectable
  patches (name-check only for the Music and Morphe default sets, which grow
  over time)
- any other warning the Reseam CLI logs for a patch fails the build unless it is
  in that variant's warn allowlist
- any `"not supported in this version"` in the log fails the build unless the
  patch is in that variant's inert allowlist
- the keystore hash (pre-flight) and signing-cert SHA-256 (post-build) must match
- aapt package name and label, an APK size floor, and zip integrity

The names, counts, and allowlists live in `config/assertions/`. Edit those, not
the script. Claude clones use a separate `assert.sh claude-clone` subcommand
(same failedPatches/cert/size/zip checks via `aapt2`, plus the check that
matters most there: the original app's provider authority - `com.anthropic.claude.provider` -
must be nowhere in the manifest, or the clone would collide with the original
app or another clone at install time instead of sitting beside them).

## GitHub secrets

| Secret | What | How to get it |
|---|---|---|
| `VANTAGE_KEYSTORE_B64` | `base64 -w0` of the signing keystore | `base64 -w0 vantage.keystore` |
| `VANTAGE_KEYSTORE_PASS` | keystore and entry password | chosen at `keytool -genkeypair` time |
| `VANTAGE_KEYSTORE_ALIAS` | key entry alias (defaults to `vantage`) | the `-alias` used at genkeypair |
| `VANTAGE_KEYSTORE_SHA256` | SHA-256 of the keystore (pre-flight guard) | `sha256sum vantage.keystore` |
| `VANTAGE_CERT_SHA256` | signing-cert SHA-256 (post-build guard) | `keytool -list -v ...`, or `apksigner verify --print-certs out.apk` |
| `GITHUB_TOKEN` | provided by Actions | built in, used for Releases and the stock cache |

Set these under Settings, then Secrets and variables, then Actions. The key exists
only in `VANTAGE_KEYSTORE_B64`, decoded at build time. If a guard secret is missing
the guard warns and skips, so CI should always have all of them. See
`keystore/README.md`.

## Stock-APK download

`download-apk.sh` looks for the stock APK in a `stock-cache` Release first, and on
a miss downloads it live from the runner. The mirrors block scripted clients on a
TLS fingerprint, so plain curl gets a 403. The resolvers use `curl_cffi`
impersonating Chrome, which gets through even from a GitHub datacenter IP; it
pulled a 170MB base APK from a runner in about eight seconds. There are two
sources so that one breaking isn't fatal:

- APKMirror (`scripts/apkmirror-dl.py`) picks the APK variant matching the arch
  rather than a bundle. It has the freshest builds and the best version coverage.
- APKPure's `.net` mirror (`scripts/apkpure-dl.py`) serves a version-pinned base
  APK, byte-identical to APKMirror.

Both go through the same signature verify gate, and a verified download is uploaded
back to `stock-cache`, so the cache maintains itself. `build.yml` installs
`curl_cffi` before building. `apkcombo` and `aptoide` remain as extra fallbacks
(see `config/build.env`).

Assets are named `<package>-<version>.<container>`, where the container is `apk`
for YouTube/Music, `apkm` for X and Instagram (a split bundle patched directly), and
`merged.apk` for Claude (a split bundle merged into one APK before caching - see
below). X is fetched only from APKMirror, and its gate extracts every nested
split and checks each one's signing cert, so a mirror that re-signs the bundle
(APKPure serves X under its own key) is rejected. You only need to seed the
cache by hand to bootstrap a package no source carries yet:

```bash
gh release create stock-cache -R <owner>/vantage --prerelease \
  --title "Stock APK cache" --notes "keyed by <package>-<version>.<apk|apkm>"
gh release upload stock-cache -R <owner>/vantage \
  com.google.android.youtube-<ver>.apk \
  com.google.android.apps.youtube.music-<ver>.apk \
  com.twitter.android-<ver>.apkm
```

Instagram (`com.instagram.android`, for [Postbox](#postbox-instagram)) is a split
bundle like X. APKMirror and apkpure.net both serve Instagram's pages behind an
interactive Cloudflare challenge that the `curl_cffi` resolvers cannot pass, and
they do not try to. The working source is `apkpure_apkeep`: [apkeep](https://github.com/EFForg/apkeep)'s
APKPure source, which asks APKPure's app API for the exact version and gets an XAPK
(`com.instagram.android.apk` plus `config.*.apk` splits). morphe-cli and the gate
read that the same way as an APKM, and it is cached as
`com.instagram.android-<ver>.apkm`. apkeep refuses APKPure unless told
`acknowledge_dangers=true`, because APKPure has shipped modified apps in the past.
That flag is set in `src_apkpure_apkeep` and nowhere else, and what makes it
acceptable is the gate, which runs twice (in `download-apk.sh` on the download, and
in `build-postbox.sh` on whatever the cache returned): every split must be signed
by one of Instagram's two signing certs in `config/expected-signatures.txt` (from
`instagram.com/.well-known/assetlinks.json`, confirmed against the real 447.0.0.55.81
splits), the base must report the right package and version, and the source also
refuses a base built for another ABI. A file that fails stops the build.

Claude (`com.anthropic.claude`) ships no single universal APK either, but unlike
X, no mirror serves it as a genuine APKM - APKMirror bot-blocks this app's
pages entirely (not just the usual Cloudflare TLS check most other apps get),
so it isn't in Claude's source list at all. Instead `apkcombo` and `uptodown`
serve an XAPK/APKS zip of splits (base + arch + language + density), and
`download-apk.sh`'s `bundle` container (`verify_bundle()`) extracts just the
splits the build needs (base + arm64-v8a + `xxhdpi`, plus `en` when the bundle ships one), verifies each
one's signing cert individually, and only then merges them into one APK with
[APKEditor](https://github.com/REAndroid/APKEditor) (`scripts/build-claude.sh`
downloads and sha256-pins the jar) - merging first would mean trusting content
nobody had checked yet. In practice `apkcombo` is the source that works: its
download page hands back a signed proxy link with no further gate. `uptodown`
(`scripts/uptodown-dl.py`) is wired up as a second source, but its real file
link is gated behind a live Cloudflare Turnstile challenge, which no amount of
TLS impersonation gets through - see the script's docstring. It's kept as a
fallback in case that ever changes, not because it works today.

## Layout

```
.github/workflows/build.yml        cron + dispatch(force); Java 21; runs build.sh; one Release
.github/workflows/build-x.yml      cron + dispatch(force); runs build-x.sh; X release (x-v*)
.github/workflows/build-claude.yml cron + dispatch(force); runs build-claude.sh; Claude release (claude-v*)
.github/workflows/build-postbox.yml push (Postbox paths) + piko-release dispatch + manual; runs build-postbox.sh; Postbox release (postbox-v*)
.github/workflows/ci.yml           secret-free PR/push checks (shellcheck, bash -n, py_compile, jq, generator dry run)
.github/workflows/dependabot-auto-merge.yml  after CI is green: squash-merge minor/patch bot PRs, hold majors
.github/dependabot.yml             weekly: github-actions + pip
scripts/
  lib.sh                      shared helpers (logging, keystore, SDK-tool finder, sha256, versions)
  resolve-versions.sh         upstream versions + skip decision (state = latest Release)
  download-apk.sh             stock-cache-first, multi-source + signature verify gate (apk, apkm & bundle)
  apkmirror-dl.py             APKMirror resolver (curl_cffi; picks the APK or BUNDLE variant)
  apkpure-dl.py               APKPure resolver (curl_cffi; version-pinned base APK)
  uptodown-dl.py              Uptodown resolver (curl_cffi; Claude fallback, Turnstile-gated in practice)
  patch.sh                    one morphe-cli patch pass; repeatable --patches (X stacks two bundles)
  assert.sh                   keystore pre-flight + post-build guards (nonneg/forbidden/inert/claude-clone)
  build.sh                    YouTube-family orchestrator (also runnable locally)
  build-x.sh                  X (Twitter) orchestrator, isolated; its own x-v* release
  build-claude.sh             Claude clones orchestrator, isolated; its own claude-v* release
  build-postbox.sh            Postbox (Instagram) orchestrator, isolated; its own postbox-v* release
  gen-obtainium-config.py     regenerates obtainium-config.json (edit here, not the JSON)
config/
  reseam/youtube.json         anddea YouTube selection: preset none + 24 enabled, with options
  reseam/youtube-alt.json     the same set under the Alt name, package and icon
  reseam/music.json           anddea YouTube Music: recommended preset, enables, disables, branding
  reseam-cli-sha256.txt       Reseam CLI hash per version; a version not listed stops the build
  morphe-youtube-options.json Morphe YouTube, default set + Custom branding + package
  x-options-max*.json         piko X, four files differing only in the daily-limit ceiling
  postbox-options.json        piko Instagram: every bundle patch listed, Postbox set enabled (--exclusive)
  build.env                   pinned morphe-cli/APKEditor, channel selectors, packages, version pins, Claude clone config
  expected-signatures.txt     genuine vendor signing certs the stock download gate accepts
  assertions/*.txt            non-negotiable names, forbidden names, inert allowlists, expected count (postbox-* for Postbox)
  icon/                       custom icon sets per variant
  settings/                   golden RVX settings (optional reset files)
obtainium-config.json         one-tap Obtainium onboarding (MicroG-RE + 4 Vantage apps + Postbox + 3 Claude clones)
requirements.txt              Python deps the workflows pip-install (curl_cffi), so Dependabot can see them
.claude/CLAUDE.md             notes for agents working in this repo (Postbox pipeline, traps)
keystore/                     README only; the key lives in the VANTAGE_KEYSTORE_B64 secret
```

## Local build

```bash
# needs java 21+, gh (authenticated), jq, curl, python3 + curl_cffi; Android SDK for the guards
export VANTAGE_REPO=<owner>/vantage
export VANTAGE_KEYSTORE_FILE=/secure/vantage.keystore
export VANTAGE_KEYSTORE_PASS=...
export VANTAGE_KEYSTORE_ALIAS=vantage        # optional; defaults to vantage
export VANTAGE_KEYSTORE_SHA256=...            # optional locally; guard skips if unset
export VANTAGE_CERT_SHA256=...
bash scripts/build.sh --force                 # build + stage in build/release
```

## Known limitations

- Downloads depend on `curl_cffi`. If a mirror adds a full JavaScript challenge (a
  503 rather than a 403) curl_cffi won't get past it, and that source would need a
  headless-browser resolver instead. Having two sources covers one of them
  breaking.
- The setting defaults live in the fork's patch bundle, so changing one means
  editing the fork's `vantage/defaults.tsv` and rebuilding its bundle, not this repo. The
  Music golden file is empty since its behaviors are already RVX defaults.
- The scheduled workflow auto-disables after 60 days without a commit. If upstream
  patches go quiet that long the cron stops; a weekly keepalive commit or a manual
  re-enable fixes it.
- Vantage M's Morphe monochrome and notification icon assets are validated through
  morphe-cli's resource compiler, not a live themed-icon render.
- Vantage X keeps pairip (piko does not strip it) and cannot be exercised on a
  logged-in device in CI, so a green build only proves it patched and signed, not
  that it launches or works; that is checked by hand on a Pixel 6 after meaningful
  changes. It is also
  effectively single-source: APKMirror is the only mirror that serves the genuine
  APKM (APKPure re-signs it), so an APKMirror outage stops X builds even though the
  YouTube variants have a fallback. Its pinned signing cert also means an X
  signing-key rotation fails the gate until `config/expected-signatures.txt` is
  updated.
- Claude clones are effectively single-source too: `googleplay` (apkeep with a
  throwaway account's AAS token in the `GOOGLE_PLAY_EMAIL` /
  `GOOGLE_PLAY_AAS_TOKEN` secrets) is the source that works today. apkcombo,
  the original source, went dark on 2026-10-08 when its domains lapsed, and
  `uptodown` fails every time because Uptodown gates its actual file link behind
  a live Cloudflare Turnstile challenge (see [Stock-APK download](#stock-apk-download)).
  Play only serves the current release, so a version a mirror lists before Play
  rolls it out is skipped until Play catches up. A revoked token stops Claude
  builds until a new one is minted (`apkeep -e <email> --oauth-token ...`, see
  apkeep's USAGE-google-play.md).
  Its pinned signing cert has the same rotation caveat as X's.
- Postbox closes the surfaces that were found, not every surface Instagram has. A
  green build proves the bundle applied and the APK is signed, not that a given
  screen is closed; see [Checked on a device](#checked-on-a-device) for what was
  driven by hand and what was not. Pages reached by a tap inside the app are caught
  by view id, so a page nobody has tapped into yet (an effect page, a keyword page)
  is only as closed as the network block makes it.
  Its stock bundle has one live source (APKPure through apkeep), so an APKPure
  outage or API change stops Postbox on the first build of a new Instagram version;
  builds of a version already in `stock-cache` are unaffected. APKPure serves one
  variant per version (xxxhdpi, with native libraries in the base, for
  447.0.0.55.81), whose version code differs from the one piko lists. morphe-cli
  2.x would skip every patch over that, so the Postbox build tells it not to check
  the version (`--force`): the version name, package and Instagram signing cert
  are still checked before patching, and the build fails unless every required
  patch applied. Its pinned signing certs rotate like X's.
