# HemuLock

Send notifications and run scripts when system events occur (lock/unlock, sleep/wake, boot, shutdown).

![screenshots](https://s3.bmp.ovh/imgs/2022/08/15/7e2ec3c59efbf3e4.png)

这里有一份[中文文档](https://github.com/liopoos/HemuLock/blob/main/README_CN.md)。

## Requirements

- macOS 14 or later

## Installation

- Download DMG file from [Releases](https://github.com/liopoos/HemuLock/releases)
- Drop the .app to Application folder

Signature issue ⚠️

HemuLock is open source software and is safe, but due to Apple's strict inspection mechanism, you may encounter warning interception when opening it.

If you cannot open it, please refer to the Apple manual [Open a Mac app from an unidentified developer](https://support.apple.com/en-us/guide/mac-help/mh40616/mac), or perform local code signing.

Local code signing for macOS

Install Command Line Tools:

```shell
xcode-select --install
```

Open the terminal and execute:

```shell
sudo codesign --force --deep --sign - /Applications/HemuLock.app/
```

"replacing existing signature" indicates successful local signing.

## Bluetooth Auto Lock

1. Turn on **Auto Lock** in the menu bar or **Preferences → Auto Lock** and allow Bluetooth access when prompted.
2. Under **Select Device**, choose a Bluetooth LE device with regular advertisements and a stable identifier. Use the short ID and live signal strength to tell devices with the same name apart.
3. Check the signal at your desk and adjust the threshold if needed. The default is −80 dBm. A reading of −65 dBm is stronger. Lower the threshold if your Mac locks while you are still at your desk.

Choose a monitoring mode in **Preferences → Auto Lock → Monitoring Mode**.

- **Active Connection (default)** keeps listening for advertisements while connecting to the selected device, then normally reads its signal strength every two seconds. HemuLock falls back to passive scanning if the device does not accept connections, a connection or read fails, the device disconnects, or a connection or read takes more than 10 seconds. It retries on the next advertisement after 30 seconds.
- **Passive Scan** only listens for advertisements. Use this mode if an active connection interferes with other Bluetooth devices.

Both modes average up to five recent readings. Once the device reaches the threshold, your Mac locks by default after five seconds of sustained weak readings or 60 seconds without a signal. Set each duration independently in **Preferences → Auto Lock** (1–600 seconds). Recovery cancels a pending lock. Monitoring pauses when Bluetooth is off. After unlocking, the device must come near again before another lock can occur. HemuLock never unlocks your Mac.

During passive scanning, a device that stops advertising or changes identifiers can trigger a signal-loss lock. Search for `AutoLockMonitor` in **Preferences → General → Logs Folder** to troubleshoot. Exported settings include the selected device’s name and identifier.

## Events

HemuLock can listen to the following system events:

| Event         | Argument        |
| ------------- | --------------- |
| App Boot      | APP_BOOT        |
| Screen Sleep  | SCREEN_SLEEP    |
| Screen Wake   | SCREEN_WAKE     |
| System Sleep  | SYSTEM_SLEEP    |
| System Wake   | SYSTEM_WAKE     |
| System Lock   | SYSTEM_LOCK     |
| System Unlock | SYSTEM_UNLOCK   |
| System Shutdown | SYSTEM_SHUTDOWN |

### Historical Events

Starting from version 2.0.0, HemuLock supports historical events. All events are stored **locally** and can be viewed through the "Historical Events" menu item.

Currently, only the latest 12 historical records are displayed.

## Notifications

Choose one channel in **Preferences → Notify** or the menu bar notification submenu. Select **None** to disable third-party notifications.

- [Pushover](https://pushover.net/)
- [Bark](https://github.com/Finb/Bark)
- [Webhook](#webhook)

You can configure whether notifications are sent for system events and/or when Keep Awake is activated, separately.

If you need support for other notification services, please open an issue or submit a PR. :)

### Webhook

HemuLock supports sending HTTP POST webhooks to a custom URL when events are triggered. You can:

- Configure a custom webhook URL
- Optionally include system information in the payload
- Set a custom request timeout

Select Webhook in **Preferences → Notify**. Like other notification channels, Webhook sends only the system events selected in **Events**. Keep Awake and manual tests send `KEEP_AWAKE` and `TEST` respectively, with a `message` field.

## Access

Toggle the HTTP API in **Settings → Access** or **Features → Access** in the menu bar. The service is off by default and generates an access token on first use. It listens only on `127.0.0.1:8535` by default. If the port is busy, enter another port in Settings and click **Apply**.

Copy the token into the `TOKEN` environment variable to query the two read-only endpoints.

```sh
curl -H "Authorization: Bearer $TOKEN" http://127.0.0.1:8535/api/v1/status
curl -H "Authorization: Bearer $TOKEN" http://127.0.0.1:8535/api/v1/info
```

- `/api/v1/status` returns `hostname`, the current session’s lock state (`locked`), `lockedAt`, HemuLock’s active Keep Awake state (`keepAwake`), and the query time (`timestamp`). Times use ISO 8601. An unavailable session returns `locked: null`. If unlocked or HemuLock did not observe the lock event during this run, `lockedAt` is `null`.
- `/api/v1/info` returns `hostname`, `osVersion`, and HemuLock’s `appVersion`.
- Both endpoints return `401` for a missing or invalid bearer token. Regenerating the token immediately revokes the previous one. Regular exports omit the token. Enable the service again after importing settings.

With **Allow LAN access** enabled, devices on the same network can replace `127.0.0.1` with the displayed LAN IPv4 address. HTTP sends tokens and data in plain text. Use only on trusted networks and keep the port off the public internet. If the Mac is asleep or offline, or HemuLock has quit, a failed query leaves the lock state unknown.

## Script

When **Execute Script** is enabled, HemuLock runs the following file for selected events.

```
~/Library/Application Scripts/com.cyberstack.HemuLock/script.sh
```

If `script.sh` is missing, HemuLock runs the legacy file `script` in the same folder. If both files exist, only `script.sh` runs.

The event name is passed as the first argument (`$1`) to the script.

**Example script:**

```bash
#!/bin/bash

case $1 in
    SYSTEM_LOCK)
        echo "System locked"
        ;;
    SYSTEM_UNLOCK)
        echo "System unlocked"
        ;;
    SYSTEM_SLEEP)
        echo "System is sleeping"
        ;;
    SYSTEM_WAKE)
        echo "System woke up"
        ;;
    SCREEN_SLEEP)
        echo "Screen sleeping"
        ;;
    SCREEN_WAKE)
        echo "Screen woke up"
        ;;
    APP_BOOT)
        echo "HemuLock started"
        ;;
    SYSTEM_SHUTDOWN)
        echo "System shutting down"
        ;;
esac
```

## Keep Awake

HemuLock can prevent your Mac from sleeping using the system `caffeinate` utility. You can activate Keep Awake from the menu bar with the following duration options:

- 30 minutes
- 1 hour
- 4 hours
- 8 hours
- Custom durations (add up to five distinct durations in whole minutes in **Preferences → Awake**)
- Until 21:00 or 23:59 today
- Permanent (until manually stopped)

Choose a duration from **Keep Awake** in the menu bar to start a session. Removing a custom duration leaves the current session running.

A dot matching the lock appears at the bottom right of the menu bar icon while Keep Awake is active. You can also enable Keep Awake notifications in Preferences.

## Do Not Disturb

In Preferences → Do Not Disturb, add, edit, disable or delete schedules. Saving the first schedule turns on Do Not Disturb. The Features submenu lets you switch all schedules on or off together.

An amber dot appears on the menu bar lock while a schedule is in effect. The Keep Awake dot takes priority during a session. When the session ends, the amber dot returns if a schedule still applies.

- For example, pause event notifications from 01:00 to 10:00 Monday through Friday and pause event notifications and scripts from 03:00 to 08:00 on weekends. All matching schedules apply when they overlap.
- Schedules use local time at the event. Actions stop at the start time and resume at the end time. An overnight schedule belongs to its starting day, so Friday 22:00–07:00 includes early Saturday. All Day covers each selected calendar day.
- Only automatic HemuLock event actions are skipped. History, manual tests, Keep Awake and macOS Focus are unaffected. Skipped actions are never replayed.

## Upgrading from 2.x

- Legacy Do Not Disturb schedules are skipped. Add schedules in Preferences → Do Not Disturb.
- On first launch, the app migrates preferences and history. Scripts stay in place. The menu shows the latest 12 records.
- Every settings export includes the full Webhook URL. Check the URL for tokens and query parameters before sharing a backup.
- Notification credentials and the access token are stored in the app’s sandbox under Application Support, in `Credentials/credentials.json`. The file is owner-readable and writable and contains plain text. Exports omit credentials by default. Protect backups that include them.
- Local notification permission is optional and independent of remote push services. Login item status comes from macOS.
- Lock Now and Bluetooth Auto Lock both lock the screen without requesting system sleep.

## Event handling

History includes all events when recording is enabled. For selected events, notifications and scripts run independently with a snapshot of the settings. Actions may complete in any order. A failed action does not cancel the others. Network calls may not finish before sleep or shutdown.

Register an action in [EventActions.swift](HemuLock/EventActions.swift). This example calls an existing handler only when unlock events are selected.

```swift
EventAction("onUnlock", events: [.systemUnLock]) { context in
    try await handleUnlock(at: context.date)
}
```

## License

©MIT
