---
layout: default
title: Admin user guide
description: Day-to-day help for staff and volunteers.
meta_description: Day-to-day guide for Open Metal Fest Admin on Mac, Windows, iPhone, and iPad. Edit the lineup and schedule, then publish so attendees see the changes.
permalink: /admin/guide/
---

# Open Metal Fest Admin — User Guide

For official festival staff **and unofficial volunteers**.

- [Getting started](#getting-started)
- [Adding and editing artists](#artists)
- [Managing descriptions](#descriptions)
- [Managing schedules](#schedule)
- [Viewing statistics](#stats-reports)
- [Publishing changes](#publish-testing--what-fans-see)
- [Sending alerts](#send-alert-broadcast-message)
- [Troubleshooting](#troubleshooting)
- [Advanced configuration](#advanced-configuration)

You use **your own Dropbox account**. Either you already own the festival’s Dropbox files, or — more often — someone shares **edit access** to the files you need. After you connect Dropbox and import a festival config, use **Request access** to email the festival administrator with your Dropbox account ID. After they grant access, **accept the invite in Dropbox**, then click **Refresh file access** in the admin app. There is no shared festival password.

Someone who releases or maintains the festival apps will usually give you either a **single festival setup link**, or the **Testing** and **Production** links for first-time setup. After that, settings rarely change. Most people spend their time on artists, descriptions, schedule, and — if authorized — publishing and notifications.

---

## Install (download the app)


| Platform    | Where to get it                                                                                                                    |
| ----------- | ---------------------------------------------------------------------------------------------------------------------------------- |
| **Mac**     | [omf-admin-macos](https://github.com/rondorn/70K-Bands/releases/tag/omf-admin-macos) → download the zip under **Assets** |
| **Windows** | [omf-admin-windows](https://github.com/rondorn/70K-Bands/releases/tag/omf-admin-windows) → download the zip under **Assets** |
| **iPhone / iPad** | [Open Metal Fest Admin on the App Store](https://apps.apple.com/app/id6789985931) |


**Mac:** Unzip, drag **Open Metal Fest Admin** into **Applications**, then open it. The first time, macOS may ask to confirm a download from the internet — choose **Open**.

**Windows:** Unzip and run the main `.exe` **from inside that folder** (keep the other files next to it). If SmartScreen warns you, choose **More info** → **Run anyway** when you trust the download.

**iPhone / iPad:** Install [Open Metal Fest Admin](https://apps.apple.com/app/id6789985931) from the App Store.

You do **not** need to install anything else. After the app opens, continue with [Getting started](#getting-started) (Connect Dropbox, then join with a setup link or enter Testing/Production links).

When a newer version is available, update the same way you installed (Releases zip for Mac/Windows, App Store for iPhone and iPad). Festival settings and your Dropbox sign-in are stored separately — updating the app does **not** wipe them. You do not need to re-enter Testing/Production links or sign in to Dropbox again after a normal update.

**Mac, iPhone, and iPad together:** If the devices use the same Apple ID with iCloud, festival settings and your Dropbox connection can sync between them automatically.

---

## What this app is for


| Area             | In plain terms                                                                                                                                                           |
| ---------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| **Settings**     | One-time (or rare) festival setup: Dropbox login, Testing/Production links, optional announcement folder.                                                                |
| **Artists**      | Build and edit the Testing lineup: add, change, or remove bands; add or edit band descriptions; export an HTML logo lineup.                                              |
| **Descriptions** | Write or update the text fans read about a band (usually done when you add the band; you can also fix or add them later).                                                |
| **Schedule**     | Enter shows and other events; browse the event list; preview the running-order layout; see simple stats; export PDF/HTML running order or a QR poster (official admins). |
| **Reports**      | View festival app usage stats (band rankings, countries, platforms, and more) when your festival sets up a reports folder.                                               |
| **Publish**      | When Testing looks right, push your changes so most fans see them in Production. New bands can trigger a push notification.                                              |
| **Send alert**   | Optional: type a message and send it to **everyone** who uses that festival’s app.                                                                                       |


---

## Testing vs Production (the one idea to learn)

**Testing** is a safe place to make and verify changes before attendees see them. You edit Testing in this admin app every day; mistakes stay off the public festival experience until you (or someone authorized) choose to Publish.

**Production** is what most fans see by default when they open the festival app.


|                      | Testing                                                                          | Production                                 |
| -------------------- | -------------------------------------------------------------------------------- | ------------------------------------------ |
| **Who sees it**      | People with access to Testing (often via Advanced → Testing; can be locked down) | Most attendees                             |
| **What you do here** | Add/edit artists, descriptions, schedule                                         | Live lineup and schedule after Publish     |
| **Risk**             | Low — experiment and fix freely                                                  | Higher — fans see it; hard to undo quickly |


**Shared files (intentional):** Some festivals (for example when an automated feed writes the lineup) point Testing **artists** at the same Dropbox file as Production. That is allowed: edits are live, and Publish skips copying artists. **Description map** may be shared or separate. **Schedule** is usually a separate Testing file that you copy on Publish (see [Publish](#publish-testing--what-fans-see)). Shared schedule feeds may be supported later; **for now** the app still requires separate Testing and Production schedule files. Festival owners can switch share/separate for artists and description map under Settings → **Data files** → **Testing vs Production files**.

Before you Publish, read the preview on the **Publish** screen. That is the check. You do not need to open the fan app first.

### Confidential testing files (promoters)

Use this when you need to enter bands or the schedule **before** they are announced, and you do not want volunteers or the fan app to see that work yet.

If you can edit the Testing link, Settings → **Data files** has a checkbox **Confidential testing files**. Check it, then **Save configuration**. You need to be connected to Dropbox. The box is only on your own festival setup. It is not included when you send a setup link to helpers, so volunteers keep working on the normal Testing files.

While the box is on:

- Your edits to artists, the schedule, and descriptions stay in a private copy.
- The first time, that copy starts as a copy of today’s Testing data. After that, your private work is kept.
- Volunteers, and anyone using **Advanced → Testing** in the fan app, still see the normal Testing data. They do not see your private edits.
- When you **Publish**, those private edits go to Testing **and** Production at the same time. After that, volunteers and fans can see them. Most attendees still see Production.

Settings tells you when you are editing the private copies. If you do not see the checkbox, you are on the normal Testing files — that is expected for volunteers.

**Who can see Testing in the fan app?** By default, Advanced → Testing can expose Testing data to anyone who finds that switch. For a volunteer-run festival that only works from **already public** info, that is usually fine. If a promoter wants to enter data **before** bands are announced and is concerned that Advanced could be a back door into unannounced lineup info, that can be locked down easily: set access rights so the fan app **cannot see Testing data at all**. Ask your festival contact / app maintainer if you need that tightened.

If a button is missing or grayed out (for example you can view Artists but not Add), your Dropbox account doesn’t have edit rights on that part — use **Request access** to email the person who manages the festival Dropbox. The message includes your Dropbox account ID. After they grant access, accept the invite in Dropbox, then click **Refresh file access** in Settings.

---

## Getting started

1. [Install the app](#install-download-the-app) if you don’t have it yet.
2. Open the admin app. First screen: **[Connect Dropbox](#connecting-dropbox)** with a Dropbox account **you own and can sign into**. Do not ask anyone for their Dropbox password.
3. Choose how to set up the festival:
   - **Join an existing festival** — paste the **single setup link** they sent you (most common for helpers).
   - **Set up with festival links** — paste Testing and Production links yourself (Reports / Alerts optional).
   - **Create a brand-new festival** — owners/maintainers only, when bootstrapping Dropbox for a new app.
4. If you do not have write access yet, click **Request access**. The app opens an email to the festival administrator with your Dropbox account ID. Send that email so they can grant edit rights in Dropbox.
5. After the administrator grants access, open Dropbox and **accept** the new share or invite. The admin app cannot see the new rights until you accept them in Dropbox.
6. Return to the admin app, open Settings → **File access**, and click **Refresh file access**. Add / Edit / Delete stay locked until that refresh sees the accepted access.
7. You’re in. Work under **Artists**, **Descriptions**, and **Schedule** as needed. Use **Load festival data** on Settings if file URLs need a refresh.

You can keep several festivals in the app (for example 70K and MDF) and switch them under Settings → **Festival**. Owners with master-folder write access can **Export festival setup…** (saves to Dropbox and copies the link) for helpers.

(Rare) On Mac/Windows first launch there is also **Use files on this computer only** — almost nobody needs this. Use it only if your festival **chooses not to use Dropbox** or **can no longer use Dropbox**. Details: [Appendix: Local File Mode](#appendix-local-file-mode-most-users-can-skip).

---

## Settings (leave alone most of the time)

**Nav:** CONFIG → **Settings**

![Festival Configuration — Settings]({{ '/assets/images/user-guide/settings.png' | relative_url }})

If you joined with a **festival setup link** (import), Settings is usually already filled in — you can **skip this section** and go straight to Artists, Descriptions, or Schedule. Open Settings only when something needs a change (for example Refresh file access, a new festival, or an updated setup link).

Otherwise you’ll mainly use Settings once:

- **Festival** — which festival you’re working on; add, export, or delete a saved festival config.  
  - **Add New Festival** — same three choices as first launch (setup link, paste links, or create from scratch).  
  - **Export festival setup…** — (requires write access to the master pointer folder) saves the setup JSON to Dropbox next to the Testing/Production pointer files and **copies the share link to the clipboard**. The file includes your Dropbox email so helpers can request write access. Optionally include the **Reports** folder link, the **Alerts** folder link, or both.  
  - **Update from setup link…** — paste a setup link to refresh **this** festival’s configuration (keeps the same festival entry). Reports/Alerts change only if the file includes them.  
- **Festival name** — label in the header.  
- **Dropbox connection** — sign in with your personal account (see [Connecting Dropbox](#connecting-dropbox)).  
- **Testing link** / **Production link** — the URLs you were given (or that came from a setup import).  
- **Reports folder** — optional Dropbox folder where HTML stats reports are stored (see [Stats reports](#stats-reports)). Only people with access to this folder see **Reports** in the sidebar.  
- **Alert folder** — only if your festival uses push announcements (optional). **Create alert folder on Dropbox** appears when you’re connected and the field is empty.  
- **Festival logo** — optional image URL; a preview appears as you paste the link. Used on exported running-order pages. Dropbox links you paste with `dl=0` are shown and saved as `raw=1` automatically.  
- **Data files** — the artists, schedule, and description files the app is using. Festival owners also see **Confidential testing files** (private working copies — see [Confidential testing files](#confidential-testing-files-promoters)), **Testing vs Production files** (share or separate artists / descriptions), and **Add new year…**. Volunteers do not see the confidential checkbox.  
- **File access** — what you can edit (Artists, Schedule, Descriptions) and whether **Reports** is shown. **Request access** next to **Refresh file access** opens an email to the festival administrator with your Dropbox account ID, including when you need more access than you have now. After they grant access, accept the invite in Dropbox, then click **Refresh file access**. The new rights do not appear in the app until both of those steps are done. Uncheck a row if detection is wrong or you don’t use that area. **Reports** is based on write access to the reports folder.  
- **Folder access** — (festival owners) invite collaborators by Dropbox account ID to specific Dropbox folders (artists, schedule, descriptions, alerts, reports, or master pointer files). After you send the invite, the helper must accept it in Dropbox, then click **Refresh file access** in their admin app.  
- **Lineup options** — **Use city/state fields** for festivals that track local artist location.  
- **Venues / Days / Dates / Date rollover / Event types** — lists Schedule Entry uses (filled from a setup import, or once by Load when empty). You can still edit these lists here. While adding an artist, **Edit days** next to **Day** is usually faster. While entering the schedule, **Edit locations** and **Edit days** on the entry form are usually faster. Saving those editors updates these Settings lists.  
- **Days and Dates** — each **Day Label** sits beside its Date, same as **Edit days** on Artists and Schedule Entry. If the list is empty, enter the first Day Label and Date, then **Add Day**. After that, **Add Day before** or **Add Day after** fills the next Date for you. Changing a Date moves the other Dates so they stay consecutive. The last Date is the overnight date after the final Day. Older lists that have one Date per Day get that overnight Date added automatically. Then **Save configuration**. **Date rollover** is a picklist from **00:00** to **11:00**, one hour at a time (default **08:00**). Times before that cutoff still count as the previous festival day. On Schedule Entry, **Date** is shown from **Day** and start time; you pick **Day**, and Date follows.  
- **Load festival data** — pull Testing/Production file URLs and fill empty Venues / Days / Dates / Event types from Production. Existing lists are kept (not overwritten).  
- **Save configuration** — saves your local settings. The button stays dim until something changed; a reminder appears when you have unsaved edits. Changing Venues / Days / Dates / Event types refreshes Schedule Entry menus.  
- **Publish to Production…** — shortcut to the Publish screen (same as CONFIG → **Publish**).  
- **Local File Mode** *(Mac/Windows only; almost never needed)* — small button on the right of the button row. Skips Dropbox and uses files on this computer instead. Publishing stays outside the app. **Most festivals ignore this.** Full details: [Appendix: Local File Mode](#appendix-local-file-mode-most-users-can-skip).  
- **App version** — small text under the buttons (for example `Open Metal Fest Admin · Version 1.0.6 (3)`). Use it to confirm you’re on the build your festival contact asked for.

### Connecting Dropbox

The app never asks for a festival password. You sign in with **your own Dropbox account** — one you own and can sign into. After the festival config is imported, **Request access** emails the primary festival administrator with this account’s Dropbox ID so they can grant write access. After they grant it, accept the invite in Dropbox, then click **Refresh file access**.

On first launch, Connect Dropbox is the **first** screen (before festival setup).

1. Click **Connect Dropbox** (first-launch screen or Settings).
2. **Mac or Windows:** your web browser opens the Dropbox sign-in page. Sign in, approve access, then close the browser tab when it says you’re connected. Return to the app.
3. **iPhone or iPad:** a sign-in sheet opens inside the app. Complete sign-in there — you stay in the app the whole time.
4. The app shows **Connected: [your@email.com](mailto:your@email.com)** (or your Dropbox name).

You stay signed in between sessions. Use **Disconnect** only if you need to switch to a different Dropbox account, then **Connect Dropbox** again.

If saves suddenly fail or the app says you’re not connected, try **Disconnect** → **Connect Dropbox** once. If Dropbox permissions were changed on the developer side, your festival contact may ask everyone to reconnect.

**File access** (below the links) shows whether Dropbox recognizes **write** access on artists, schedule, and description map files. That controls which Add / Edit / Publish actions appear — not whether you’re signed in.

---

## Artists

**Nav:** ARTISTS → **Artists**

### Browse

See the Testing lineup (band, country, genre, day, noteworthy). Use **Refresh** if someone else changed Dropbox data.

![Artists — Testing lineup]({{ '/assets/images/user-guide/artists-list.png' | relative_url }})

### Add a band

**Discover** automatically looks up information from Metal Archives, Bandcamp, and MusicBrainz, so you usually don’t have to type anything except the band name. That is the normal way to add artists (the **Discover** button sits under **Artist name**).

1. **Add artist**.
2. Type the **band name** and click **Discover**.
3. If fields fill in automatically, **check that it’s the right band**. Discover writes the name with a capital letter at the start of each word, so `ABSOLUTE DARKNESS` becomes `Absolute Darkness`. Change the name afterward if the band uses a different spelling.
4. If several bands share that name, a window lists the Metal Archives, Bandcamp, and MusicBrainz matches with logo, city, country, and genre. Metal Archives is listed first, then Bandcamp, then MusicBrainz. Pick the booked band, or **None of the above** and fill the form yourself. A spinner on a row means the logo is still being looked up. **No logo** appears only after that lookup finishes.
5. If you get **no usable results**, ask the band for details or do public research and fill the form yourself.
6. Review every field. You may **edit, replace, clear, or add** any detail whenever you think it needs fixing (name, links, country, genre, day, noteworthy, and so on). Discover is a starting point, not the final word. If you change the band name, click **Discover** again. The old Metal Archives and MusicBrainz links are cleared so the new name is looked up.
7. Optional — at the **bottom** of the form, check **Add description** and write the band blurb (see [Descriptions while you add or edit a band](#descriptions-while-you-add-or-edit-a-band)).
8. **Save to Testing**. If that band name is already in the lineup, the save is blocked. Edit the existing artist instead of adding a second record with the same name.

Saves are applied locally right away, then uploaded to Dropbox in the background. If sync is still running, the header badge may say **…still saving to Testing…** — wait for that to clear before you **Publish** (see [Do I need to Publish?](#do-i-need-to-publish)).

![Add Artist — Discover and fields]({{ '/assets/images/user-guide/artists-add.png' | relative_url }})

Discover will not guess when several bands share a name. Pick one in that window, or choose none of them.

### How Discover uses the three sources

Discover searches three sites for the band name. **Metal Archives** is the primary source, **Bandcamp** is second, and **MusicBrainz** is third.

The three sites are searched to find the band. After one match is used, that one source writes the artist details. Discover does not take some fields from one site and other fields from another. If the chosen listing is missing a detail, that field stays blank for you to fill in.

Metal Archives is usually the most complete listing for a metal band. A Metal Archives match can fill in the name, logo, country, city, genre, latest album, official site, and the Metal Archives page. Bandcamp helps find newer and underground bands that may not yet be listed on Metal Archives. MusicBrainz can still identify a band when the other two sites have no match. Discover tries to use a band logo rather than album artwork.

If only one band matches, Discover fills in the form from that source. If several bands share the name, a window lists the matches. Each row shows the source, logo, city, country, and genre so you can choose the booked band. Metal Archives matches appear first, then Bandcamp, then MusicBrainz. If the same band is listed on more than one site, Discover keeps the higher-priority listing.

Discover also fills YouTube and Wikipedia with search links for the band name. Treat those links as a starting point and confirm they point at the right band.

Always review the information before saving, particularly when multiple bands share the same name. You can correct or replace any information Discover provides. Discover does not write the band description or choose the festival day.

### Edit or remove a band

- **Edit** — change lineup details (name, links, country, genre, Day, and so on). At the **bottom** of the same form you can add or change the band blurb (see below). When you’re done, **Save changes**.
- **Delete** — remove the band from the Testing lineup (confirm first). That does not by itself send a “removed” notification to fans.

### Day (optional)

Use **Day** when you know which festival day a band is tied to and there is **no full schedule** for them yet (or for lineup-only festivals). Fans can filter by these values in the app.

Choose from the same **Days** list used for Schedule Entry — for example `Pre`, `Day 1`, `Day 2`, `Post`, or a date such as `11/13`. Leave blank if you do not know yet.

If a band plays more than one day (for example pre-fest and the main festival), use **+** next to Day to add another choice. Duplicates are not allowed. The lineup stores multiple days as `Day 1;Day 2` (apps show them as `Day 1, Day 2`).

If the Day menu is empty, or a Day Label or Date needs to change, click **Edit days** next to **Day**. That opens the same Day/Date editor as Schedule Entry. Each **Day Label** sits beside its Date. Add a Day, delete a Day, or change one Date so the other Dates stay consecutive. Click **Save**. The Day menu updates, and Settings keeps the same lists. You can also edit those lists in **Settings → Days and Dates**.

**Tips**

- Prefer **Day 1 / Day 2 / …** for official festival days. Some sets start after midnight; a plain calendar date can put a 1:00 AM set and a 3:00 PM set on the “same day” when they belong on different festival days.
- Use **`Pre`** for an official pre-show (especially if it is the only one).
- Prefer a **date** for unofficial shows, especially multi-day activity before the festival.

#### Descriptions while you add or edit a band

Scroll to the **bottom** of the add/edit form — after **Day**, before **Save**. You don’t have to open **Descriptions** unless you prefer that screen.

| Situation | What you see | What to do |
| --- | --- | --- |
| **No description yet** | Checkbox **Add description** (off by default) | Check it, type the blurb, then save. |
| **Band already has a description** | Checkbox **Description** (on by default; text loads in) | Edit the text if needed, then **Save changes**. Uncheck **Description** if you only want to update other artist fields and leave the blurb alone. |

**When you save**

- If Settings → **File access** shows **write** on **Descriptions**, a **new or changed** blurb is saved automatically (same text as on the **Descriptions** screen). Fans pick it up after Publish, the same as other Testing changes.
- If you open a description and save **without changing the words**, nothing is written for that description. The rest of the artist form can still save.
- If you **don’t** have Descriptions write access:
  - **Add description** still works for a **new** blurb — the app saves the file and shows a **Copy URL** link to send to whoever maintains the description list.
  - Changing an **existing** description needs Descriptions write access. Uncheck **Description** before saving if you only need to update the artist row.

To change which Dropbox file a band’s description points to, use **Descriptions** → **Edit** → **Edit description link** (not available on the artist form).

### Export the lineup

Use this when you want a simple **logo grid** of the Testing lineup (for a web page, social post layout, or sharing with staff).

On **Artists**, choose **Export…** (on-screen button — there is no app File-menu export).

1. Choose **Color** or **Black & white**.
2. Save the HTML file wherever you like.
3. Open the file in a browser to preview or share it.

**What you get**

- One page of band logos, **four across**.
- A count at the top (for example `61 bands`).
- **Hover** a logo to see the band name.
- **Click** a logo to open that band’s official site (when **Official site** is filled in for the artist).
- If a band has no logo yet, the name is shown in that slot instead.

If you’ve configured a **Festival logo** under Settings, it appears at the top of the page.

---

## Stats reports

**Nav:** REPORTS → **View** (only if your festival configured a reports folder and you have access)

Some festivals generate HTML **stats dashboards** from app usage data (band rankings, countries, platforms, daily usage, and similar). The admin app can **view** those reports — it does not create or edit them here.

### One-time setup (Settings)

Your festival contact or app maintainer will tell you the Dropbox **folder link** where report HTML files live (for example a shared `70K_Reports` folder).

1. **CONFIG → Settings**
2. Paste that link into **Reports folder** (a Dropbox shared-folder URL).
3. **Connect Dropbox** if you aren’t already.
4. **Load festival data**, then **Save configuration**.

Under **Data files**, **Stats reports** should eventually show *End-user report loaded — open Reports in the sidebar*. If it says *Not found yet*, the folder may be empty or reports for the current event year haven’t been generated yet — ask your festival contact.

**Who can see Reports?** The app shows **Reports** in the sidebar only when:

- A **Reports folder** URL is saved, and  
- Dropbox confirms you have **write access** to that folder (same idea as other file access — your festival contact grants the folder to your Dropbox account ID).

You don’t need write access to change report files; it is only used to decide who may open the viewer. If **Reports** is missing, ask for share access to the reports folder, accept the invite in Dropbox, then **Refresh file access** in Settings.

Festival owners who own the reports Dropbox folder also see **Grant Reports Access Rights** under **Folder access** in Settings — same invite/revoke controls as artists, schedule, descriptions, and alerts.

### Viewing reports

The HTML files in the reports folder are **regenerated twice a day** from live app data. This is the same compilation as the public [App Stats]({{ '/stats/' | relative_url }}) page. Twice a day keeps the project on Firebase’s free tier. What you see is always a snapshot — use **↻** if you want the latest copy from Dropbox right now.

1. Open **REPORTS → View**.
2. The **end-user report (English)** opens by default — the same English dashboard fans can see in the festival app.
3. If you’re allowed the admin view, tap **Full report** for extra detail (more tabs and breakdowns). Use **End-user report** to switch back.
4. Tap **↻** (refresh) to rescan the reports folder and reload after new HTML files appear on Dropbox.

The report opens inside the app. Reports are read-only here — updating stats is done outside the app by whoever maintains the festival data.

---

## Descriptions

**Nav:** DESCRIPTIONS → **Descriptions**

This screen lists **every artist** and whether they already have a fan-facing blurb. It also lists descriptions for schedule events that are not bands (see below). Use it when you want to scan the whole festival at once, or when you need **Attach Link** / **Delete** / **Import from Dropbox folder** (those aren’t on the artist form).

You can write or change the same blurbs **on the artist add/edit form** instead (see [Descriptions while you add or edit a band](#descriptions-while-you-add-or-edit-a-band)). Event descriptions are edited on **Schedule** as well. Pick whichever screen fits your task.

**Status on each row**

- **On map** — this write-up is in use. That includes bands, and also Special Events, Unofficial Events, and Cruiser / Cruise Organized events. Those events have their own description, under the event title, even though they are not bands on the lineup.
- **On map (not in lineup)** — this write-up does not match a current band or one of those events. That is the hint that it may be safe to delete.
- No description yet — **Create Description**.

**Saving an existing description**

- Change the words and save: the write-up is updated.
- Save again with the **same** words: nothing is changed. The app says there were no description changes.
- Change the Dropbox link and save: the band points at the new file. Saving the same link does not change anything.

**When this list is handy**

- See who still needs a write-up  
- **Attach Link** — a description file already exists on Dropbox; connect it to the right band *(Descriptions write access in Settings)*  
- **Import from Dropbox folder** — connect many existing `.txt` files at once *(Descriptions write access)*  
- **Delete** — remove a band’s description from the festival list *(Descriptions write access)*  
- Work straight down the lineup fixing text

**Buttons on each row**

- **Create Description** — write new text for an artist who doesn’t have one yet  
- **Attach Link** — hook up an existing Dropbox description file to a band *(Descriptions write access)*  
- **Edit** / **Delete** — change or remove a description *(Descriptions write access)*

When you **Edit** here, choose **Edit description text** (rewrite the blurb) or **Edit description link** (point fans at a different Dropbox file). The artist form only edits the text — use this screen to change the link.

![Create Description]({{ '/assets/images/user-guide/descriptions-create.png' | relative_url }})

### Import many descriptions from a Dropbox folder

Use this when the write-ups already live in Dropbox as `.txt` files and you want to attach them to the lineup in one step. The files stay where they are — the app only links them.

1. Connect Dropbox, and make sure Settings → **File access** shows **write** on **Descriptions**.  
2. On the Descriptions list, click **Import from Dropbox folder**.  
3. Paste a Dropbox **folder** link (the folder that contains the `.txt` files).  
4. Leave **Override existing** unchecked unless you want to replace links that are already on the list.  
5. Click **Import**.

A file named `Lathe.txt` is attached to the lineup band **Lathe**. Spaces in a band name become underscores in the file name (`Arch Enemy` → `Arch_Enemy.txt`). Names are not case-sensitive.

Files that don’t match a current Testing lineup band are skipped. If a band matches more than one file, or shows up more than once in the lineup, that band is skipped and listed in the result so you can clean up and import again.

### If Descriptions is locked for you

Settings → **File access** may show **write** on **Artists** but not on **Descriptions**. That is normal when one person owns the lineup and another owns the write-ups.

- You can still use **Create Description** on this list, or **Add description** on the artist form — the app saves your text and shows a **Copy URL** link. Send that to whoever maintains the description list.  
- **Edit**, **Delete**, **Attach Link**, and **Import from Dropbox folder** stay unavailable until your festival contact grants **edit** access on the description file to your Dropbox account ID, you accept that invite in Dropbox, then you **Refresh file access** in Settings. On the artist form, uncheck **Description** if you need to save artist-only changes without Descriptions write access.

---

## Schedule

**Nav:** SCHEDULE → **Entry** (if you can edit) · **View** · **Stats** · **Preview**

Common event types: **Show**, **Clinic**, **Meet and Greet**, **Special Event**, **Unofficial Event** (festivals can add more).

Saves are applied locally right away, then uploaded to Dropbox in the background. On **View**, look for **Pending** / **Synced**; use **Sync now** or **Retry sync** if something stuck. The header badge also shows **…still saving to Testing…** while any artists, schedule, or description-map save is still uploading.

### Shows and band events

Pick a **Band Name** from the Testing lineup, then venue, **Day**, start/end (or length), and optional **Notes**. **Length** presets include **30**, 45, 60, and 90 minutes (shows must be at least 30 minutes unless you skip validation). **Date** is shown from the Days/Dates order and Date rollover when you pick **Day** or change start time. Pick **Day**; Date follows. The form remembers your last choices so you can enter several sets in a row. **Edit last entry** if you need a quick correction.

If validation complains but you’re sure the times are right, you can skip the check when that option is shown.

![Schedule Entry]({{ '/assets/images/user-guide/schedule-entry.png' | relative_url }})

### Add a location or Day while entering the schedule

Stay on Schedule Entry when a menu is missing a value. Locations and Days are edited separately.

**A stage or room is missing**

1. Next to **Venue**, click **Edit locations**.
2. Type the location name and click **Add**.
3. Delete a location you no longer use.
4. Click **Save**. The Venue menu updates, and Settings keeps the same list.

**A Day is missing, or the Dates are wrong**

1. Next to **Day**, click **Edit days**.
2. Each **Day Label** sits beside its Date. The last Date is the overnight date after the final Day.
3. To add a Day, type the **Day Label**, then click **Add Day before** or **Add Day after**. The Date is filled in so the festival days stay in calendar order. If this is the first Day, also enter that Day’s Date as `M/D/YYYY`.
4. If the Dates have the wrong year, change one Date. The other Dates move by the same amount so they stay consecutive.
5. Delete a Day you no longer need. The Dates close up around it.
6. Click **Save**. The Day menu updates, Date follows the Day you pick, and Settings keeps the same lists.

Already saved shows keep the location and Day they were stored with. Open an event and pick the right **Day** if a list change left an old value behind. Date updates from that Day and the start time.

You can still edit the same lists in **Settings**. Use Schedule Entry when you are already adding shows.

### Special Events and Unofficial Events

These are **not** tied to a lineup band:

- Enter an **Event title** (this is the name fans see on the schedule, and the name of its description)  
- Pick **Event Type** (Special Event or Unofficial Event)  
- Optional **Image URL** — paste a Dropbox or web image link; a **preview** appears below the field so you can confirm it looks right. Dropbox `dl=0` links are shown and saved as `raw=1`.  
- **Description** — shown for these events (and for Cruiser / Cruise Organized). Opening the event loads the current write-up. It is saved only when you change the words. Saving the same words leaves the description as it was. A new write-up is created the first time you add one. Changing an existing one needs Descriptions write access, same as on Artists.  
- Then venue, **Day**, start/end (or length), and optional **Notes** as usual  
- **Special Event** = official non-band programming  
- **Unofficial Event** = fan meetups and similar (some festivals call this Cruiser Organized or Cruise Organized)

On the Descriptions list these show as **On map**, not **On map (not in lineup)**. They belong to the event, not to a band.

### View, Stats, and Preview

- **View** — full list; edit or delete if you have schedule rights  
- **Stats** — how many of each event type each artist has  
- **Preview** — see what the **HTML running order** will look like before you export or publish (see below)

![Schedule View]({{ '/assets/images/user-guide/schedule-view.png' | relative_url }})

### Preview the running order (before you export)

Use **Preview** when you want to double-check days, venues, and times against your source spreadsheet or PDF **without** saving a file yet.

**Nav:** SCHEDULE → **Preview**

1. Choose **Color** or **Black & white** (same choices as HTML export).
2. Turn event types on or off with the chips — **Show** and **Special Event** are selected by default, same as export.
3. Scroll through the layout inside the app and compare it to your source material. Change **Color** / **Black & white** or event-type filters anytime — the preview updates automatically.

Preview does **not** change your schedule data and does **not** publish anything — it is only for review.

### Export a running order or QR poster

On **Schedule → View**, choose **Export…** (on-screen button — there is no app File-menu export).

#### Who exports are for (important)

**PDF and HTML running orders** are meant for **official festival admins / promoters**. You may publish those as the festival’s **official** running order.

**Do not** circulate a running-order export as a public substitute if the festival already has an official PDF or web schedule. Unofficial volunteers should not compete with those materials.

**QR posters** help **app users who do not have internet access** load updated schedule information into the festival app. Official staff print a poster at the event (for example on the ship); fans scan the QR to import the schedule. The same tool covers small gaps (for example newly added **Clinics**) and major refreshes (for example a full **Storm Schedule**).

#### Running order (PDF or HTML)

1. Choose **PDF** (best for printing / posting as a handout) or **HTML** (best for a screen or web page).
2. Choose **Color** or **Black & white**. PDF starts in black-and-white; HTML starts in color.
3. Check which **event types** to include. **Show** and **Special Event** are selected by default. This only changes what goes into *this* file — it does not change your schedule data.
4. Save the exported file wherever you like.

Each festival **day** becomes one page (venues across the top, time running down the page). Late-night sets follow the same **Date rollover** rules as Schedule Entry.

In each event box, the **band or event name** appears first, with the **time underneath**. Very short slots may hide the time so the name still fits.

**PDF vs HTML in practice:** PDF is a standard printable letter page (one page per day). HTML is a wide, dark on-screen layout; busy days get a taller timeline so everything stays readable.

**Tip:** use **Preview** first if you want to check the HTML layout on screen before exporting.

#### QR poster (offline schedule update)

Some festivals (for example **70,000 Tons**) let you print a **letter-size QR poster** so people **without Wi‑Fi or cell data** can still load schedule changes into the app. That might be a few missing events (clinics, meet and greets) or an entire revised schedule after a disruption — whatever is in the Testing schedule you export.

The **QR poster** option appears in **Export…** only when your festival is set up for it. If you do not see it, your festival contact or app maintainer has not enabled QR schedule updates for that festival yet.

**What you get**

- A printable **PDF poster** with a **large schedule QR code** (the data fans scan inside the app).
- When enabled for your festival, a **small “Camera app” QR** at the top that helps people open the in-app scanner quickly.
- A short title you enter so the poster explains the update — for example **Clinic**, **Meet and Greet**, or **Storm Schedule** (default is “Schedule Update”).

**How to export**

1. On **Schedule → View**, choose **Export…**.
2. Choose **QR poster**.
3. Enter a **schedule update title** — this prints on the poster (default is “Schedule Update”).
4. Save the PDF and print it at **100% scale** (do not “fit to page” — shrinking can make the QR hard to scan).

**What goes into the QR**

- The **full Testing schedule** currently loaded in the app (not filtered by event type like PDF/HTML export).
- **Unofficial Event** and **Cruiser Organized** rows are left out on purpose.
- The artist **lineup must be loaded** — the app needs band names in lineup order to build the QR. If export is disabled or errors, try **Load festival data** on Settings first.

**What fans do with the poster**

1. Open the **70K Bands** app (or your festival’s app if it supports QR schedule import).
2. Go to **Preferences → Scan QR Code Schedule**.
3. Scan the **large schedule QR** on the poster (optional: scan the small Camera-app QR first if one is printed).

**PDF/HTML running order** — a timetable people can read on screen or on paper. **QR poster** — schedule data fans import into the app when they are offline.

#### Labels on running-order exports

- **Shows** and **Special Events** never get a type label (they’re the “normal” schedule look).
- If you export **only** Clinics, Meet and Greets, or Unofficial Events, the day header says that type in plural (for example **CLINICS** or **MEET & GREETS**) and individual boxes stay unlabeled.
- If you mix types (for example Shows + Clinics), Clinics / Meet and Greets / Unofficial Events get a small label on each event; Shows and Special Events stay unlabeled.
- Custom event types your festival added are included when checked, but they don’t get a special type label.

When you export a **single** event type, the suggested file name includes that type (for example `…-shows-running-order.pdf`). Mixed exports use a plain `…-running-order` name.

Bands that share the **same venue and exact time** (common for Meet and Greets) appear together in one block, with names separated by `/`. If two events at the same venue only partly overlap in time, they sit side by side so both stay visible.

#### Festival logo on exports

If you’ve configured a **Festival logo** under Settings, it appears automatically on exported schedules. If the image can’t be loaded when you export, you still get the schedule — just without the logo.

---

## Publish (Testing → what fans see)

**Nav:** CONFIG → **Publish** (or **Publish to Production…** on the Settings screen)

![Publish to Production]({{ '/assets/images/user-guide/publish.png' | relative_url }})

Publish copies selected **Testing** Dropbox files into their **Production** counterparts so most attendees see your latest work. Until you Publish, fans keep the previous Production version — Testing is your staging area (see [Testing vs Production](#testing-vs-production-the-one-idea-to-learn)).

With **Confidential testing files** on, your day-to-day edits stay private. Publish sends them to Testing **and** Production together. The button reads **Publish to Testing and Production**. Volunteers and the fan app do not see that work until you publish. See [Confidential testing files](#confidential-testing-files-promoters).

Only people with edit rights on Artists, Schedule, and/or Descriptions can publish. Each run only touches the data types you’re allowed to edit.

**When to Publish:** Publish whenever you are ready to **release your Testing data for public use** — when the artists, schedule, or descriptions you have saved and checked in Testing should become what most fans see in Production. You do not need everything done at once; many festivals publish in stages (bands as they are announced, descriptions when ready, schedule when it is finalized).

### What gets copied?

Publish replaces whole CSV files on Dropbox **in place** (share links stay the same):


| Data                | What happens                                                                                   |
| ------------------- | ---------------------------------------------------------------------------------------------- |
| **Artists**         | Testing lineup → Production lineup                                                             |
| **Schedule**        | Testing schedule → Production schedule                                                         |
| **Description map** | Testing description list → Production description list (which write-up belongs to each band or event) |

With **Confidential testing files** on, Publish uses your private copies, and it also updates the normal Testing files so volunteers see the same thing.


The Publish preview shows row counts and, when something really changed, **What will change in Production** (adds, removes, edits). Trust that list and the header badge — counts can match when rows were edited in place.

Publish does **not** rewrite each band or event write-up. Those are saved when you change the words on Artists, Descriptions, or Schedule.

### What does *not* get copied?

- **Artists** or **description map** when Testing and Production already use the **same** Dropbox file — Publish skips them (see below)  
- **Schedule** when Testing and Production point at the same file — **today** Publish is **blocked**; shared schedule feeds may be supported later  
- Anything not **saved to Testing** yet (including work still **saving to Testing…** in the header)  
- Admin **Settings** stored only in the app (festival name, venues/days/dates, links) — not a normal Publish  
- Testing and Production **pointer** files themselves (except a special **new festival year** setup — ask your app maintainer)

### Shared artists (or description map)

Some festivals point Testing **artists** (and sometimes the **description map**) at the **same** Dropbox file as Production — often when an automated feed writes the lineup.


|                           | Separate Testing file                | Shared with Production                              |
| ------------------------- | ------------------------------------ | --------------------------------------------------- |
| **When fans see edits**   | After you **Publish**                | As soon as you **save** to Testing                  |
| **What Publish does**     | Copies Testing CSV → Production file | Skips copy — preview notes *share the same file*    |
| **Header when caught up** | **Production is up to date**         | May note *already live in Production (shared file)* |


You may still **Publish** to push a **separate** schedule (or separate description map). Shared lineup changes do **not** wait for Publish.

**Schedule today:** Most festivals use a **separate** Testing schedule file. If Testing and Production schedule URLs resolve to the same Dropbox file, Publish is **blocked** until the Testing pointer is fixed. An automated schedule feed (like some shared artist lineups) **may** be offered in the future — it is not a general option yet, and your maintainer will say when one is trusted for your festival.

Festival owners can switch share/separate for **artists** and **description map** under Settings → **Data files** → **Testing vs Production files**. There is no schedule share toggle today.

### How long does it take?


| Step                                 | Typical timing                                                                                                            |
| ------------------------------------ | ------------------------------------------------------------------------------------------------------------------------- |
| **Publish button**                   | Seconds to about a minute — uploads one complete CSV per file being copied; wait for the success dialog                   |
| **Fan apps pick up Production data** | On the app’s next refresh (not always instant; depends on caching and network)                                            |
| **“New band” push notifications**    | Often within about **10 minutes** after Publish, if your festival uses them — see **Recent alerts** on the Publish screen |


Publish waits for any pending **saving to Testing…** uploads to finish before it copies.

### Can fans see partial updates?

- **During one Publish:** the app copies each file it needs to update in a single operation. There is no setting to publish “only these rows.”  
- **Across the season:** you can Publish in stages — artists when announced, descriptions when ready, schedule when finalized. Fans see each part after **that** Publish completes (and after their app refreshes).  
- **Shared artists:** fans can see lineup changes **before** you open Publish, because saves already wrote the shared Production file.

### Do I need to Publish?

Look at the **status badge** in the top-right of the header (on every screen):


| Badge                                                                   | What it means                                                              |
| ----------------------------------------------------------------------- | -------------------------------------------------------------------------- |
| **Production is up to date** (green)                                    | Nothing waiting to go live — you’re done for now                           |
| **Ready to publish — fans don’t have your latest changes yet** (orange) | Saved Testing changes fans don’t have yet — open **Publish** when approved |
| **Schedule still saving to Testing…** (or Artists / Description map)    | Wait — your last save is still uploading to Dropbox                        |
| **Checking whether Production is up to date…**                          | Wait — the app is comparing Testing and Production                         |


When Publish is needed, **CONFIG → Publish** in the nav is **highlighted** in orange. The main **Publish Testing → Production** button stays disabled when there is nothing to copy or while saves are still uploading.

The orange **Ready to publish** badge means Testing has changes that are not public yet — open **Publish** when you are ready to release them.

### Before you confirm

1. Open **Publish** and read the preview and **What will change in Production**. The confirm step asks you to review that preview. You do not need to check the fan app first.
2. Note **bands that will be announced** (additions and removals). Uncheck **Additions** or **Removals** to keep that whole group out of the push.
3. Confirm only when sure — attendees may see or receive changes quickly; recovery is possible but not instant. With confidential testing on, volunteers see the new Testing data after you publish.

### When lineup changes notify fans

If your festival uses announcements and you can edit artists, publishing **added or removed** bands (on a **separate** lineup file) can queue one push. Additions are listed first, then removals. On the Publish screen, uncheck **Additions** or **Removals** to leave that whole group out of the message. Everyone with the festival app can get that push — spell-check names and read the announcement preview.

**Recent alerts** on the Publish screen shows pending vs sent.

---

## Send alert (broadcast message)

**Nav:** ALERTS → **Send alert** (only if your festival turned this on for you)

![Send Alert]({{ '/assets/images/user-guide/send-alert.png' | relative_url }})

Type a plain message, confirm that it goes to **all** app users, and queue it. There is no “take it back” in the app after you confirm.

Use this only when you’ve been asked to, and only for messages that are **directly about the festival** and useful to attendees **right away** (lineup, schedule, venue, timing, and similar). Fans installed the app for the festival — unrelated or promotional noise is the fastest way to get them to turn off notifications or delete the app.

---

## Suggested day-to-day flow

**Most editors**

1. Connect Dropbox once; Load if links change.
2. Add or edit **Artists** — include descriptions at the bottom of the form when you’re ready, or use **Descriptions** for list-based work.
3. Enter **Schedule**.
4. Use **Preview** (or export HTML) to check the running order before publishing.
5. If you can publish, read the **Publish** preview before anything goes live. The fan app’s Testing view shows the normal Testing data. It does not show a promoter’s private edits until they are published.
6. Don’t touch Settings unless asked.

**People who Publish / send alerts**

1. Glance at the header badge — **Ready to publish** means it’s time; **Production is up to date** means skip it.
2. **Publish** when Testing is ready for public release (review **What will change in Production** on the Publish screen).
3. Send a custom alert only when intentionally messaging all users.

Volunteers who can’t Publish still improve Testing for whoever does.

---

## Quick help: “Why can’t I …?” {#troubleshooting}


| Symptom                                                     | Likely fix                                                                                                                                                                                                                                                                                                                   |
| ----------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| No Add / Edit / Delete                                      | Use **Request access**, or ask for **edit** share on those Dropbox files. After access is granted, accept the invite in Dropbox, then click **Refresh file access**.                                                                                                                                                         |
| Dropbox says not connected                                  | Settings → **Connect Dropbox**. If it still fails, **Disconnect** then connect again. On Mac/Windows, complete sign-in in the browser tab.                                                                                                                                                                                   |
| Discover didn’t find my band                                | Verify spelling. If several bands share the name, pick one in the window, or choose **None of the above** and enter the details yourself. |
| Discover still shows a spinner where the logo should be     | Wait until the lookup finishes. **No logo** appears only after that. You can still pick the band and add a logo later. |
| Can’t save a new artist                                     | That band name is already in the lineup. Open the existing artist and edit it. |
| Venue menu is missing a stage                               | On Schedule Entry, click **Edit locations**, add the name, then **Save**. |
| Day menu is missing a festival day, or the year is wrong | On Artists, next to **Day**, or on Schedule Entry, click **Edit days**. Add the **Day Label**, or change one Date so the rest of the Dates move with it. Then **Save**. On Schedule Entry, pick **Day**; Date follows. |
| No Schedule **Entry**                                       | You can view only — need schedule edit rights.                                                                                                                                                                                                                                                                               |
| No **Publish**                                              | Need edit rights on at least Artists, Schedule, or Descriptions.                                                                                                                                                                                                                                                             |
| **Nothing to publish** / green **Production is up to date** | Testing matches Production — make and save changes in Testing first, or wait for **…still saving…** to finish.                                                                                                                                                                                                               |
| Orange **Ready to publish** badge                           | You have unpublished Testing changes — open **Publish** and review **What will change in Production** before confirming. With **Confidential testing files** on, Publish also updates the Testing copy volunteers see.                                                                                                       |
| Fan app **Testing** doesn’t show my latest edits            | **Confidential testing files** is on. Your edits stay private until you **Publish**. Then Testing and Production are updated together. Volunteers keep seeing the older Testing data until then.                                                                                                                              |
| Saved a description and nothing changed                     | The words were the same. Saving an artist, a description, or a schedule event does not rewrite the write-up unless the text (or the description link) actually changed.                                                                                                                                                      |
| Can’t change an **existing** description on Artists         | Need **write** on **Descriptions** in Settings → **File access**. For a **new** blurb, **Add description** still works — copy the URL after save. To save artist-only edits, uncheck **Description** first.                                                                                                                  |
| No Edit / Attach Link / **Import from Dropbox folder** on Descriptions | Need **write** on **Descriptions** in **File access**, not just **Artists**. **Create Description** and **Add description** still work — copy the URL for whoever maintains the description list.                                                                                                                            |
| Export vs official schedule                                 | Promoters may publish exports as the official running order. Don’t circulate one that competes with an existing official PDF or web schedule.                                                                                                                                                                                |
| No **QR poster** in Export                                  | Your festival may not support offline QR schedule updates yet — ask your app maintainer. You still need a loaded lineup (**Load festival data**).                                                                                                                                                                            |
| QR poster won’t scan well                                   | Print at **100% scale**; avoid shrinking the PDF to fit. Reprint if the schedule changed after you exported.                                                                                                                                                                                                                 |
| No **Send alert**                                           | Festival hasn’t enabled alerts for you, or alert folder isn’t set / shared for write.                                                                                                                                                                                                                                        |
| Description won’t show for fans                             | Add or edit the blurb on **Artists** (**Add description** / **Description**) or under **Descriptions**, then save. With **Descriptions** write access it updates automatically; without it (new blurbs only), copy the URL to whoever maintains that file. Someone with **Publish** rights must publish before most fans see it. |
| No **Reports** in the sidebar                               | Settings needs a **Reports folder** URL, and your Dropbox account needs access to that folder — ask your festival contact, accept the invite in Dropbox, then **Refresh file access**.                                                                                                                                     |
| Reports says no report found                                | Reports may not exist yet for this event year, or **Load festival data** hasn’t run since the folder was set. Try **↻** on the Reports screen after new HTML files land in the folder.                                                                                                                                       |
| Can’t open **Full report**                                  | The full admin HTML file may not be in the reports folder yet — you can still use the end-user report.                                                                                                                                                                                                                       |
| No **Local File Mode** button / other Local File Mode issues | Almost never needed — **Mac/Windows only.** See [Appendix: Local File Mode](#appendix-local-file-mode-most-users-can-skip). |


---

## For the person who sets festivals up {#advanced-configuration}

Coordinate once with whoever ships the apps:

- [ ] Editors have the right build (Mac/Windows from [Releases](https://github.com/rondorn/70K-Bands/releases); iPhone and iPad from the App Store)  
- [ ] Correct Testing and Production links  
- [ ] Each editor’s **personal Dropbox** has ownership or **shared write** on the pieces they edit  
- [ ] Helpers who used **Request access** were invited, accepted the Dropbox share, then clicked **Refresh file access**  
- [ ] Fan apps show the same live (Production) festival data  
- [ ] If using pushes: shared alert folder, and the machine that sends notifications can reach it  
- [ ] If volunteers should send freeform alerts: turn that on with the app maintainer  
- [ ] **Folder access** (Settings) used to invite editors by Dropbox account ID to the right Dropbox folders when needed. After the invite, the helper accepts it in Dropbox and clicks **Refresh file access**.  
- [ ] If using stats dashboards: **Reports folder** link in Settings and share access for the people who should view them  
- [ ] If unannounced lineup or schedule work should stay hidden from volunteers and the fan app: the promoter checks **Confidential testing files** under **Data files**. Helpers who join from a setup link stay on normal Testing until that work is published.  
- [ ] *(Rare)* If the festival will not use Dropbox: see [Appendix: Local File Mode](#appendix-local-file-mode-most-users-can-skip) for folder paths, publishing, and pointer-file rules  
- [ ] If the **main pointer file URL** ever changes: release a **new version of the festival app** and get users onto it — existing installs cannot change pointer location on their own

After that, most people only need Artists, Descriptions, Schedule, and (when authorized) Publish.

---

# Appendix: Local File Mode *(most users can skip)*

**You can ignore this entire appendix** unless one of the cases below applies. For almost every festival, **Dropbox remains the recommended and easiest solution** — stop here.

**When someone might use Local File Mode**

**Local File Mode is not recommended for normal use.** Use it only if:

- Your festival **chooses not to use Dropbox**, or  
- Your festival **can no longer use Dropbox**

**Mac and Windows only.** This feature is not available on iPad or iPhone. On mobile, continue using **Connect Dropbox** and your Testing/Production links as usual.

---

## What is Local File Mode?

**Local File Mode** is a compatibility mode for festivals that **choose not to use Dropbox or can no longer use Dropbox**.

Normally the Admin app edits files directly in Dropbox. In Local File Mode, the Admin app edits the same festival files, but stores them in **folders and files on your computer** that you choose in Settings.

The Admin app does not care what eventually hosts those files. They may later be synchronized or published **by another application** using **Dropbox Desktop**, **GitHub**, **Google Drive**, **OneDrive**, a **web server**, or any other system capable of serving static files.

### What the Admin app does

While Local File Mode is enabled, the Admin app is responsible for:

- Editing artist, schedule, and description data.  
- Writing valid festival CSV and text files.  
- Reading those files back for future edits.

From the Admin app’s point of view, these are simply local files on your computer.

### What the Admin app does NOT do

Local File Mode does **not** publish files to the internet.

Someone must still make those files available at **public URLs** so the festival apps can download them. This might be done using:

- GitHub  
- Dropbox Desktop  
- Google Drive  
- OneDrive  
- A web server  
- Another hosting solution  

The Admin app in Local File Mode is intentionally independent of the publishing method.

---

## Publishing requirements

Festival apps work in two steps: they load the **Production pointer file** first, then download artists, schedule, descriptions, and other data from the **URLs listed inside that file**.

**Two kinds of URLs — different rules**

| | URLs **inside** the pointer file | The **pointer file itself** |
| --- | --- | --- |
| **What it is** | Where each data file lives (`artistUrl`, `scheduleUrl`, description map, etc.) | The public address of the pointer file — what the fan app loads first |
| **Can you change it?** | **Yes.** Edit the pointer file and point an entry at a new URL when a data file moves. | **Not for existing installs.** Each fan app build is configured to load **one** pointer address. Changing the pointer file’s location or URL requires a **new app release**; users must install and use that new version. |
| **What fans see** | On their next refresh, apps use the **updated** URLs from the same pointer file. | Users still on an older app version keep loading the **old** pointer URL. Only users who update to the new release load the new pointer location. |

**Rule 1 — Prefer stable data file URLs when you can**

Whenever possible, **update the existing published file in place** so its public URL stays the same. You then do **not** need to touch the pointer file.

Do **not** delete a published file and upload a replacement that creates a **different** public URL unless you are also ready to **update the matching entry in the pointer file** (see Rule 2).

**Tip:** Path-based hosting systems (for example Git repositories or traditional web servers) naturally keep URLs stable when a file is updated. File-sharing services that generate links based on an internal file ID may require extra care to ensure existing public links continue to work.

**Rule 2 — Update pointer entries when a data file’s URL changes**

When a CSV, description, or other data file **must** move to a new public URL, **edit the pointer file** and change the corresponding entry to the new link.

End users do **not** need a new app version for this — they already load the same pointer file; on refresh they follow the updated URLs inside it.

**Rule 3 — Moving the pointer file requires a new app release**

The pointer file’s **own** location is not read from the pointer file — it is baked into each fan app build. Existing installs always load the **same** pointer URL they shipped with.

To change the pointer file’s location or URL, your app maintainer must **release a new version of the festival app** configured for the new address. Users must **install and start using that new version** before they will load the pointer from its new location.

Until they update, they keep using the old pointer URL and will **not** see data tied to a pointer file hosted elsewhere. Plan pointer moves with your maintainer before switching hosting.

---

## Typical workflow

1. Edit festival data in the Admin app.  
2. Save your changes.  
3. Publish or synchronize the updated files **without changing their public URLs**, using your chosen hosting solution.  
4. Verify the existing public URLs now serve the updated files.  
5. If a data file’s public URL changed, update the matching entry in the Production pointer file (fans pick this up on refresh — no app update needed). If the **pointer file’s own URL** changed, coordinate a new app release with your maintainer instead.

---

## Choosing a hosting solution

The hosting system is responsible only for making the generated files available on the internet.

The Admin app does not require any particular provider.

Any system is suitable if it can:

- Store the generated files.  
- Provide permanent public URLs.  
- Allow those files to be updated **without changing their URLs**.

---

## How to turn Local File Mode on or off

1. **CONFIG → Settings** (Mac or Windows).  
2. Click **Local File Mode** (small button on the **right**, opposite **Save configuration**). Read the warning and confirm.  
3. Map each path with **Browse** or by typing the full path; use **Check path** to verify:  
   - **Artists CSV**  
   - **Schedule CSV**  
   - **Description map CSV**  
   - **Descriptions folder** (individual `.txt` files)  
   - **Alerts folder** (optional)  
4. **Save configuration**. Edit **Artists**, **Schedule**, and **Descriptions** as usual.  

On first launch (Mac/Windows), you can also choose **Use files on this computer only** instead of Connect Dropbox — same mode.

To return to Dropbox: click **Local File Mode on** (same button), confirm, then **Connect Dropbox** and use your Testing/Production links again. Mapped paths are remembered but hidden until you turn on Local File Mode again.

---

## What changes in the app

While Local File Mode is on:

- **Connect Dropbox**, Testing/Production links, **Load festival data**, and **Publish to Production** are hidden.  
- The orange **Ready to publish** badge does not apply the same way — publishing is handled outside the app.  
- **Reports** are not available.  
- **Alerts** can still write **`.pending` files** to your mapped alerts folder if your push pipeline watches that folder.

While Local File Mode is off, the app behaves exactly as before.

---

## Quick help (Local File Mode only)


| Symptom                                  | Likely fix                                                                                                                                                                                                                                                                                                                   |
| ---------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| No **Local File Mode** button            | **Mac and Windows only** — not on iPad or iPhone. Use normal Dropbox on mobile.                                                                                                                                                                                                                                              |
| Local File Mode on but fans see old data | The Admin app only writes files on your computer. Publish/sync via your host and verify public URLs serve the new content. If a **data file** moved, update its entry in the **Production pointer file**. If the **pointer file’s own URL** changed, fans need a **new app version** — ask your maintainer. |
| Turn off Local File Mode                 | Settings → **Local File Mode on** (small button, right side) → confirm → **Connect Dropbox** and use Testing/Production links again.                                                                                                                                                                                         |