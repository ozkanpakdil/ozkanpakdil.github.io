---
title: "Free Domain Browser: a Chromium browser where the registry comes before DNS"
date: 2026-12-19
description: "Free Domain Name is a human-reviewed registry of names public DNS does not own. This is the browser that reads it first — what it does, how to claim a name, and how the CEF build is put together."
tags: [rust, cef, chromium, browser, dns, free-domain-name, opensource]
categories: [my_collections]
---

Every name on the web begins with a lookup you do not control. You type `example.com`, something in
the resolver chain decides what that means, and the page appears — or a parking page does. The name
itself was allocated long before you asked, by an industry whose job is to price scarcity.

[Free Domain Name](https://free-domain-name.github.io/) starts from the other end: a **public registry
of names that ordinary DNS does not own**, reviewed by people, openable by anyone. Names like
`ozkanpakdil.fdn`, or a second route to a domain you already have. Visitors vote with 👍 or 👎 and
leave a note for the next person; one GitHub account, one vote; no AI-generated listings and no
AI-written reviews.

A registry is only useful if something actually reads it. That something is the browser, because the
browser is where resolution happens. This post is about the CEF build of
[Free Domain Browser](https://github.com/free-domain-name/free-domain-browser-cef): what it does
differently, how to try it, and what it took to put Chromium underneath it.

## Resolution, with the registry first

The rule the browser follows is short enough to fit in a comment, and it is the whole product:

1. **The registry has the name and public DNS does not** → the registry wins, and the name opens.
2. **Both have it** → the browser asks. A card explains that the name exists in two places and lets
   you pick; the choice is remembered for the session so you are not asked twice.
3. **Only public DNS has it** → the normal web, unchanged. Nothing about an ordinary domain is
   different here.
4. **Neither has it** → the browser offers to let you claim it.

That last case is where the free web starts. An unregistered name gets a page that explains, in
plain steps, how to claim it: fork the `free-domain-name/registry` repository, add one JSON file at a
path derived from the name, and let CI validate it. The path is deterministic — dots removed, the
first four characters become directories, so `example.com` lives at
`e/x/a/m/example.com.json`, and `ozkanpakdil.fdn` at `o/z/k/a/ozkanpakdil.fdn.json`. There is no
global index, which is also why lookups are cheap: one small file, fetched on demand.

A record's target can be an **IP address**: an address is enough, like an A record for HTTP.
The browser sends the free name as `Host`, so one machine can serve many names. The claim page says
the rest, including that the target has to stay an origin — no path, no query, no fragment — because
the browser appends the visitor's path. When you claim a name, the page can recheck it and show you
the row the registry now returns.

The registry is read through three layers — an in-memory cache, a TTL-scoped disk cache, and the
GitHub raw CDN — and there is a **clear-cache** button in the toolbar for the moment you cannot
explain. Availability is inferred *only* from a definitive `NXDOMAIN`: a timeout or an inconclusive
answer never turns a live domain into a claim page, which is the kind of bug that takes a domain
offline if you get it wrong.

## Why a browser and not an extension

Extensions see URLs after the network stack has already resolved them. A browser can decide before
the lookup, which is exactly the place the registry needs to be. That is also why the project exists
in two builds:

- the **stable build**, on the [Tauri](https://free-domain-name.github.io/tauri-browser/) app: the
  system web view (WebView2, WKWebView, WebKitGTK), a small download, and a native look;
- this **CEF build**: Chromium Embedded Framework, so every page is rendered by the same engine on
  every operating system.

This post is about the CEF build, for two reasons. First, "works in the system web view"
and "works in Chromium" are different promises, and a browser should be able to make the second one
on Linux, macOS and Windows alike. Second, owning the engine means owning the chrome: the tab strip
and toolbar are an HTML page drawn in a `BrowserView` above the page, not a native widget tree. That
makes the interface cheap to change and identical across platforms.

It also costs something: the Chromium runtime travels with the package, so the downloads are 160–400
MB instead of a few megabytes. That is the honest trade. If you want a small installer, use the Tauri
build; if you want one engine everywhere and a UI made of HTML, this one exists.

![The Free Domain Browser CEF build on its start page](https://free-domain-name.github.io/free-domain-browser-cef/assets/browser-dark.png)

The chrome is 96 px tall — a 32 px tab strip and a 64 px toolbar — with one page view per tab below
it. Tabs keep their own title and icon, a popup becomes a tab instead of a window, and the security
indicator says what the page really is. Settings open in a tab of their own; the community chat is a
390 px panel that follows the tab you are reading and collapses into a drawer on narrow windows.

## Try it in one line

The preview build installs from the published script. It downloads the newest release, checks the
archive against the published `checksums.txt`, and unpacks it into your home directory — no root, no
system-wide install:

```sh
curl -fsSL https://free-domain-name.github.io/install.sh | sh
```

On Windows:

```powershell
irm https://free-domain-name.github.io/install.ps1 | iex
```

Pin a release with `FDB_VERSION=v0.1.4` (or `$env:FDB_VERSION = "v0.1.4"` in PowerShell), install
somewhere else with `FDB_DIR`, and remove it by deleting the folder the script prints — nothing
outside it is touched. The releases are still marked **prerelease**, so the script resolves
the newest tag through the API rather than `/releases/latest`. The macOS `.dmg` is signed with a
Developer ID and notarized by Apple, so it opens without the extra confirmation; the Linux and
Windows packages are unsigned, and Windows may ask you to confirm the first launch.

If you would rather build it:

```sh
git clone https://github.com/free-domain-name/free-domain-browser-cef
cd free-domain-browser-cef
cargo run
```

You need CMake and Ninja on `PATH` plus the platform toolchain — Xcode Command Line Tools, or
GCC/GTK3/NSS, or Visual Studio C++ build tools. CEF itself is fetched on the first build and cached
in `./cef-binary`; to reuse a distribution you already have, point `CEF_PATH` at it. `cargo run`
targets the bundle: on macOS it builds and launches the `.app` (CEF's framework and ICU lookup need
the bundle), on Linux and Windows it builds and starts the executable directly. `./scripts/run.sh`,
`scripts/run.ps1` and `./scripts/build.sh` wrap the same steps.

## A first session

Type a free name into the address bar — `hello.fdn`, if nobody has claimed it yet. If it is
unclaimed, you get the claim page instead of a DNS error. Claim it, wait for the registry pull
request, and the same name opens your page on the next visit. Type plain words and you get a DuckDuckGo search; type an `http` or `https` URL and
the browser behaves like a browser.

The toolbar is deliberately ordinary: back, forward, reload, home, an address bar that shows where
you really are, the review buttons, and the menu. The keyboard is ordinary too, which matters more
than it sounds — a browser that fights your fingers is a browser you stop using:

| Shortcut | What it does |
| --- | --- |
| `Cmd/Ctrl` + `L` | focus the address bar |
| `Cmd/Ctrl` + `T`, `Cmd/Ctrl` + `Shift` + `T` | new tab / reopen the closed one |
| `Cmd/Ctrl` + `W` | close the tab |
| `Cmd/Ctrl` + `R`, `F5` | reload |
| `Cmd/Ctrl` + `1`…`9` | jump to a tab |
| `Ctrl` + `Tab` | next tab (`Shift` for the previous one; on macOS this one is Control, not Command) |
| `Alt` + `←` / `→`, `Cmd` + `[` / `]` | back / forward |
| `Cmd/Ctrl` + `,` | settings |
| `F10` (Linux, Windows) | the browser menu |

Voting on a name opens the community review page in your system browser, where giscus and the GitHub
login work properly; the app itself never asks you for a GitHub token. Chat lives in the panel next
to the page: an age gate, a nickname, a profile card, an ignore list that asks before it erases
anything, and a room line that names the room and where it comes from (`fdn:general:v1` on the
project's relay). The production lobby key is compiled in, so the community chat works out of the box, and
`FDN_CHAT_LOBBY_ID` (or a `chat-bootstrap.json` in the config folder) points it at another lobby.

Settings are a small JSON file in the platform config folder — theme, density, compact tab strip,
home page, cookies, Do Not Track, your own CSS — validated on the way in and on the way out, so a
hand-edited file cannot put the browser in a state the UI never produces. The light and dark themes,
the compact density and the custom CSS apply to the chrome and to the internal pages, which is why
the claim and conflict pages do not look like leftover debug output.

![A page open in its own tab](https://free-domain-name.github.io/free-domain-browser-cef/assets/page-light.png)

![The chat panel beside the active tab](https://free-domain-name.github.io/free-domain-browser-cef/assets/chat-dark.png)

## How it is put together

The browser is Rust on top of [`cef-rs`](https://github.com/tauri-apps/cef-rs), using CEF's Alloy
runtime: a native window, an HTML chrome view pinned at the top, and one page view per tab whose
bounds follow the chrome's height and the chat panel's width. The chrome talks to Rust over console
messages it emits (`fdb:{...}`) and Rust answers by evaluating small scripts back into the chrome.

Resolution lives in a separate `fdn-core` crate: navigation plans, the conflict rule, the registry
reader, and DNS through `hickory-resolver`, with a three-second budget for the conflict check and the
strict NXDOMAIN rule above. Chat is a ported iroh service — gossip over a relay, signed profile cards
— and the relay and lobby are a deployment of their own, not part of this repository.

The part worth showing off is the verification, because it is not a mock. The journeys in
`verification/journeys` are a written-down description of what the browser must do — open a tab, type
a name, see the conflict card, accept the age gate, keep the nickname, clear the ignore list after
the second click — and the runner drives the **real application** through the DevTools protocol:

```sh
scripts/verify.sh                # every journey
scripts/verify.sh first-launch   # one journey
```

No fake browser and no fake network; the whole suite takes about half a minute on macOS. There are
24 journeys and 224 steps today, and the same journeys run in CI, hidden, on a machine without a
screen. The Linux image builds and smoke-tests the browser in Docker when you start it by hand;
the macOS and Windows packages build on their own platforms.

## One version, three places

A small anecdote from this week, because it is the kind of thing that rots silently. The CEF
version appeared in three places: the CI cache key, the project's documents, and a toast in the About
action. The first two still said `156` while the build had moved to `158` — and the stale cache key
was the worst of them, because it could restore a different engine than the one the lockfile pins.
The third was right, but only by hand.

The fix was to stop writing the number down. `scripts/cef-version.sh` reads it from `Cargo.lock`
(the `cef` crate carries it as build metadata: `158.0.0+158.0.6`), the workflow uses its output as
the cache key, and a page check compares every CEF or Chromium version the documents name with the
same source. The About toast now formats the version from the `cef` crate's generated constants
(`CEF_VERSION_MAJOR`, `CEF_VERSION_MINOR`, `CEF_VERSION_PATCH`), which are compiled from the CEF
distribution's own headers, and a unit test holds that string to the distribution's `CEF_VERSION`.
A bump of the engine moves all three by itself. If a browser is going to name its engine in three
places, all three of them should be computed.

## Status and limits

- Latest build: **v0.1.4**, 29 November 2026, still published as a prerelease. CEF 158.0.6,
  Chromium 158.0.8127.89.
- macOS: signed with a Developer ID and notarized. Linux and Windows: unsigned packages; Windows
  SmartScreen will have an opinion.
- The portable builds carry Chromium, so 160–400 MB depending on platform; the Tauri build is the
  small one and the stable line.
- The Linux and Windows journeys need the container and the package build, so they run when started
  by hand; the macOS suite is the one I run locally with every change to the interface.
- Not a replacement for DNS, not a certificate authority, and not a mobile browser. Free Domain Name
  is a complement: names the ordinary DNS does not own, plus a second route to names it does.

## Links

- The project: <https://free-domain-name.github.io/>
- The registry: <https://github.com/free-domain-name/registry>
- This build: <https://github.com/free-domain-name/free-domain-browser-cef> ·
  [releases](https://github.com/free-domain-name/free-domain-browser-cef/releases) ·
  [changelog](https://github.com/free-domain-name/free-domain-browser-cef/blob/main/CHANGELOG.md)
- The stable Tauri build: <https://free-domain-name.github.io/tauri-browser/>
- License: GPL-3.0-only

If you claim a name, leave a review for the next person. That is the whole ranking.
