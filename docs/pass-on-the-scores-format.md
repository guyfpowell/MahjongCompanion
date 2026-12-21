# "Pass on the scores" file format

Version 1. This is the spec for the file MahjTally writes and reads when people pass their scores on. The iOS app and the Android app both follow it.

## The basics

| | |
|---|---|
| Extension | `.mahjtally` |
| MIME type | `application/json` |
| iOS type identifier | `com.mahjtally.book` |
| Encoding | UTF-8 JSON, one object, no BOM |
| Version | top-level `"formatVersion": 1` |

Rules for every value in the file:

- **Dates** are ISO 8601 strings in UTC with a `Z` suffix, e.g. `"2026-12-19T12:15:00Z"`. Write whole seconds. When reading, also accept fractional seconds (`"2026-12-19T12:15:00.250Z"`).
- **Money** is an integer number of cents. A `$5` limit is `500`. Never a float or a decimal string.
- **IDs** are UUID strings, e.g. `"3F2504E0-4F89-41D3-9A0C-0305E82C3301"`. Read them case-insensitively. Keep them exactly as read when you write them back, because the app uses them to match players, sessions and payments between phones.
- **Enums** are lowercase strings. Never integers. Read them case-insensitively, write them lowercase.
- **Field names** are camelCase and fixed by this document, not by any programming language's property names.
- **Optional** fields may be missing. Unless stated, a missing optional field and a `null` mean the same thing.
- **Unknown fields must be ignored** on read, at every level. Don't copy them back out.

### Reading a file

1. Parse the JSON. If it isn't a JSON object with an integer `formatVersion`, it isn't a MahjTally file.
2. If `formatVersion` is higher than you support, stop and show: **"This was sent from a newer version of MahjTally. Update the app to add these scores."** Don't try to read the rest.
3. Otherwise read the file as described below.

(The first TestFlight builds of the iOS app wrote a different, zlib-compressed file, extension `.mahjongbook`. That isn't part of this format. The iOS app still opens it. A file whose first byte isn't `{` is not this format.)

## Top level

| Field | Type | Meaning |
|---|---|---|
| `formatVersion` | integer | Always `1` for this version. |
| `sentAt` | date | When the file was made. |
| `sender` | string, optional | The sender's name, if they have set one. |
| `sessions` | array of Session | Every finished session. A session still being played is not included. |
| `crew` | array of Crew member | The sender's saved players ("Your group"). |
| `paidPayments` | array of string | Keys of settle-up payments that have been ticked as paid. See "Payment keys". |
| `houseRules` | Rules, optional | The rules new sessions start with. |
| `houseRulesChangedAt` | date, optional | When `houseRules` last changed. The newer of two copies wins. |

## Session

One stretch of play, up to 24 hours from its first recorded hand.

| Field | Type | Meaning |
|---|---|---|
| `id` | UUID | The session. |
| `startedAt` | date | When the session was opened. |
| `firstHandAt` | date, optional | When the first hand was recorded. |
| `endedAt` | date, optional | When the session ended. Files only hold ended sessions, so it is normally present. |
| `modifiedAt` | date, optional | When the session last changed (for example a corrected hand). Decides which copy wins when both phones have the session: the later of `modifiedAt`, `endedAt` and `firstHandAt`, falling back to `startedAt`. |
| `countedAsFree` | boolean, optional | Whether the session has used one of the sender's free sessions. Android may ignore it. |
| `lineUps` | array of Line-up | The groups of players who sat down in turn. Usually one. |
| `addedTables` | array of Table result, optional | Results from other tables added to this session. Omit it if you have none. |

## Line-up

Three, four or five players at a table, their rules and their hands.

| Field | Type | Meaning |
|---|---|---|
| `id` | UUID | The line-up. |
| `players` | array of Player | Three, four or five players. Position is the seat: index 0 starts as East, then South, West, North. With three players North is empty and nobody sits out. With five, a fifth player sits out each hand. A session can mix line-ups of 3, 4 and 5 players. |
| `rules` | Rules | The rules this line-up played under. |
| `events` | array of Event | Everything that happened, in order. |
| `handSetups` | array of Hand setup, optional | Who sat out and who they bet on, for hands that differ from the default rotation. |
| `started` | boolean | `false` while the line-up is still on "Take your seats". Finished sessions have `true`. |
| `customLimitCents` | integer, optional | The last custom loss limit typed in, in cents (a whole number of dollars). |
| `otherLimitSelected` | boolean, optional | Whether "Other" was the selected loss limit option. |

### Player

| Field | Type | Meaning |
|---|---|---|
| `id` | UUID | The same id is the same person everywhere, and is the crew member's id when they are in `crew`. Balances are added up across line-ups by this id. |
| `name` | string | The name at the time. |

## Rules

| Field | Type | Meaning |
|---|---|---|
| `lossLimitCents` | integer or `null` | The most a player may lose in a game, in cents (the "pie"). `null` means no limit. Always written. If the field is missing, read it as `500`. |
| `jokerlessDoubles` | boolean | A win with no jokers doubles its value. Missing means `true`. |
| `hotWall` | boolean | A discard thrown into the hot wall costs the thrower 4 times the value and the others pay nothing. Missing means `false`. |
| `sitterOutBets` | boolean | With five players, the one sitting out may bet on who wins. Missing means `true`. |

## Event

One entry in the game log. `type` says which kind it is, and only the fields that kind uses are written. Seats are indexes into the line-up's `players`. Values are the number printed on the card, in cents (a 25 card is `25`).

| `type` | Fields used | Meaning |
|---|---|---|
| `win` | `winner`, `source`, `from`, `valueCents`, `jokers`, `thrownInHotWall` | A hand won. Ends the hand. |
| `wallgame` | none | Nobody won. Ends the hand. |
| `abandoned` | `caller` | The hand was abandoned by this seat. Ends the hand. |
| `wrongtilenamed` | `by`, `winner`, `valueCents` | `by` named the wrong tile for `winner`'s win. Ends the hand. |
| `falsemahjong` | `by`, `survivor`, `valueCents` | `by` called mahjong wrongly. `survivor` is the seat that is paid. Ends the hand. |
| `wrongchallenge` | `by`, `to` | A wrong challenge. `by` pays `to` 50 cents. Does not end the hand. |
| `markeddead` | `player` | The seat is dead for the rest of this hand. Does not end the hand, no payment. |

An event type you don't recognise can't be skipped safely, so treat the file as unreadable.

### Event fields

| Field | Type | Meaning |
|---|---|---|
| `type` | string | One of the types above. Required. |
| `winner` | integer | Winning seat. |
| `source` | string | `"discard"` (won on another player's discard) or `"selfpick"`. |
| `from` | integer | For `source: "discard"`: the seat that threw the tile. |
| `valueCents` | integer | The card value, in cents. |
| `jokers` | string | `"withjokers"`, `"jokerless"` or `"singlesandpairs"`. Singles and pairs hands never double, even without jokers. |
| `thrownInHotWall` | boolean, optional | The winning discard went into the hot wall. Missing means `false`. |
| `caller`, `by`, `survivor`, `to`, `player` | integer | Seats, as used by the types above. |

### Hand setup

| Field | Type | Meaning |
|---|---|---|
| `hand` | integer | Zero-based hand number. |
| `sitter` | integer, optional | The seat sitting out this hand, if not the default one. |
| `bet` | integer, optional | The seat the sitter-out bet on. |
| `noBet` | boolean, optional | `true` if the sitter-out explicitly chose "No bet". If both `bet` and `noBet` are missing, it isn't decided yet. |

## Crew member

| Field | Type | Meaning |
|---|---|---|
| `id` | UUID | The person. |
| `name` | string | Their name. |
| `archived` | boolean | Hidden from the "Your group" list. |
| `addedAt` | date | When they were added. |
| `modifiedAt` | date, optional | When the name or `archived` last changed. The newer change wins. |

## Table result

Another table's results, added to a session.

| Field | Type | Meaning |
|---|---|---|
| `id` | UUID | The table. |
| `endedAt` | date | When the table ended. |
| `players` | array of Player | The table's players. |
| `balancesCents` | array of integer | Each player's balance for the session, in cents, in the order of `players`. Negative means they lost. |
| `wins` | array of integer | Each player's wins, in the order of `players`. |
| `handCount` | integer | Hands played. |

## Payment keys

`paidPayments` holds one string for each settle-up payment that has been ticked as paid. A key is made from the session, the payer, the payee and the amount in cents, joined with `|`:

```
<session id>|<payer player id>|<payee player id>|<amount in cents>
```

The three ids are written as **uppercase** UUID strings, and the amount is a plain integer, so a $1.50 payment is `...|150`. A payment's amount is worked out from the session's totals (the fewest payments that settle everyone), so a key only matches while the session's results are unchanged.

Keep the keys you don't understand and write them back unchanged. Merging two files is a set union: a payment ticked on either phone stays ticked.

## Merging

Nothing is ever removed by opening a file. Sessions, players and payments are matched by id and new ones are added. A session that is on both phones keeps the copy that changed last, and a tie keeps the receiver's. A session being played on the receiving phone is left alone.

## Complete example

```json
{
  "formatVersion": 1,
  "sentAt": "2026-12-19T12:15:00Z",
  "sender": "Priya",
  "sessions": [
    {
      "id": "6D0A4A52-8B9E-4D3B-A8F1-2C7E5A1B9C01",
      "startedAt": "2026-12-18T18:30:00Z",
      "firstHandAt": "2026-12-18T18:42:10Z",
      "endedAt": "2026-12-18T22:05:00Z",
      "modifiedAt": "2026-12-18T22:05:00Z",
      "countedAsFree": false,
      "lineUps": [
        {
          "id": "0B7C1E6A-2F4D-4C58-9B63-7A1D0E9F3A02",
          "players": [
            { "id": "A1111111-1111-4111-8111-111111111111", "name": "Linda" },
            { "id": "A2222222-2222-4222-8222-222222222222", "name": "Priya" },
            { "id": "A3333333-3333-4333-8333-333333333333", "name": "Joan" },
            { "id": "A4444444-4444-4444-8444-444444444444", "name": "Bev" }
          ],
          "rules": {
            "lossLimitCents": 500,
            "jokerlessDoubles": true,
            "hotWall": false,
            "sitterOutBets": true
          },
          "events": [
            { "type": "win", "winner": 2, "source": "selfpick", "valueCents": 25, "jokers": "withjokers", "thrownInHotWall": false },
            { "type": "win", "winner": 0, "source": "discard", "from": 3, "valueCents": 30, "jokers": "jokerless", "thrownInHotWall": false },
            { "type": "wrongchallenge", "by": 1, "to": 2 },
            { "type": "markeddead", "player": 3 },
            { "type": "wallgame" },
            { "type": "win", "winner": 1, "source": "discard", "from": 0, "valueCents": 50, "jokers": "singlesandpairs", "thrownInHotWall": false },
            { "type": "wrongtilenamed", "by": 3, "winner": 2, "valueCents": 25 },
            { "type": "falsemahjong", "by": 0, "survivor": 1, "valueCents": 35 },
            { "type": "abandoned", "caller": 2 }
          ],
          "started": true
        }
      ],
      "addedTables": [
        {
          "id": "5C9E2B14-7A3D-4E80-B1F6-9D2A4C6E8F03",
          "endedAt": "2026-12-18T21:50:00Z",
          "players": [
            { "id": "B1111111-1111-4111-8111-111111111111", "name": "Ruth" },
            { "id": "A4444444-4444-4444-8444-444444444444", "name": "Bev" }
          ],
          "balancesCents": [100, -100],
          "wins": [1, 0],
          "handCount": 9
        }
      ]
    }
  ],
  "crew": [
    { "id": "A1111111-1111-4111-8111-111111111111", "name": "Linda", "archived": false, "addedAt": "2026-03-02T19:00:00Z" },
    { "id": "A2222222-2222-4222-8222-222222222222", "name": "Priya", "archived": false, "addedAt": "2026-03-02T19:00:00Z", "modifiedAt": "2026-06-10T08:30:00Z" },
    { "id": "A3333333-3333-4333-8333-333333333333", "name": "Joan", "archived": false, "addedAt": "2026-03-02T19:00:00Z" },
    { "id": "A4444444-4444-4444-8444-444444444444", "name": "Bev", "archived": true, "addedAt": "2026-03-09T19:00:00Z", "modifiedAt": "2026-11-01T10:00:00Z" }
  ],
  "paidPayments": [
    "6D0A4A52-8B9E-4D3B-A8F1-2C7E5A1B9C01|A4444444-4444-4444-8444-444444444444|A1111111-1111-4111-8111-111111111111|150"
  ],
  "houseRules": {
    "lossLimitCents": 500,
    "jokerlessDoubles": true,
    "hotWall": false,
    "sitterOutBets": true
  },
  "houseRulesChangedAt": "2026-03-02T19:05:00Z"
}
```
