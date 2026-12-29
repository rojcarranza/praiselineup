# App Store screenshots

The listing's screenshots come from the app's own screens, through the UI test `PraiseLineupUITests/AppStoreScreenshots`, in English (en-US) and Dutch (nl).
They are not kept in the repository: take them again for each version whose screens changed.

## Sizes

Apple's screenshot specifications (App Store Connect Help, "Screenshot specifications") ask an app that runs on iPhone and iPad for these.
App Store Connect scales them down for every smaller display.

| Folder | Display in App Store Connect | Pixels (portrait) | Simulator |
| --- | --- | --- | --- |
| `iphone-6.3` | iPhone with Dynamic Island (medium display), required | 1206 x 2622 | iPhone 18 Pro |
| `iphone-6.9` | iPhone with Dynamic Island (large display) | 1320 x 2868 | iPhone 18 Pro Max |
| `ipad-13` | iPad 13-inch display, required because the app runs on iPad | 2064 x 2752 | iPad Pro 13-inch (M5) |

The large iPhone display is listed as optional, but Apple's table scales it from the large Face ID display and that display from it, and asks for one of the two.
These pictures fill the large display.

Each size takes 1 to 10 pictures in PNG or JPEG with no alpha channel.
Not taken: iPhone Duo.
Apple says its screenshots become required in April 2027 for apps built with the iOS 27.1 SDK or later.

## Screens

In the listing's order, the same in both languages, in light mode at the default text size, as the sample church's leader:

1. `01-chart`: Amazing Grace's chart with the G chord's diagram open.
2. `02-stage`: stage mode on Holy, Holy, Holy, ready to play with no connection.
3. `03-sunday`: This Sunday with the setlist, two songs ready and Start stage mode.
4. `04-key`: the Key sheet, which plays the song in another key for this person only.
5. `05-schedule`: the Schedule with who plays what on each date.
6. `06-feed`: the team's feed with a pinned announcement.
7. `07-tuner`: the tuner.
8. `08-library`: the Library with the starter songs.

## Taking them

```sh
sh ios/Tools/app_store_screenshots.sh            # writes build/app-store-screenshots/<language>/<size>/
```

It boots the task's own stock simulator of each device, sets the status bar to 9:41 with full signal and battery, takes both languages, shuts the simulator down, and fails if a picture is not the size App Store Connect takes or has an alpha channel.
`PL_STORE_SIZES=iphone-6.3` and `PL_STORE_LANGUAGES=nl` narrow a run.
The simulators are the task's own, `PL-<task id> <device> stock` (AGENTS.md, "Simulators per task", and the `ios-tests` skill); outside a task's working copy, `PL_SIM_TASK=<8 hex digits>` names them.
Delete them when the task is done (`sh ios/Tools/task_simulator.sh delete --stock --device "<device>"`).

## Uploading them

1. In App Store Connect, open the app and select the version under iOS App.
2. Choose the language in the menu at the top right: English (U.S.), then Dutch.
3. Under Previews and Screenshots, select each display's tab and upload that language's folder for it, in file order.
4. Check the order, then Save.

The app's Dutch is not complete yet: on some of these screens a few labels still read in English.
Take the Dutch set again once they are translated.
