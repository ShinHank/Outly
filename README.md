<p align="center">
  <img src="docs/gifs/abunis-outly-github-dark.gif" alt="Outly wordmark with Abunis, the app mascot" width="380">
</p>
 
<p align="center"><b>Plan the gala, bring the barkada, and keep it local.</b></p>
 
<p align="center">
  <img src="https://img.shields.io/badge/Android-1CB0F6?style=for-the-badge" alt="Android">
  <img src="https://img.shields.io/badge/Flutter-1CB0F6?style=for-the-badge" alt="Flutter">
  <img src="https://img.shields.io/badge/Firebase-1CB0F6?style=for-the-badge" alt="Firebase">
  <img src="https://img.shields.io/badge/SDG%208-1CB0F6?style=for-the-badge" alt="SDG 8">
</p>
 
<p align="center">
  <a href="#summary"><img src="docs/ui/nav-summary.svg" alt="Summary" width="104"></a>
  <a href="#app"><img src="docs/ui/nav-app.svg" alt="The App" width="104"></a>
  <a href="#screenshots"><img src="docs/ui/nav-screenshots.svg" alt="Screens" width="104"></a>
  <a href="#problem"><img src="docs/ui/nav-problem.svg" alt="Objectives" width="104"></a>
  <br>
  <a href="#data"><img src="docs/ui/nav-data.svg" alt="Data" width="104"></a>
  <a href="#limitations"><img src="docs/ui/nav-limitations.svg" alt="Limits" width="104"></a>
  <a href="#structure"><img src="docs/ui/nav-structure.svg" alt="Structure" width="104"></a>
  <a href="#team"><img src="docs/ui/nav-team.svg" alt="Team" width="104"></a>
</p>
 
---
 
<a name="summary"></a>
 
<img src="docs/ui/summary.svg" alt="Project Summary" height="44">
 
 
<img src="docs/gifs/abunis-waving.gif" alt="" width="160" align="right">
 
**Outly** is an Android app for planning *galas*, or outings, with friends and family. It puts the stops, people, budget, schedule, and group chat in one place, so plans don't get lost across different apps.
 
Outly also nudges users toward nearby local shops and eateries. Through a team collaboration, it includes a **Travel insights** screen that shows how Philippine tourism has recovered since the pandemic, connecting the app to **SDG 8: Decent Work and Economic Growth**.
 
<br clear="right">
 
---
 
<a name="app"></a>
 
<img src="docs/ui/app.svg" alt="The Outly App" height="44">
 
 
<img src="docs/gifs/abunis-walking.gif" alt="" width="160" align="right">
 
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
 
<a name="screenshots"></a>
 
<img src="docs/ui/screenshots.svg" alt="Screenshots" height="44">
 
 
<div align="center">
 
| Home | New gala | Gala plan | Calendar |
|:---:|:---:|:---:|:---:|
| <img src="docs/screenshots/home.png" alt="Home" width="200"> | <img src="docs/screenshots/new-gala.png" alt="New gala" width="200"> | <img src="docs/screenshots/gala-plan.png" alt="Gala plan" width="200"> | <img src="docs/screenshots/calendar.png" alt="Calendar" width="200"> |
 
| Group chat | Your people | Themes |
|:---:|:---:|:---:|
| <img src="docs/screenshots/group-chat.png" alt="Group chat" width="200"> | <img src="docs/screenshots/people.png" alt="Your people" width="200"> | <img src="docs/screenshots/themes.png" alt="Themes" width="200"> |
 
</div>
 
---
 
<a name="problem"></a>
 
<img src="docs/ui/problem.svg" alt="Problem and Objectives" height="44">
 
 
<img src="docs/gifs/abunis-pouncing.gif" alt="" width="160" align="right">
 
### Problem Statement
 
Planning an outing often means jumping between chats, maps, notes, and calculators. It is also easy to default to big chains and overlook local businesses that are still recovering from the pandemic.
 
### Objectives
 
1. Let users plan stops, schedules, people, and expenses in one app.
2. Make group coordination easier with chat, location sharing, and shareable plans.
3. Encourage users to choose local shops and eateries.
4. Present tourism recovery insights in support of SDG 8.
 
<br clear="right">
 
---
 
<a name="data"></a>
 
<img src="docs/ui/data.svg" alt="Behind Travel Insights" height="44">
 
 
The Data Science and AI team analyzed **ASEANstats visitor arrivals from 2019 to 2025**. Here is a short look at what they found.
 
| Recovery vs 2019 | 2022 | 2023 | 2024 | 2025 |
|---|:---:|:---:|:---:|:---:|
| Philippines | 32.1% | 66.0% | 72.0% | **78.5%** |
| ASEAN | 29.9% | 70.5% | 95.1% | **99.5%** |
 
<p align="center">
  <img src="analysis/output/home_vs_asean_recovery.png" alt="Philippines compared with ASEAN recovery" width="600">
</p>
 
In 2025, the Philippines ranked **9th of 11** ASEAN members in recovery, which is why Outly encourages supporting local businesses. These figures count arrivals only and do not explain why recovery differed. See the [full analysis](analysis/outly_eda.ipynb).
 
---
 
<a name="limitations"></a>
 
<img src="docs/ui/limitations.svg" alt="Limitations" height="44">
 
 
<img src="docs/gifs/abunis-loaf.gif" alt="" width="160" align="right">
 
- Outly is available on **Android only**.
- An internet connection is needed for map tiles, location search, and other online features.
- Group features require an account and a configured Firebase project.
- Nearby places depend on OpenStreetMap data, which may be incomplete or outdated.
- Travel insights uses international visitor arrivals. It does not measure app usage, spending, or local business income.
 
<br clear="right">
 
---
 
<a name="structure"></a>
 
<img src="docs/ui/structure.svg" alt="Project Structure" height="44">
 
 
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
├── docs/            # README GIFs, screenshots, and UI buttons
├── test/
└── pubspec.yaml
```
 
---
 
<a name="team"></a>
 
<img src="docs/ui/team.svg" alt="Team and Resources" height="44">
 
 
<img src="docs/gifs/abunis-guitar.gif" alt="" width="160" align="right">
 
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
- [Outly AI integration repository](https://github.com/JobelynBandola/Outly-AI)
- [Outly video presentation](https://drive.google.com/file/d/1sm1m33n1rfKf4qNsyBBEHfuvBWMCQHIB/view)
 
<br clear="right">
 
