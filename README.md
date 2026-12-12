# Stopwatch Plus

A native SwiftUI clock, stopwatch, timer and counter app for iPhone. Open StopwatchPlus.xcodeproj with Xcode 27. Choose the StopwatchPlus scheme and an iOS 27 iPhone simulator. Run tests with Product → Test.

Tap a timer row to display it on the large dial. Each timer has its own controls. Use New timer to create an interval routine or a countdown to a date. The bell menu contains history and settings. Notification permission is optional. Alert sounds depend on iOS sound and Focus settings. Spoken cues require the app to be open.

The app saves sessions and optional history locally. It uses the existing App Store Connect bundle ID for update continuity. The timer app does not load or remove previous mail data.

## Alarms and records

Open Alarms to schedule a one-time or weekly alarm through AlarmKit. Allow alarms when prompted. Choose the days, name and time, then save. Tap a row to edit or delete an alarm. Its switch controls whether it is scheduled.

Save session takes a snapshot without stopping the clock. Add a name and notes, then use the bookmark button to find, share or delete saved records. Saving manually works with automatic history turned off. Clearing history never deletes a saved copy.

## Finish Together and Live Activities

Use Finish Together to choose two or more idle timers and a common finish. Choose Earliest finish to start the longest now, or choose a future time. Scheduled start alerts require notification permission. Pausing or editing a running timer changes only its schedule.

Live Activities can display running stopwatch and countdown sessions. Pause, resume, record a lap or add a minute from the Lock Screen or expanded Dynamic Island. The system controls how many sessions can display at once. A scheduled timer may need the app reopened to appear as a Live Activity. Turn Live Activities off in Settings to hide session details.

The TestFlight workflow can package an interim app-only build with the explicit [app-only] commit marker. This excludes the extension, hides its settings and leaves other features intact. Standard signed builds include the extension. The interactive browser preview is in Preview. Download the HTML file and open it locally. Browser alarms run only while the page is active.
