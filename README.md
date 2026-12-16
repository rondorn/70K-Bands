# Open Metal Fest Suite

Open Metal Fest Suite is an open-source platform for building mobile applications for metal festivals and music events.

The project provides a proven framework for festival discovery, scheduling, notifications, rankings, artist information, and attendee engagement across both iOS and Android.

The suite was originally developed to power the 70K Bands application for the 70,000 Tons of Metal cruise and has evolved into a reusable platform that can support multiple festivals.

---

## Current Implementations

### 70K Bands

The unofficial companion application for the 70,000 Tons of Metal cruise.

The promoter publishes an open feed of the artists, and of the performance schedule once that schedule is public. Any developer can use it. In practice, 70K Bands is the only app using that feed today that I am aware of. Another festival could follow the same pattern so the festival and the app stay separate while the lineup and schedule stay easy to keep current and accurate.

Features include:

- Band discovery
- Personal rankings
- Schedule planning
- Show reminders
- Community statistics
- Offline access

### MDF Bands

The unofficial companion application for Maryland Deathfest.

Volunteers keep the lineup and schedule up to date. Built on the same Open Metal Fest Suite platform while providing festival-specific content and configuration.

### MMF Bands

The unofficial companion application for Milwaukee Metal Fest, and the newest of the three.

For this first year, the project's lead developer is keeping the lineup and schedule up to date. In a second year, volunteers or the promoter may take that on. That has not been agreed. Built on the same Open Metal Fest Suite platform while providing festival-specific content and configuration.

No more unofficial apps are planned. These three cover three major festivals. A new festival app is released only when the promoter, or dedicated volunteers, will keep its lineup and schedule current.

---

## Project Goals

Open Metal Fest Suite exists to:

- Provide festival attendees with better planning tools
- Encourage community-driven content creation
- Keep festival software open and portable
- Enable multiple festivals to share a common technology platform

---

## Core Features

### Band Discovery

Browse artists, genres, logos, and external resources.

### Personal Rankings

Rank artists using:

- Must See
- Might See
- Won't See

These rankings are used to personalize notifications, schedule recommendations, and community statistics.

### Schedule Management

- Daily schedule views
- Calendar views
- Venue filtering
- Conflict management
- Automatic schedule generation

### Notifications

- New band announcements
- Schedule updates
- Personalized show reminders

### Community Features

- Crowd-sourced band descriptions
- Community ranking statistics
- Attendance tracking

### Multi-Language Support

Support for multiple languages through community translation efforts.

Current translations include:

- English
- Danish
- Finnish
- French
- German
- Portuguese
- Spanish

---

## Technology

### Mobile Clients

- iOS (Swift)
- Android (Java)

### Design Philosophy

Festival-specific data should be configurable whenever possible.

The platform is designed so that new festivals can be added through configuration and content management rather than requiring extensive application development.

Most festival-specific behavior is driven by data files and configuration rather than application code.

---

## Open Source

Open Metal Fest Suite is released under the GPL license.

Developers are encouraged to:

- Contribute improvements
- Submit bug fixes and enhancements
- Help support existing festivals
- Work with the project to add support for new festivals

While independent forks are permitted under the GPL license, collaboration through the primary Open Metal Fest Suite repository is strongly encouraged.

The platform is under active development, and maintaining a shared codebase helps ensure that improvements, bug fixes, and new features benefit the entire metal festival community.

If you are interested in supporting a new festival, please reach out before creating a separate implementation. In most cases, adding support through the main project will result in less duplicated effort and a better experience for festival organizers and attendees alike. The main obstacle to supporting new festivals is lineup and schedule data, not the actual code.

See **[ADD_NEW_FESTIVAL.md](ADD_NEW_FESTIVAL.md)** for the full onboarding guide (data ownership, multi-year commitment, Firebase, store listings).

---

## Maintainers

### Ron Dorn

Lead Developer and Creator

### Robert Jan de Vries

UI Designer

### Aaron Copeland

70K Bands Summary Curator

### Leah Brumgard

MDF Content Curator

---

## Project History

The Open Metal Fest Suite platform began as the 70K Bands application for the 70,000 Tons of Metal cruise and has been continuously maintained and enhanced for over a decade.

Over time, the platform has expanded beyond a single event and now serves as the foundation for multiple festival applications while remaining free and open source.

---

## Disclaimer

Applications built using Open Metal Fest Suite are independent community projects unless explicitly stated otherwise.

70K Bands is not affiliated with, endorsed by, or operated by the organizers of 70,000 Tons of Metal.

MDF Bands is not affiliated with, endorsed by, or operated by the organizers of Maryland Deathfest.

MMF Bands is not affiliated with, endorsed by, or operated by the organizers of Milwaukee Metal Fest.

Festival names, logos, trademarks, and artwork remain the property of their respective owners.
