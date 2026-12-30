# DMme 1.14.1

- When the game blocks a whisper from DMme outside battlegrounds, the message now says that it often happens during boss fights and that you can try again after the fight. Before, it sounded like you couldn't whisper anywhere in the dungeon.
- That message shows once instead of every time you press Enter. Your text stays in the DMme box, and the normal chat box still opens to the same person.

# DMme 1.14.0

- Tooltips are shorter. Tabs, the minimap button and the floating button now say "Hold Shift for controls", and holding Shift shows what the clicks and drags do.
- Hovering a tab or a name in the whisper list shows the player's level, class, guild and zone, when DMme knows them.
- The whisper list tooltip also tells you that right-click opens the player menu and Shift-click keeps the list open.
- All tooltips have the same layout and colours, and the longer ones in Settings no longer break lines in odd places.
- In Forever, Gray and Midnight the icon, title and X are now centred in the header of every DMme window.
- The grey hint text in the search and message boxes is easier to read.

# DMme 1.13.1

- The header of whisper windows is a little lower in Forever, Gray and Midnight, so the messages get more room.
- The space around the class icon is now the same above, below and to the left. It could be off by a few pixels, depending on your UI scale.
- The class colour frame around the icon has the same thickness on all four sides. One side was sometimes twice as thick.

# DMme 1.13.0

- New Gray theme. It is the Forever look as it was until now, with the grey window border.
- Forever now has a gold border, like the character frame, and a slightly warmer header.
- In Forever, Gray and Midnight the class icon in the window header has the same space on every side. It used to touch the top and left edge of the border. The header is a few pixels taller in these themes to make room.
- /dm theme gray (or grey) switches to the new theme.

# DMme 1.12.1

- The History and Settings windows, the copy box in History, the muted list and the spam words list now move as soon as you drag them, like the whisper windows.

# DMme 1.12.0

- With the tabbed window you can drag a tab off the tabs to give that conversation a window of its own. The window follows the mouse until you let go. Drag a tab onto another window's tabs or title bar to move it there; that spot gets an outline while you hold it over it. New whispers still open in the main window.
- While there is more than one tabbed window, each one shows its tabs, also with a single conversation in it, so you can always drag it back.
- With "X closes all tabs" on, the X closes the tabs of that window only.
- Whisper windows and tabs start moving as soon as you drag them. Before, the mouse had to move a little before the window followed.

# DMme 1.11.0

- New "Copy Armory Link" in the right-click menu on player names. It shows the character's Armory page address, ready to copy with Ctrl+C and paste in your browser. It works for EU and US characters and can be turned off in Settings > Right-click menu on names.

# DMme 1.10.1

- Shift-clicking a name in a DMme window while the chat box is open no longer breaks /target. The game blocked /target Name afterwards because an addon had written in the chat box. Now a small box shows the name to copy with Ctrl+C, and you paste it with Ctrl+V. In a DMme reply box the name is put in directly.

# DMme 1.10.0

- /r in the main chat box works again with "Hide whispers from main chat" on. The game didn't know who last whispered you, so /r did nothing. Now it opens DMme with that person, and any text after /r goes into the box.
- "Keep history for" has two new choices: 3 months and 6 months. Also /dm keep 3months and /dm keep 6months.
- New /dm stats shows how many messages are saved, the oldest one, the longest conversation, how long the cleanup at login took and how much memory DMme uses.

# DMme 1.9.1

- Loads on the Midnight 12.2.0 PTR.

# DMme 1.9.0

- DMme now pauses in battlegrounds and arenas, where the game doesn't let addons whisper. Whispers show in the normal chat there, no windows open, and the Reply key works the normal way. Whispers the game hid from DMme during the match are added to your history afterwards, without flashing as new. You can turn the pause off in Settings > Windows.
