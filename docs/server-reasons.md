# Netrek server reason codes (SSS-213)

What a classic Netrek server tells the client when it ends a life, ends a
session, or refuses a connection, checked line by line against the server
source. This is the reference for the plain sentences Parallax will show.

**Source read:** [quozl/netrek-server](https://github.com/quozl/netrek-server),
branch `master`, commit
[`9d31c99dc220331b941b887b9bebd7dc18497bba`](https://github.com/quozl/netrek-server/tree/9d31c99dc220331b941b887b9bebd7dc18497bba)
(2026-07-12). This is the vanilla (Bronco) server that public servers such as
continuum.us.netrek.org run. Every `file:line` below is relative to that
commit; prefix with
`https://github.com/quozl/netrek-server/blob/9d31c99dc220331b941b887b9bebd7dc18497bba/`.

**Client read:** Parallax before its 1.0 release. **Engine read:**
[silentspice/NetrekServerLib](https://github.com/silentspice/NetrekServerLib)
before its 1.0 release.

## How the reason reaches the client

- `SP_YOU` (type 12) carries `short whydead` and `short whodead`
  (`include/packets.h:395-412`), big-endian, at byte offsets 28 and 30. It is
  resent whenever any field changes (`ntserv/genspkt.c:1140-1170`).
- `whydead` is **sticky**. It holds the reason for the *last* death and is
  not cleared when the player re-enters the game (no assignment in
  `ntserv/enter.c`). It is `0` (KLOGIN) only from slot assignment
  (`ntserv/main.c:201`) until the first death. So a client must only show the
  reason when it sees the player's own status change to exploding or dead, not
  whenever `whydead` is non-zero.
- `whodead` is the "who": usually the killer's slot number, but for KPLANET it
  is a **planet** number (`ntserv/daemon.c:3002`), for KWINNER it is the
  conquering player's slot (`ntserv/conquer.c:194`), and for many admin
  actions it is `0`.
- Codes 16, 17 and 18 are only sent to clients that asked for the
  `WHY_DEAD_2` feature (`ntserv/feature.c:60`). For every other client the
  server folds them back to 2, 5 and 11 (`ntserv/genspkt.c:1063-1075`).
  Parallax does not ask for it (`clientFeatures` in
  `Shared/Managers/ServerConnectionManager.swift:23` is
  `FEATURE_PACKETS, SHIP_CAP, SP_GENERIC_32, TIPS`), so Parallax will only
  ever see 0 to 15.
- The short-packet form `SP_S_YOU` (43) also carries a one-byte `whydead`
  (`include/packets.h:916-930`), but only for clients that request short
  packets. Parallax does not, so `SP_YOU` is the only source today.

### What "ends the session" means in the server

After a ship finishes exploding, `death()` (`ntserv/death.c:19-60`) sorts the
reason into two groups:

- **Life only** (`death.c:27-40`): the player goes back to team selection and
  can fly again.
- **Session ends** (`death.c:48-54`): sets `mustexit = 1` unless the player
  is an authorised admin observer. With `mustexit` set, the team mask the
  server sends is `0` (`ntserv/getentry.c:458-460`), so no team can be chosen.
  The server does **not** send a goodbye packet. It waits in POUTFIT until a
  timeout (`ntserv/daemon.c:1031-1070`: GHOSTTIME, 30 s by default, for KQUIT
  and KBADBIN; OUTFITTIME otherwise), then sends SIGTERM to the player's
  process, whose handler just closes the socket (`ntserv/socket.c:3231-3246`).
  From the client's side: the ship explodes, the team picker shows every team
  locked, and about 30 seconds later the TCP connection drops.
- Any value not listed is logged as a server bug and also ends the session
  (`death.c:55-59`).

## `whydead` codes (SP_YOU)

Defined in `include/struct.h:195-215`. "Set at" lists every assignment in the
tree (`grep` for the constant and for `p_explosion(` / `obliterate(` callers).

| Code | Constant | Defined | Set at | What happens to the player | Ends | Proposed sentence |
|---|---|---|---|---|---|---|
| 0 | `KLOGIN` | struct.h:196 | `ntserv/main.c:201` (slot assigned) | Not a death. Initial value until the first death. | n/a | (show nothing) |
| 1 | `KQUIT` | struct.h:197 | Self-destruct finished `ntserv/daemon.c:1757` (after CP_QUIT, `ntserv/socket.c:1724-1730`); observer quit `ntserv/redraw.c:172`; client failed binary verification `ntserv/redraw.c:67`; ban enforced `ntserv/main.c:860`; ignored the "read messages" check `ntserv/cluecheck.c:239`; team eject or ban vote `ntserv/ntscmds.c:336`; admin eject `tools/xtkill.c:133`, `xsg/modify.c:391`; sequencer eject-all `sequencer/sequencer.c:143`; INL player DB inconsistency `robots/inl.c:1546` | Ship explodes. `death.c:48` sets `mustexit`: no team can be picked, connection dropped after about 30 s. | **Session** | If Parallax sent the quit: "You left the game." Otherwise: "The server removed you from the game." (see note 1) |
| 2 | `KTORP` | struct.h:198 | `ntserv/daemon.c:2423` via `t_whydead()` `daemon.c:2231-2239` (killer owned the torpedo); also every KTORP2 folded by `genspkt.c:1071` | Ship explodes, back to team selection. | Life | "A torpedo destroyed your ship." |
| 3 | `KPHASER` | struct.h:199 | `ntserv/daemon.c:2908` | Ship explodes, back to team selection. | Life | "A phaser destroyed your ship." |
| 4 | `KPLANET` | struct.h:200 | `ntserv/daemon.c:3002` (`whodead` = planet number) | Ship explodes, back to team selection. | Life | "Planet defenses destroyed your ship." (can name the planet from `whodead`) |
| 5 | `KSHIP` | struct.h:201 | `ntserv/daemon.c:3630` (caught in another ship's explosion); also KSHIP2 folded by `genspkt.c:1072` | Ship explodes, back to team selection. | Life | "A nearby ship exploded and destroyed yours." |
| 6 | `KDAEMON` | struct.h:202 | `ntserv/daemon.c:3706` (game daemon shutting down) | Every player is exploded and their process gets SIGTERM straight away (`daemon.c:3701-3712`), so the socket usually closes before this code arrives. | **Session** | "The server shut down." |
| 7 | `KWINNER` | struct.h:203 | `ntserv/conquer.c:193` (end of the conquer parade, `conquer.c:216-220`, after one team takes the galaxy) | Every non-robot, non-admin ship explodes, including the winners, then the galaxy is reset (`conquer.c:205-214`). Back to team selection; may switch team without the usual confirm (`ntserv/getentry.c:258`). | Life (see note 2) | "{Team} conquered the galaxy. The game has restarted." (team from `whodead`'s slot) |
| 8 | `KGHOST` | struct.h:204 | `ntserv/daemon.c:1443` (no packets from client for GHOSTTIME while alive), `daemon.c:1001` (same, during pause), `daemon.c:1082` (observer) | Slot is "ghostbusted". `death.c:36` treats it as life only, but the client has already stopped responding; after KGHOSTTIME in POUTFIT the process is killed (`daemon.c:1043-1065`). | Session in practice | "Lost contact with the server." (the client will rarely receive this) |
| 9 | `KGENOCIDE` | struct.h:205 | `ntserv/daemon.c:3870` (team lost its last planet; only that team's living ships); `robots/inl.c:414` (INL) | Ship explodes, back to team selection; may pick a new team without confirm (`getentry.c:257`). | Life | "Your team lost its last planet. Choose a team to keep playing." |
| 10 | `KPROVIDENCE` | struct.h:206 | Team surrendered `ntserv/daemon.c:2843`; observer bumped to pick a team `daemon.c:2781`; sub-out `ntserv/main.c:403`; observer switching to player `ntserv/ntscmds.c:1076`; "read messages" warning nuke `ntserv/cluecheck.c:225`; robot or sequencer resets `robots/basep.c:524`, `robots/newbie.c:870`, `robots/inl.c:920,964,1128,1252,1390`, `sequencer/sequencer.c:85`; admin tools `tools/fun.c:229,365`, `tools/xtkill.c:285,323`, `xsg/modify.c:380`, `robots/inlcomm.c:153` | Ship removed by the server, back to team selection; may switch team without confirm (`getentry.c:259`). | Life | "The server reset your ship." |
| 11 | `KPLASMA` | struct.h:207 | `ntserv/daemon.c:2423` via `t_whydead()`; also KPLASMA2 folded by `genspkt.c:1073`; hockey robot `robots/puckmove.c:248,1166,1255` | Ship explodes, back to team selection. | Life | "A plasma torpedo destroyed your ship." |
| 12 | `TOURNEND` | struct.h:208 | Only the INL (league) robot: `robots/inl.c:1005` through `obliterate()` `inl.c:1555` | Every ship explodes at the end of a league game, back to team selection. | Life | "The tournament game has ended." |
| 13 | `KOVER` | struct.h:209 | **Never actually set.** Only caller `robots/pret.c:687` passes it to pret's `obliterate()`, which does not assign `p_whydead` (`pret.c:784-825`). | If received, `death.c:50` ends the session. | **Session** | "The game is over." |
| 14 | `TOURNSTART` | struct.h:210 | `ntserv/util.c:358` in `change_team()` (team balance `ntserv/balance.c:53`, INL swaps `robots/inlcomm.c:600,614,615`); INL game start `robots/inl.c:1468`; pre-T reset of weak starbases `robots/pret.c:805` | Ship explodes, back to team selection. With `change_team` the player has been moved to another team. | Life | "A new game is starting. Your ship has been reset." |
| 15 | `KBADBIN` | struct.h:211 | **Never set.** Handled at `death.c:51` and `daemon.c:1040`, but no code assigns it. A client that fails binary verification gets KQUIT (1) instead (`ntserv/redraw.c:62-86`). | If received, `death.c:51` ends the session. | **Session** | "This server does not accept the Parallax app." |
| 16 | `KTORP2` | struct.h:213 | `ntserv/daemon.c:2423` via `t_whydead()` when the credited killer is not the torpedo's owner (it was detonated by someone else; see the `@bug` note at `daemon.c:2233`) | As KTORP. Sent as 2 unless WHY_DEAD_2 negotiated. | Life | "A torpedo destroyed your ship." |
| 17 | `KSHIP2` | struct.h:214 | `ntserv/daemon.c:3628` (chain-reaction explosion credited to whoever killed the exploding ship) | As KSHIP. Sent as 5 unless WHY_DEAD_2. | Life | "A nearby ship exploded and destroyed yours." |
| 18 | `KPLASMA2` | struct.h:215 | `ntserv/daemon.c:2423` via `t_whydead()` (plasma, killer is not the owner) | As KPLASMA. Sent as 11 unless WHY_DEAD_2. | Life | "A plasma torpedo destroyed your ship." |

The server's own short labels for these are in `ntserv/daemon.c:4023-4043`
(`whydeadmess[]`, used in kill messages).

**Note 1: KQUIT covers very different events.** The code alone cannot tell
"you pressed quit" from "you were banned", "your team voted you out" or "your
app failed verification". In most of those cases the server also sends a
warning or message just before, for example "You are banned from the game,
goodbye." (`main.c:857`), "No customized binaries. Please use a blessed one."
(`redraw.c:78,84`), "You have been ejected from the game for not reading
messages" (`cluecheck.c:237`). Parallax should show its own sentence and, if a
server warning arrived in the last few seconds, show that text under it.

**Note 2: KWINNER and `genoquit`.** `death.c:41-47` ends the session after
KWINNER only if `genoquit` is non-zero and the pickup queue has at least that
many people waiting. `genoquit` is `0` in `ntserv/data.c:437` and nothing in
the tree reads it from `.sysdef`, so on a stock server KWINNER is life only.
A modified server could still set it.

## SP_BADVERSION reasons (type 21)

Packet is `struct badversion_spacket` (`include/packets.h:504-509`, py-struct
`!bbxx`): byte 0 type, **byte 1 `why`**, bytes 2-3 padding. Codes are in
`include/defs.h:512-522`. Each send is followed by the server closing the
connection, so every one of these ends the session.

| Code | Constant | Defined | Sent at | Meaning | Proposed sentence |
|---|---|---|---|---|---|
| 0 | `BADVERSION_SOCKET` | defs.h:513 | `ntserv/socket.c:1754-1767` (`checkVersion`, from `ntserv/main.c:170`) | Client's CP_SOCKET version is not `SOCKVERSION`. Process exits. | "This server uses a different version of the game." |
| 1 | `BADVERSION_DENIED` | defs.h:514 | `newstartd/newstartd.c:517-543` (IP on the denied list, `newstartd.c:297-301`); admin free-slot `tools/xtkill.c:94` | Connection refused by the listener, or slot freed by an admin. | "The server refused the connection." |
| 2 | `BADVERSION_NOSLOT` | defs.h:515 | `ntserv/main.c:184` when `findslot()` fails (see below); team eject vote `ntserv/ntscmds.c:327` (only when `eject_vote_vicious`, default 0, `data.c:432`); INL free-slot `robots/inlcomm.c:1247` | No place for you on that queue, or you were removed from your slot. | "The server has no room for you right now. Try again later." |
| 3 | `BADVERSION_BANNED` | defs.h:516 | `ntserv/main.c:145` (permanent ban, only when `ban_noconnect`, default 0, `data.c:429`); team ban vote `ntserv/ntscmds.c:378` (only when `eject_vote_vicious`) | Banned. | "You are banned from this server." |
| 4 | `BADVERSION_DOWN` | defs.h:517 | `ntserv/input.c:97` | The game daemon has gone down. | "The server shut down." |
| 5 | `BADVERSION_SILENCE` | defs.h:518 | `ntserv/input.c:115` | No update from the game daemon for 5 s. | "The server stopped responding." |
| 6 | `BADVERSION_SELECT` | defs.h:519 | `ntserv/input.c:118` | Internal `select()` error on the server. | "The server had a problem and closed the connection." |

`ntserv/main.c:475-479`: `exitGame(reason)` also sends SP_BADVERSION with
whatever is in `p_disconnect` (`ntserv/getname.c:66`, `ntserv/getentry.c:233`,
`ntserv/input.c:98`). Admins can put any number there with `tools/setship.c:274`,
so a client should have a fallback sentence for unknown codes, for example
"The server closed the connection." The comment at `defs.h:520-522` notes the
classic COW and XP clients show "invalid version" for 0 and "cannot play now"
for 1 to 6.

## SP_QUEUE (type 13)

`struct queue_spacket` (`include/packets.h:414-418`, `!bxh`): byte 0 type,
byte 1 pad, bytes 2-3 signed `short pos`. Sent by `sendQueuePacket()`
(`ntserv/genspkt.c:2597-2606`) only from `findslot()` while no slot is free.
`pos` is not always a queue position:

| `pos` | Sent at | Meaning | Proposed sentence |
|---|---|---|---|
| small number (count of people ahead) | `ntserv/findslot.c:184,194` | Waiting in the normal queue. | "The server is full. You are number {pos} in line." |
| 1000 + n | `ntserv/findslot.c:130` | n connections from your IP address are already playing, more than the allowed `duplicates` (default 3, `data.c:434`). Waits until one leaves. | "Too many players from your network are already on this server. Waiting for one to leave." |
| 2000 + n | `ntserv/findslot.c:111` | n other connections from your IP address are already waiting in the queue. | "Someone on your network is already waiting for this server." |
| seconds remaining | `ntserv/findslot.c:97` | Temporary ban: the client is held until the ban runs out. Indistinguishable on the wire from a queue position. | (cannot be told apart; see Unknown) |

## Connection refusals before a slot is assigned

In order of the connection's life (`newstartd` accepts, forks `ntserv`, which
runs `ntserv/main.c:113-187`):

| Situation | Where | Client is told | Proposed sentence |
|---|---|---|---|
| IP on the denied parties list | `newstartd/newstartd.c:297-301` | SP_BADVERSION 1, then close after 2 s | "The server refused the connection." |
| Listener at its process limit | `newstartd/newstartd.c:305-309` | **Nothing**, socket closed | "Could not join the server. Try again later." |
| Fork failure | `newstartd/newstartd.c:320-325` | **Nothing**, socket closed | "Could not join the server. Try again later." |
| Permanent ban, `ban_noconnect` on | `ntserv/main.c:140-150` | SP_BADVERSION 3 | "You are banned from this server." |
| No CP_SOCKET within 30 s, or client disconnects first | `ntserv/main.c:153-169` | **Nothing**, process exits | "The server did not answer." |
| Wrong CP_SOCKET version | `ntserv/main.c:170-173`, `socket.c:1754-1767` | SP_BADVERSION 0 | "This server uses a different version of the game." |
| Queue closed (`QU_OPEN` off) | `ntserv/findslot.c:88` then `main.c:182-187` | SP_MOTD (already sent at `main.c:179`), then SP_BADVERSION 2 | "The server has no room for you right now. Try again later." |
| Wait queue itself full | `ntserv/findslot.c:155-159` then `main.c:184` | SP_BADVERSION 2 | same |
| Too many connections from one IP and `deny_duplicates` on (default 0, `data.c:435`) | `ntserv/findslot.c:124-128` | SP_BADVERSION 2, and the IP is added to the deny list, so the next attempt gets 1 | same |
| Daemon went down while queued | `ntserv/findslot.c:99,113,133,199-202` | SP_BADVERSION 2 | same |
| Temporary ban and not on the observer queue | `ntserv/findslot.c:90-103` | Held with SP_QUEUE (seconds left) | see SP_QUEUE |
| Banned player who still gets in | `ntserv/main.c:455`, `main.c:882-896`, `main.c:855-862` | Warning "You are banned from the game, goodbye.", ship exploded with KQUIT | "You are banned from this server." |

## Parallax and NetrekServerLib today

- `Shared/Communication/PacketAnalyzer.swift:261-285` (SP_YOU): reads
  `whydead` as a big-endian 16-bit value at bytes 28-29 and `whodead` at
  30-31. Matches the server layout. Passed through `Universe.updateMe` into
  `Player.whyDead` (`Shared/Model/Player.swift:57`, `:396`). Stored as a
  plain `Int?`, nothing reads it yet.
- `PacketAnalyzer.swift:287-293` (SP_QUEUE): reads `pos` from bytes 2-3 as
  `UInt16` into `Universe.waitQueue`. Offset is right. Signedness does not
  matter for the values the server sends (all positive, under 32768).
- `PacketAnalyzer.swift:401-403` (SP_BADVERSION): reads `data[2]` into
  `why` and then does nothing with it.
- NetrekServerLib `Sources/NetrekServerLib/Enumerations/WhyDead.swift:10-22`:
  `none 0, quit 1, torpedo 2, laser 3, planet 4, explosion 5, genocide 9,
  plasma 11, detTorp 16`. Sent in SP_YOU at
  `Sources/NetrekServerLib/Communication/Packets.swift:346`. The engine has no
  SP_BADVERSION at all.

## Mismatches

1. **Parallax reads the SP_BADVERSION reason from the wrong byte.**
   `PacketAnalyzer.swift:402` uses `data[2]`; the server puts `why` in byte 1
   (`include/packets.h:504-509`, `!bbxx`). Byte 2 is padding and is always 0,
   so as written every refusal would look like code 0 ("wrong version"). Must
   be `data[1]` before any sentence is wired to it.
2. **Issue: 15 is not "rejected client binary" in practice.** `KBADBIN` (15)
   is defined and handled but never assigned anywhere in the server. A client
   that fails binary verification is exploded with `KQUIT` (1) plus a warning
   text (`ntserv/redraw.c:62-86`). Parallax should expect 1, not 15, when a
   server refuses its binary.
3. **Issue: 12-14 are not all tournament codes.** 12 is `TOURNEND` and 14 is
   `TOURNSTART`, but 13 is `KOVER` ("game over"), which is never actually set
   and, if it were, ends the session rather than the life. Also 14 is used for
   team balancing (`util.c:358`), not only tournament start.
4. **Issue: 7 is "killed by a winner" and hits everyone, not just losers.**
   On a galaxy conquest all non-robot ships explode with `KWINNER`, including
   the winning team (`conquer.c:186-201`). The suggested sentence ("Federation
   conquered the galaxy. The game has restarted.") fits; just do not word it
   as "you lost".
5. **Issue: 1 "quit" is far broader than quitting.** It is also ban, eject,
   failed binary check, clue check failure and admin removal. It is the only
   common life-ending code that ends the session.
6. **Issue omits 0, 6, 10 and 16-18.** 0 `KLOGIN` (not a death), 6 `KDAEMON`
   (server shutting down, ends session), 10 `KPROVIDENCE` (server reset your
   ship, very common: surrenders, observer switches, robot resets), and
   16-18 (WHY_DEAD_2 only, never seen by Parallax today).
7. **Issue: 5 "explosion" is specifically another ship's explosion** (being
   too close when a ship blew up), not a generic explosion.
8. **NetrekServerLib uses `genocide` (9) where classic uses `winner` (7) or
   `providence` (10).** `Universe.swift:443` (losing team in `broncoLoss`) is
   consistent with classic genocide, but `empireWin` (`Universe.swift:455`)
   explodes every non-winner with `.genocide` and the two galaxy resets
   (`Universe.swift:510`, `:563`) explode **every active player** with
   `.genocide`. Classic sends 7 to everyone on a conquest and 10 or 14 for a
   reset. If Parallax keys a sentence off 9, offline games will say "your team
   lost its last planet" to the winners.
9. **NetrekServerLib defines `detTorp = 16` but never uses it** and never
   negotiates WHY_DEAD_2. Harmless today; if it is ever set, a classic-style
   client that did not ask for WHY_DEAD_2 would get a code it does not expect.
10. **NetrekServerLib is missing 6, 7, 8, 10, 12-15.** Fine for an offline
    engine, but Parallax's sentence table must not assume the enum is the full
    set; the real servers send these.
11. **Naming only:** NetrekServerLib's `laser` (3) is the classic `KPHASER`.

The values 1, 2, 3, 4, 5, 9 and 11 from the issue are confirmed, with the
caveats above.

## Unknown or unverified

- **Live servers may run a different build.** This checks one commit of the
  vanilla server. I did not check what version any particular public server
  runs, or whether it has local patches (for example a non-zero `genoquit`).
- **Temporary-ban SP_QUEUE values cannot be told apart** from queue
  positions. `findslot.c:97` sends seconds remaining in the same field. No
  flag marks it.
- **How the classic clients word these.** I only read the server. The
  `defs.h:520-522` comment says COW and XP show "invalid version" for 0 and
  "cannot play now" for 1-6; I did not open the COW or XP sources to confirm
  their exact text or their `whydead` handling.
- **OUTFITTIME** is `3 * AUTOQUIT` seconds (`ntserv/daemon.c:407`,
  `include/defs.h:158`, so 180 s) assuming the default `UPDATE`; I did not
  check whether `AUTOQUIT` is overridden by `.sysdef` on any server.
- **KDAEMON arrival.** Whether the client ever receives an SP_YOU with 6
  before the socket closes depends on timing; the code sends SIGTERM in the
  same loop (`daemon.c:3706-3712`). Not tested.
- **Paradise or other server families** (not the vanilla/Bronco server) were
  not checked and may use other codes.
