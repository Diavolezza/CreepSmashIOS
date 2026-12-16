# CloudKit – players online

The multiplayer page shows how many others have the app open ("7 andere online") and how many of them search for
random opponents ("1 Spieler sucht"). Game Center does not give an app these numbers (its match activity counts
every request of the last minute, the own ones too), so every open app keeps one record in the public CloudKit
database (`CreepSmash/OnlinePresence.swift`, switch `Features.onlinePresence`).

- Container: `iCloud.de.wanner-it.creepsmash.game` (registered by automatic signing; entitlement in
  `Config/CreepSmash.entitlements`).
- Record type `Presence`, one record per run of the app (record name `p-<random UUID>`, new at every start):
  `lastSeen` (date/time), `protocolVersion` (int64), `searching` (int64, 1 while searching for random
  opponents; added 16 Dec 2026). Nothing personal, no lasting device id.
- The app saves the record when it comes to the front and then every 30 seconds. It deletes the record when it leaves.
  Starting and ending a search saves it at once. The name of the last record is kept in UserDefaults; the next
  run deletes it first (a run quit from the app switcher or replaced by an update leaves its record behind). Counted are the records with `lastSeen` in the last 90 seconds,
  and the same `protocolVersion`, at most 100 ("100+"), without the own one; "searching" are those of them with `searching` = 1.
- Writing needs an iCloud account on the device; reading does not. Without the schema in production the
  query fails and the page shows neither line.

## Setting up the schema (once)

In the CloudKit Console (https://icloud.developer.apple.com) › container `iCloud.de.wanner-it.creepsmash.game`:

1. Environment **Development** › Schema › Record Types › **+**: name `Presence`, fields `lastSeen` (Date/Time)
   `protocolVersion` (Int(64)) and `searching` (Int(64)). Save.
2. Schema › Indexes › **+** for `Presence`: `lastSeen` **Queryable** (Sortable is optional). Save.
3. Security roles stay as they are (World: read, Authenticated: create, Creator: write).
4. **Deploy Schema Changes…** › Deploy to Production.

The same schema as a file: `docs/appstore/cloudkit/presence.ckdb`. With a management token from the console
(Settings › Tokens) it can be imported instead of steps 1–3:

    xcrun cktool save-token --type management
    xcrun cktool import-schema --team-id H2TPCP2Q8W --container-id iCloud.de.wanner-it.creepsmash.game \
        --environment development --file docs/appstore/cloudkit/presence.ckdb

Step 4 (deploy to production) is always done in the console.

## Privacy

The records leave the device. The privacy policy (`docs/appstore/web/privacy.html`) has a section on them,
the privacy manifest declares product interaction (not linked, app functionality), and App Store Connect
App Privacy says the same (published 16 Dec 2026). The schema is deployed to production (16 Dec 2026).

Screenshots in the Simulator: `-onlineCount N` shows N others online, `-searchActivity N` N of them searching
(with `-onlinePreview`).
