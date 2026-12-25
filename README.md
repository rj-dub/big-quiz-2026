# The Big Quiz of 2026

A live party quiz for a group in one room. One Windows computer runs it and shows the main screen, and everyone answers on their own phone over the same Wi-Fi. No accounts and nothing to install.

## Playing

1. Double-click `Start the quiz.cmd`. If Windows asks about network access, allow **Private networks**.
2. Click **Host a game**.
3. Everyone scans the QR code and picks a name.
4. Click **Start the quiz**.

## Rounds

1. 2026: the year in review
2. Guess the song (five random seconds of a clip streamed from Deezer, then a different bit at half time, so it needs the internet)
3. Draw it
4. A bit of everything
5. Who's that face? (skipped unless there are photos of at least 4 people)
6. Most likely to
7. The last lap

Any round can be switched on or off in the lobby.

Each game takes a fresh mix from a pool of over 300 questions, songs and drawings, starting with the ones that computer has shown least recently.

## Xbox controller

Connect one to the computer running the quiz and press any button. Keep the quiz window in front.

| Button | What it does |
| --- | --- |
| D-pad or left stick | Move around the buttons |
| A | Select |
| Menu | Next step |
| Y | Show the answer now |
| X | Replay that bit of the song |
| View | Sound effects on or off |
| B | Clear the selection |

Arrow keys and Enter work too.

## Files

| File | What it does |
| --- | --- |
| `quiz.html` | The whole game: main screen, phone screens and questions |
| `server.ps1` | Small web server that passes answers between the phones and the main screen |
| `Start the quiz.cmd` | Starts the server and opens the quiz |
| `Faces/` | Photos for the faces round, named after the person, like `Jo Bloggs.jpg` |

Photos in `Faces/` are ignored by git, so they are never uploaded.

## Changing the questions

Search `quiz.html` for `const BANK=`. The first answer in each list is the correct one; the quiz shuffles them on screen. Songs are in `const TRACKS=` just below.

## Testing

**Dev mode**, in the lobby's Set up box, lets the host jump to any round. Questions seen in dev mode don't count as played.
