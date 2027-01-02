# Open Metal Fest Admin

Cross-platform festival admin app (Flutter). **macOS first** for local testing;
Windows builds via GitHub Actions.

Part of the Open Metal Fest Suite — open source apps for metal festivals.

Festival admin for artists, schedule, descriptions, and publish lives here.
Other one-off tools (for example the 70K schedule QR poster) remain under
`data_maintenance_tools/`.

**Promoter / operator guide:** [docs/admin/guide.md](../docs/admin/guide.md)

## Ownership model

- **App developer** owns fan-app wiring and usually owns the official Testing /
  Production **pointer files**. They give promoters the two Dropbox links, or
  use links the festival created to populate those files.
- **Promoters / volunteers** edit **Artists**, **Schedule**, and/or **Descriptions**
  on Dropbox (stable share links — never delete/replace files). Access is flexible:
  any mix of those capabilities is fine. Without write access, Artists, Schedule,
  and Descriptions stay viewable; Artists/Schedule Add · Edit · Delete are disabled.
  After connecting Dropbox and importing a festival config, **Request access**
  emails the festival administrator with the connected Dropbox account ID so
  an owner can grant write access. After access is granted, accept the invite
  in Dropbox, then click **Refresh file access** in Settings. The new rights
  do not appear in the app until both of those steps are done.
  Without description-map write, you can still author description files (local
  Dropbox folder, first-time prompt) and copy the share link for a map admin.
- Edits target **Testing**. **Publish to Production** copies Testing → Production
  without breaking share links.
- In the **fan app**, most attendees see **Production**. **Testing** is available
  under Advanced preferences (most users never switch).

## Setup paths

**First launch:** Connect Dropbox (your own account) → choose one of:

1. **Join an existing festival** — paste one setup link from **Export festival setup** (usual for helpers).
2. **Set up with festival links** — paste Testing + Production yourself (Reports/Alerts optional).
3. **Create a brand-new festival** — bootstrap Dropbox folders/pointers for a new app release.

**Owner handoff:** Settings → **Export festival setup…** → file is saved to Dropbox next to the pointer files and the share link is copied → paste that link to your helper (optionally include Reports and/or Alerts).

Mac/Windows only: Dropbox screen offers **Use files on this computer only** (Local File Mode — not recommended for normal festivals).

## Run on this Mac

```bash
cd promoter_admin
flutter pub get
flutter run -d macos
```

Or open in Xcode after first build:

```bash
open macos/Runner.xcworkspace
```

## iOS / iPad archive (App Store)

`pubspec.yaml` `version:` is the source of truth for **every platform** (e.g. `1.0.4+16` → **1.0.4**, build **16**).

Committed file **`native/AppVersion.xcconfig`** carries that version into iOS and macOS Xcode builds. It is included **after** gitignored `Generated.xcconfig`, so a stale local Generated file cannot change the archive version.

| Platform | Version source |
| -------- | -------------- |
| iOS / macOS | `native/AppVersion.xcconfig` (in git) |
| Windows | `pubspec.yaml` at `flutter build windows` |
| Dart | `pubspec.yaml` |

**When bumping version:** edit `pubspec.yaml` only — the Runner scheme pre-action updates `AppVersion.xcconfig` automatically on the next Xcode build or archive. Commit both files together (optional: run `./tool/install-git-hooks.sh` once so commits that touch `pubspec.yaml` also stage `AppVersion.xcconfig`).

After **git pull**, if `pubspec.yaml` or `pubspec.lock` changed (new packages, version bumps), refresh dependencies before archiving:

```bash
cd promoter_admin
flutter pub get
flutter build ios --config-only
```

If Xcode still reports **Invalid depfile** or **Couldn't resolve the package**, run `flutter clean`, then `flutter pub get` and `flutter build ios --config-only` again.

Confirm an archive shows **1.0.4 (16)** (or whatever is in `pubspec.yaml`).

## Features

| Feature | Status |
|---------|--------|
| Multi-festival registry + Settings (Testing/Production links, venues, access) | Done |
| Load festival data from Testing/Production links → Artists / Schedule / Description map URLs | Done |
| Connect Dropbox (PKCE, local callback) | Done |
| File-access gating (Artists / Schedule / Descriptions viewable; map write gated) | Done |
| Create festival (setup link, paste links, or bootstrap Dropbox) | Done |
| Export / import festival setup package (optional reports/alerts) | Done |
| Artists list + add/edit (Discover; optional city/state; inline description) | Done |
| Schedule entry / view / stats (local staging + background Dropbox sync) | Done |
| Default event types: Show, Clinic, Meet and Greet, Special Event, Unofficial Event | Done |
| Descriptions list (Create Description / Attach Link / Edit / Delete; date cache bump) | Done |
| Publish Testing → Production (scoped by write access) | Done |
| Local File Mode (desktop; map local CSV paths when not using Dropbox) | Done |

See [the admin guide — Appendix: Local File Mode](../docs/admin/guide.md#appendix-local-file-mode-most-users-can-skip) for operator documentation (most users can skip).

## Dropbox console (one-time)

This app uses app key `ug24jfmymp185wi` (same family as the Flask tool). Add
**both** redirect URIs on the Dropbox app settings page:

```text
http://127.0.0.1:53682/oauth/dropbox/callback
omfadmin://oauth/dropbox/callback
```

- Desktop (Mac/Windows) uses the localhost URI.
- iPhone/iPad uses `omfadmin://…` so the system auth sheet can dismiss and return
  to the app (Safari + localhost hangs because iOS suspends the app).

Also ensure scopes include: `account_info.read`, `files.content.read`,
`files.content.write`, `files.metadata.read`, `sharing.read`, `sharing.write`.

After changing scopes in the Dropbox developer console, users must
**Disconnect** and **Connect Dropbox** again so a new token is issued.

## How to use

1. **Settings** — Connect Dropbox if needed; **Add New Festival** (setup link, paste
   links, or create from scratch) or **Export festival setup…** for helpers; then
   **Load festival data** when refreshing file URLs. Your app developer may ask you
   to copy Testing/Production links back to them.
2. **Artists** — Discover from Metal Archives, Bandcamp, and MusicBrainz; save to the Testing
   lineup. Optional **Add description** writes the file (and updates the map when
   you have description write access). See [Bandcamp lookup](#bandcamp-lookup).
3. **Schedule** — add events quickly; saves go to a local staging file and sync to
   Dropbox in the background (View shows Pending vs Synced). Event types always
   include Show, Clinic, Meet and Greet, Special Event, and Unofficial Event;
   festival-specific types can be added in Settings. Non-band events can include
   a description (schedule-only path for non-artist titles).
4. **Descriptions** — alphabetical artist list. Missing entries are greyed with
   **Create Description** / **Attach Link** (link only with map write).
   Mapped rows get **Edit** / **Delete**. Edit bumps the cache date (`-1`, `-2`
   same day). Without map write you can still create files and copy the share link.
5. **Publish** — preview counts, confirm, then copy Testing → Production.

## Config storage

On **macOS / iPad**, festival config and Dropbox auth sync via iCloud Documents
when iCloud is **configured** on the device (signed into iCloud and this app’s
Documents container is available):

```text
iCloud.com.rdorn.open-metal-fest-admin
  Documents/OpenMetalFestAdmin/festival_registry.json
  Documents/OpenMetalFestAdmin/dropbox_auth.json
```

If iCloud is not set up on the device, the same files live only under local
Application Support (`…/OpenMetalFestAdmin/`). A local mirror is also kept when
iCloud sync is enabled. Temporary network loss does not switch modes — ubiquity
writes still go to the container and sync later.

**Windows:** local-only — no iCloud.

## Bandcamp lookup

Discover starts Metal Archives, Bandcamp, and MusicBrainz together. One exact name fills the form. Several exact names open a chooser: Metal Archives, then Bandcamp, then MusicBrainz. A lower-priority row is dropped when it is the same Metal Archives band, or the same city and country when both sides have a city. An empty city does not match. A matching MusicBrainz id stays on the kept row.

Name match ignores case, accents, and punctuation. Extra words stay different, so Satan's Hallow is not Satan.

Bandcamp search is `POST https://bandcamp.com/api/bcsearch_public_api/1/autocomplete_elastic` with a Safari user agent. The artist page, then `/music` for the latest album, is a normal GET. The HTML search page is a bot challenge and is not used.

Genre walks the page tags, then the autocomplete tags, then `genre_name`. The first tag that contains a keyword wins, and the whole tag is kept. Order: death, thrash, doom, black, grind, sludge, stoner, metal, hardcore, pop, punk, rock, experimental, fusion. Grind, sludge, and stoner sit ahead of metal so a leading "Metal" tag does not hide them. Hardcore sits after metal so "metalcore" beats a bare "hardcore". A list with no style word, including Soundtrack, is left blank.

The picture prefers a logo. Bandcamp's image is often album art.

- One exact Bandcamp fill asks TheAudioDB `search.php?s=` while the page loads. The logo is saved only when the returned artist name matches the filled band. Otherwise the Bandcamp image stays. The free key returns one artist, so this runs only for that single fill.
- If that one row already has a MusicBrainz id, `artist-mb.php` is tried first (`strArtistLogo`, then `strArtistClearart`). A miss falls through to the name search.
- A pick from several same-name bands does not search TheAudioDB by name. The Bandcamp picture stays unless that row's MusicBrainz id already produced a logo on the card.
- A MusicBrainz fill still asks TheAudioDB by id, then Cover Art Archive.
- A chooser row waits for that TheAudioDB logo before it browses MusicBrainz for album art. A found logo skips the MusicBrainz browse.

MusicBrainz does not hold the chooser when Metal Archives or Bandcamp already has several rows. It retries in the background: three tries, honoring `Retry-After`, otherwise 5 seconds and then 10. The search asks for 25 artists. A cancelled search is not sent. One clear band fills immediately and stops that poll.

Bandcamp and TheAudioDB use Dart HTTP on Mac, Windows, and iOS. They do not use the Metal Archives web view or the Windows system client. A TheAudioDB failure is discarded, so a certificate error looks like "no logo" and the Bandcamp image remains. A Bandcamp failure is shown on the status line.

## Windows builds (GitHub Actions)

You cannot compile Windows on a Mac. Use the **Promoter Admin Windows** workflow:

1. Push `promoter_admin/windows/` and `.github/workflows/promoter-admin-windows.yml`
   (must be on the default branch, `master`, for the Actions UI to list it).
2. GitHub → **Actions** → **Promoter Admin Windows** → **Run workflow**.
3. When the run finishes, open the run → **Artifacts** → download **omf-admin-windows**.
4. Unzip and run the `.exe` **from inside that folder** (DLLs must stay next to the exe).

### Xcode one-time setup

1. Apple Developer → Identifiers → enable **iCloud** + Containers for
   `com.rdorn.open-metal-fest-admin`
2. Create container `iCloud.com.rdorn.open-metal-fest-admin` if missing
3. In Xcode (macOS + iOS targets) → Signing & Capabilities → **iCloud** →
   iCloud Documents → select that container
4. First Mac launch migrates existing Application Support config into iCloud
