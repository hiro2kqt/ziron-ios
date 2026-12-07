# Ziron iOS widget (POC)

Mock data only, no network. Three widgets: Home Screen medium (2:1) and large (2:2), Lock Screen rectangular. Widgets cannot scroll, so the large one pages its reminders with ▲▼ (App Intent), and "+N more" / "See all" open the app at `ziron://reminders`.

On a Mac:

```bash
brew install xcodegen
# set DEVELOPMENT_TEAM and BUNDLE_ID_PREFIX in project.yml
xcodegen
open Ziron.xcodeproj
```

Run on a device, or Product > Archive > Distribute > TestFlight.
