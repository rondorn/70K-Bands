---
layout: default
title: For promoters
description: How a festival can use Open Metal Fest.
meta_description: Bring a free iOS and Android app to your metal festival. Open Metal Fest supplies the software, publishing, and support. You keep the lineup and schedule up to date.
permalink: /promoters/
---

# Open Metal Fest Suite for Festival Organizers

## What we provide

- Dedicated iOS and Android festival apps.
- Administrative software for managing festival information.
- Software development, publishing, maintenance, and technical support.
- No licensing fees, subscriptions, or advertising.

## What we need from you

- A festival organizer or dedicated volunteer responsible for maintaining festival information.
- Accurate lineup and scheduling information.
- Ongoing communication regarding changes.

<p class="omf-actions"><a class="btn" href="mailto:rondorn@absolutedarkness.band">Contact us about your festival</a></p>

The Open Metal Fest Suite is a free, open-source set of tools designed specifically for metal festivals.

At its core is a dedicated mobile app for each supported festival, backed by an Admin Suite that allows festival organizers or volunteers to maintain the festival information used by the app.

The goal is simple: provide attendees with a useful festival app without requiring the festival to purchase, develop, publish, or maintain its own software platform.

**The Open Metal Fest Suite is free for both festival organizers and attendees. There are no software licensing fees and no per-user fees.**

## What the Attendee App Does

The mobile app is designed around the way people actually use information at a multi-day, multi-stage metal festival.

Attendees can:

- Browse the complete festival lineup
- Research bands through links to resources such as Metal Archives, YouTube, Wikipedia, Bandcamp, and official sites
- Rank bands as Must See, Might See, or Won't See
- Build a personal festival schedule
- Quickly see conflicts between bands they want to watch
- Receive notifications before bands on their schedule perform
- Receive festival announcements and schedule updates
- Share and import selections between devices
- View lineup and attendee statistics
- Continue using core festival information when network access is limited or unreliable

The apps are native applications for iPhone/iPad and Android rather than mobile websites.

The project has grown out of more than a decade of development and real-world use at metal festivals.

## What Festival Organizers Get

The Open Metal Fest Admin Suite provides tools for maintaining the festival-specific information used by the attendee app.

Depending on how involved a festival wants to be, organizers can manage:

- Band lineup
- Band descriptions and festival-specific information
- Performance schedules
- Festival announcements and notifications
- Schedule changes and other updates

When bands are added or removed, push notifications go out automatically to attendees when those changes are published. An admin reviews and approves them first. A schedule release, and other festival news, can be sent from the Send Alerts section of the admin app.
- Band images and logos
- Publishing of updated festival data
- Reporting and attendee statistics

The Admin Suite is available for macOS, Windows, iPhone, and iPad.

Maintaining festival information does not require modifying source code or building a new version of the mobile application.

## Adding artists and schedule events

Data entry for both artists and the schedule has been designed to be as easy as possible, and to reduce mistakes.

To add an artist, enter the name and choose **Discover**. The admin app looks that name up on Metal Archives, Bandcamp, and MusicBrainz at the same time. If there is one match, the artist details are filled in automatically. The description and the festival day are left for you to add. If several artists share the name, you get a list of possible matches, with each band's logo, city, country, and genre, so you can choose the correct one. Metal Archives is preferred, then Bandcamp, then MusicBrainz.

Metal Archives is the primary source and is usually the most complete. Bandcamp is second and helps with newer and underground bands that may not yet be listed there. MusicBrainz is third. The search finds the band; the chosen match then writes the artist details. If that listing is missing a detail, the field stays blank. Discover tries to use a band logo rather than album artwork. Review the result before saving, especially when several bands share the name. The same band name cannot be saved twice.

When you add an artist or enter the schedule, a missing festival day can be added from that form with **Edit days**. Each Day Label sits beside its Date, and a Date change moves the other Dates so they stay in calendar order. On the schedule form, pick **Day**; **Date** is shown from that Day and the start time. **Edit locations** updates the Venue menu. Those lists are saved with the festival settings.

## How the Project Works

Open Metal Fest is open source, but festivals are not expected to build, publish, or maintain their own version of the software.

The normal model is for festival organizers to work with the Open Metal Fest maintainers to configure a dedicated version of the attendee app for their festival.

The Open Metal Fest maintainers are responsible for the software itself, including:

- Configuring the festival-specific version of the app
- Publishing and maintaining the attendee apps
- Releasing software updates and new features
- Maintaining compatibility with current versions of iOS and Android
- Maintaining the shared infrastructure used by the apps
- Addressing software bugs and other technical issues

Festival organizers and volunteers are primarily responsible for the festival-specific information used by the app, including:

- Lineup
- Band information and descriptions
- Band identification and missing artwork when necessary
- Performance schedules
- Festival announcements
- Changes to festival information as the event approaches

How that festival data is maintained can vary. Festival staff can manage it directly through the Admin Suite, the festival can publish its own data file for the Open Metal Fest team to read, responsibility can be shared, or volunteers can maintain it.

The intent is to keep the technical side of operating a mobile app with the people maintaining the Open Metal Fest software while allowing the people closest to each festival to maintain the information specific to that event.

In simple terms: **we maintain the software; you and the festival community maintain the festival.**

## How Much Work Does the Festival Have to Do?

That depends on how involved the festival wants to be in maintaining its data.

There are several ways a festival can participate.

### Organizer Managed

Festival staff can use the Admin Suite directly and maintain their own lineup, descriptions, schedule, and announcements.

This gives the festival direct control over the information published through the app.

The Open Metal Fest maintainers continue to handle the application itself, including publishing, software updates, infrastructure, and technical maintenance.

### Published Feed

70,000 Tons of Metal uses this approach. The festival publishes its own data, and the app follows that file.

The festival keeps an API of its own. That can be a simple JSON file: text laid out so a computer can read it, available to download on demand. The file holds band announcements, and it can hold the schedule when that information is ready.

The festival publishes the file in the open, so any tool that wants the lineup can read it. The Open Metal Fest team is responsible for reading that file and populating the app from it. New announcements show up without someone at the festival retyping them into the Admin Suite.

The Open Metal Fest app for 70,000 Tons of Metal stays unofficial. The festival’s part is keeping these neutral data files current. Reading them, and keeping the app in step with them, stays with the Open Metal Fest team. The festival stays independent of any direct relationship with the app.

### Shared

Festival staff and Open Metal Fest volunteers can divide responsibility for festival data.

For example, volunteers might maintain the lineup and band information while the festival maintains schedule information or sends important announcements.

The exact division can be based on what makes sense for the festival and the people involved.

### Community Managed

Festival data can also be maintained by volunteers using information the festival already publishes publicly.

In this model, the festival does not need to perform the day-to-day data entry, but some cooperation is still helpful — particularly with smaller, local, or less-established bands.

Two areas commonly require help from the festival:

- **Identifying the correct band.** Several active bands may share the same or similar names, and an announcement alone may not provide enough information to determine which one is actually performing. A link to the band's official website, Bandcamp, Metal Archives page, social media account, or another authoritative source is usually enough to resolve this.
- **Providing missing band logos.** Logos for established bands are generally easy to locate, but usable artwork for smaller or local bands is often difficult or impossible to find publicly. When that happens, the festival may need to provide a logo or help obtain one from the band.

This does not mean organizers need to assemble a complete information package for every band. Most lineup information can be researched and added without assistance.

What is most helpful is filling the gaps that cannot be reliably resolved from public information: confirming exactly which band was booked and providing artwork when it is otherwise unavailable.

Once those questions are resolved, Open Metal Fest volunteers and tools can handle the remaining research and data entry.

This allows a festival to have an accurate, maintained app without requiring its staff to take on another ongoing administrative task.

## What Does It Cost?

Nothing.

The Open Metal Fest Suite is free for both festival organizers and attendees.

There are:

- No software licensing fees
- No per-attendee fees
- No charge for organizers to use the Admin Suite
- No charge to download the attendee apps
- No required subscription to the Open Metal Fest Suite
- No advertising requirement

The project is open source and is not intended to become another commercial festival-app service.

Festivals retain control of their festival information, and the source code for the software is publicly available.

## Why a Dedicated Festival App?

For a single-stage event, a mobile website and a posted running order may be all that is needed.

The Open Metal Fest Suite is primarily intended for festivals where things become more complicated: multiple stages, multiple days, overlapping performances, large lineups, and attendees making decisions about which bands they want to see.

Instead of repeatedly checking a complete running order, an attendee can build a personal schedule around the bands that matter to them.

The app also provides a single place to research unfamiliar bands before the festival.

Once the festival begins, the same app becomes a practical schedule and notification tool.

## One Festival, One App

Open Metal Fest does not use a single app containing hundreds of festivals.

Each supported festival has its own dedicated app, with its own name, branding, lineup, schedule, notifications, and festival information.

An attendee going to a festival does not need to install a general event app, find the correct festival, and then navigate through another layer of menus before getting to the information they actually need. They simply open the app for that festival.

There is also a practical reason for this approach.

We do not intend to add every festival we can find simply to make the list of supported festivals larger.

The three apps already released cover three major festivals: 70K Bands, MDF Bands, and MMF Bands. We welcome inquiries from festival organizers and dedicated volunteer teams. To ensure each festival receives reliable, ongoing support, a new festival needs someone committed to maintaining its lineup, schedule, and festival information. We handle the software development, publishing, and technical support.

That is an important part of what an Open Metal Fest app is intended to represent: if an attendee downloads one, they should be able to trust that it is actively maintained and useful for that festival.

## Designed for Festival Conditions

Festival networks are not always reliable.

Mobile networks can become overloaded when thousands of people gather in one location, and some festivals take place in areas where coverage is limited even under normal conditions.

The attendee apps are designed with that in mind.

Core festival data is stored on the device so attendees are not dependent on a constant network connection just to check the lineup or their schedule.

Network access is still used for things such as updates and announcements, but losing connectivity does not make the basic festival app unusable.

## Attendee Insights

The Suite also collects anonymous aggregate information about how attendees are using the lineup.

For example, organizers can see how bands are being ranked by participating users and how interest changes as new bands are announced.

Public statistics can provide fans with an interesting look at the festival lineup, while more detailed reporting can be made available to the people maintaining the festival.

These statistics are intended to provide another view of attendee interest, not to replace ticketing, attendance, or other festival data.

## Existing Open Metal Fest Projects

All three apps are unofficial. None of them is run by the festival. What differs is who keeps the lineup and schedule current. A new festival needs its promoter, or dedicated volunteers, committed to keeping that information current.

### 70K Bands

70K Bands has been developed and used by attendees of 70,000 Tons of Metal for more than a decade.

The app was the original project from which the broader Open Metal Fest Suite developed and has provided years of real-world experience developing and maintaining a festival app around an active event.

The 70,000 Tons promoter publishes an open feed of the artists, and of the performance schedule once that schedule is public. Any developer can use it. In practice, 70K Bands is the only app using that feed today that I am aware of.

Another festival could follow the same pattern. Its promoter would publish an open feed, and a separate app would read it. The festival and the app stay separate, and the lineup and schedule in the app stay easy to keep current and accurate.

70K Bands is still unofficial. It is not an official app of 70,000 Tons of Metal.

### MDF Bands

MDF Bands provides the same core platform for Maryland Deathfest.

It allows attendees to research the lineup, rank bands, create schedules, receive notifications, and follow lineup statistics.

Volunteers keep the MDF lineup and schedule up to date.

MDF Bands is unofficial and is not affiliated with Maryland Deathfest or its promoters.

### MMF Bands

MMF Bands is the newest app. It provides the same core platform for Milwaukee Metal Fest.

It allows attendees to research the lineup, rank bands, create schedules, receive notifications, and follow lineup statistics.

For this first year, the project's lead developer is keeping the lineup and schedule up to date. In a second year, volunteers or the promoter may take that on. That has not been agreed.

MMF Bands is unofficial and is not affiliated with Milwaukee Metal Fest or its promoters.

A new festival can use the same platform, with its own lineup, schedule, information, and app. That app is released only after the promoter or dedicated volunteers are in place to keep it current.

## See the Apps in Action

### Attendee App Walkthrough

The walkthrough is titled 2027 70K/MDF/MMF Bands Walkthrough. It demonstrates the attendee experience and the major features shared by the festival apps.

[Watch the attendee app walkthrough](https://www.youtube.com/watch?v=68BRsG6k1xI)

### Admin Suite

The Admin Suite provides the tools used to maintain festival data without requiring organizers to work directly with source code.

[Admin Suite documentation]({{ '/admin/' | relative_url }})

## About the Project Maintainers

Open Metal Fest is maintained by members of the metal community, with most of the software development and ongoing technical maintenance currently handled by Ron Dorn.

I'm a longtime metal fan, musician, software developer, and supporter of open-source software. I perform lead vocals and guitar in the San Francisco Bay Area death/thrash metal band [Absolute Darkness](https://absolutedarkness.band) and have spent many years attending metal festivals.

Open Metal Fest grew out of combining those interests with a practical problem I experienced as a festival attendee.

The original 70K Bands app was created to make it easier to research a large festival lineup, decide which bands I wanted to see, and manage a personal schedule once the festival started. Continued use by other attendees eventually turned that personal project into something much larger.

The goal with Open Metal Fest is not to build a commercial festival-app business. I want to contribute something useful to the metal community while building a successful open-source project.

For attendees, that means providing tools that make discovering bands, planning a festival, and navigating the event easier.

For festival organizers, it means providing a practical mobile app and the tools needed to maintain it without adding another software licensing expense.

For the project itself, success means having an open-source platform that is actively used, maintained, improved, and supported by the community.

## Open Source

The Open Metal Fest Suite is released as open-source software under the GNU General Public License (GPL).

A festival with the necessary technical resources can use the source code and maintain its own version in accordance with the terms of the license.

That is an option, but it is not the primary way the project is intended to work.

The normal model is for festivals to work with the Open Metal Fest maintainers. We maintain and publish the software while festival organizers and volunteers maintain the festival-specific information.

Keeping the project open source ensures that the software remains available to the community and that festivals are not locked into a proprietary platform simply because they chose to use Open Metal Fest.

## Interested in bringing Open Metal Fest to your festival?

If your festival has multiple stages, overlapping performances, or a large lineup and does not currently have a dedicated festival app, I would be happy to discuss whether the Open Metal Fest Suite would be a good fit.

We welcome inquiries from festival organizers and dedicated volunteer teams. To ensure each festival receives reliable, ongoing support, new festivals must have someone committed to maintaining their lineup, schedule, and festival information. We handle the software development, publishing, and technical support. The festival does not have to build or publish the software.

We can start with something as simple as discussing how your lineup and schedule are currently maintained and determine whether the Suite would be useful for your attendees.

**Contact:** [rondorn@absolutedarkness.band](mailto:rondorn@absolutedarkness.band)
