# Calico Clock

[Download the Calico Clock preview](Preview/Calico-Clock-Preview.html) to try the earlier layout in a browser.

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

## Timing and display

* **Quick start → Enter digits** accepts right-aligned hours, minutes and seconds. Enter 1530 for 15 minutes and 30 seconds. Seconds and minutes must each be below 60.
* Use a timer or counter menu to pin favorites. Use **Start or Finish Together** to run a group now, stagger starts or name a reusable group. Open Timeline to shift an active shared finish. This moves pending starts and changes the last step of running members. Individual pause and duration changes detach that timer.
* In a routine, add breaks between rounds. Enable Time budget to share an early finish across remaining steps. Use **Done** on the active step. This includes remaining breaks.
* Use the expand icon on the clock, timer or stopwatch and rotate the phone. Hold the lock control to unlock. Settings includes six themes and four full-screen styles.
* Save a stopwatch record, then select it under **Ghost stopwatch** to compare cumulative laps and the final time. In Saved sessions, search by name, tag or note, then choose **Compare & export** for date filters, a chart, fastest time, average, comparison and CSV or US Letter PDF sharing.
* Optional folder sync copies saved records to a private folder chosen in Files. Select the same iCloud Drive folder on both devices. Records and deletion markers merge when the app returns to the foreground or records change. Keep the folder private. Automatic history, active timers and alarms remain local.
* Alarm options include sleep planning, a gradual melody and snooze in minutes. Repeating alarms use the system weekly schedule. Timer alerts can use a PCM WAV under 30 seconds and 8 MB. Custom vibration and speech are foreground features.

## Device verification

The quick-start widget shares the Live extension. Test it on the Home Screen and in StandBy. The Shortcuts actions can be assigned to the Action button. Grant notification permission from the app first. Check foreground, locked, interrupted and offline runs on a phone before distribution. Verify snooze and audio with the phone locked.

The separate PlusWatch target uses WatchConnectivity to control the paired phone. The iPhone archive does not embed it yet. Register and sign the Watch identifier, embed the watch app and verify on a paired device before distributing. The browser preview illustrates the earlier layout and does not run native integrations.
