# Ziron iOS

iOS app and Home Screen widgets for the Ziron bot. Data comes from the bot's widget API (`https://ziron-api.hirolab.space`).

- App: paste a token from `/create_token` (kept in the Keychain), then see upcoming reminders and important mail. Reminders show the same Done buttons as in Telegram; tapping one has the same effect and the bot answers in the chat.
- Widgets, both 2:1, meant to be stacked: reminders (with today's important mail count in the corner) and important mail. Lock Screen: next reminder and today's mail count. Widgets leave out every-day routine reminders (medication, smoke sensor) and have no buttons.

On a Mac:

```bash
brew install xcodegen
xcodegen
open Ziron.xcodeproj
```

Run on a device, or Product > Archive > Distribute > TestFlight.
