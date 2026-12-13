<p align="center">
  <img src="docs/gifs/abunis-outly-github-dark.gif" alt="Outly wordmark with Abunis, the app mascot" width="380">
</p>

<p align="center"><b>Plan the gala, bring the barkada, and keep it local.</b></p>

<p align="center">
  <img src="https://img.shields.io/badge/Platform-Android-green" alt="Android">
  <img src="https://img.shields.io/badge/Framework-Flutter-02569B" alt="Flutter">
  <img src="https://img.shields.io/badge/Backend-Firebase-FFCA28" alt="Firebase">
  <img src="https://img.shields.io/badge/SDG-8-orange" alt="SDG 8">
</p>

---

## Table of Contents

1. [Project Summary](#project-summary)
2. [The Outly App](#the-outly-app)
3. [Screenshots](#screenshots)
4. [Problem and Objectives](#problem-and-objectives)
5. [Limitations](#limitations)
6. [Project Structure](#project-structure)
7. [Team and Resources](#team-and-resources)

---

## Project Summary

<img src="docs/gifs/abunis-surprised.gif" alt="" width="130" align="right">

**Outly** is an Android app for planning *galas*, or outings, with friends and family. It puts the stops, people, budget, schedule, and group chat in one place, so plans don't get lost across different apps.

Outly also nudges users toward nearby local shops and eateries. Through a team collaboration, it includes a **Travel insights** screen that shows how Philippine tourism has recovered since the pandemic, connecting the app to **SDG 8: Decent Work and Economic Growth**.

<br clear="right">

---

## The Outly App

<img src="docs/gifs/abunis-phone.gif" alt="" width="130" align="right">

### Plan your gala

- Add stops and see them on a map
- Optimize the route between stops
- Schedule single-day or multi-day plans
- Check weather information
- Get reminders and add plans to your calendar
- Share or save an image of your plan

### Go with your group

- Add participants and split expenses in pesos (₱)
- Add friends and invite them to a gala
- Chat with your group and share your location
- Propose a place and vote with **I'm in** or **I'm out**
- Choose who can edit, chat, or only view

### Support local

- Discover nearby shops and eateries
- Filter for local shops only
- See tourism recovery figures in **Travel insights**

### Make it yours

- Pick an avatar, choose light or dark mode and an accent colour, and show or hide **Abunis**, the Outly mascot

<br clear="right">

---

## Screenshots

| Home | New gala | Gala plan | Calendar |
|:---:|:---:|:---:|:---:|
| <img src="docs/screenshots/home.png" alt="Home" width="200"> | <img src="docs/screenshots/new-gala.png" alt="New gala" width="200"> | <img src="docs/screenshots/gala-plan.png" alt="Gala plan" width="200"> | <img src="docs/screenshots/calendar.png" alt="Calendar" width="200"> |

| Group chat | Your people | Themes |
|:---:|:---:|:---:|
| <img src="docs/screenshots/group-chat.png" alt="Group chat" width="200"> | <img src="docs/screenshots/people.png" alt="Your people" width="200"> | <img src="docs/screenshots/themes.png" alt="Themes" width="200"> |

---

## Problem and Objectives

<img src="docs/gifs/abunis-bowl.gif" alt="" width="130" align="right">

### Problem Statement

Planning an outing often means jumping between chats, maps, notes, and calculators. It is also easy to default to big chains and overlook local businesses that are still recovering from the pandemic.

### Objectives

1. Let users plan stops, schedules, people, and expenses in one app.
2. Make group coordination easier with chat, location sharing, and shareable plans.
3. Encourage users to choose local shops and eateries.
4. Present tourism recovery insights in support of SDG 8.

<br clear="right">

---

## Limitations

<img src="docs/gifs/abunis-lounge.gif" alt="" width="140" align="right">

- Outly is available on **Android only**.
- An internet connection is needed for map tiles, location search, and other online features.
- Group features require an account and a configured Firebase project.
- Nearby places depend on OpenStreetMap data, which may be incomplete or outdated.
- Travel insights uses international visitor arrivals. It does not measure app usage, spending, or local business income.

<br clear="right">

---

## Project Structure

```text
Outly/
├── lib/
│   ├── core/        # Constants and helpers
│   ├── models/      # App data models
│   ├── screens/     # App screens
│   ├── services/    # APIs, storage, cloud, and reminders
│   ├── theme/       # Light and dark themes
│   └── widgets/     # Reusable UI components
├── assets/          # Logo, mascot, avatars, sounds, and insights data
├── analysis/        # Tourism data analysis behind Travel insights
├── android/         # Android project files
├── docs/            # README GIFs and screenshots
├── test/
├── FIREBASE_SETUP.md
└── pubspec.yaml
```

---

## Team and Resources

<img src="docs/gifs/abunis-guitar.gif" alt="" width="130" align="right">

Outly is a **collaboration between two teams**: the app team built the Outly mobile app, and the Data Science and AI team contributed the tourism analysis behind Travel insights.

### Outly App Team

- Alvendia, Marjol F.
- Borillo, Benedict P.
- Guial, Ron Emmanuel M.

### Data Science and AI Team

- Bajio, Sandara B.
- Bandola, Jobelyn G.
- De Los Reyes, Karylle L.

### Resources

- [Outly app repository](https://github.com/ShinHank/Outly)
- [Data science collaboration repository](https://github.com/JobelynBandola/Outly)
- [AI repository](https://github.com/JobelynBandola/Outly-AI)
- **Video presentation:** _Link to follow_

<br clear="right">
