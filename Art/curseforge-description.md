DMme opens each whisper conversation in its own window, so you don't have to scroll back through trade chat to find what someone said.

Works on Retail (12.1.7) and Forever.

## What it does

### Windows and tabs
Each whisper opens in a small window. You can keep all conversations in one window with a tab per person, or give each person a separate window that you move and resize. With one conversation open, the tab strip is hidden.

### Long messages
You can type up to 1000 characters. The text box grows as you type, and DMme sends a long message as several whispers in order. You see it as one message, and so does the other person if they have DMme 1.7.0 or newer. Without DMme they get the separate whispers.

### Search
Click History on a window, or press Ctrl+F in the text box, to search the conversation. The search covers this session and your saved history. Right-click History to open the full History window.

### Battle.net friends
Whispers from Battle.net friends open in DMme too, with the character they're playing at the moment. Battle.net messages can have their own sound.

### Starting a conversation
Right-click a name in chat, a portrait or a raid frame and pick Open Whisper Window. You can also open the Friends tab in DMme's list and click someone who's online. On Forever, DMme uses the player's full two-part name.

### Themes
Dark is a plain modern style. Forever matches the game's chat and dialog frames, and Midnight is a darker version of that. The text size can be changed separately.

### Quick replies
Save replies you send often, like "brb" or "inv please", and pick them from a button on each window. A click puts the reply in the text box, and Shift-click sends it at once. You can reorder them, and you can turn off the Shift-click safety in settings.

### Emoji and links
`:)`, `<3` and `:fire:` show as emoji, and the emoji button in the text box has the rest. Clicking a link in a message opens a box where you can copy it.

### Combat
If a whisper arrives during combat, its window waits until the fight is over. The minimap button still lights up, and the whisper still shows in your normal chat tabs. That happens even if you've hidden whispers from the main chat, and you can turn it off.

### Battlegrounds and arenas
The game doesn't let addons send whispers in battlegrounds and arenas, so DMme pauses there. Whispers show in your normal chat, and you answer them there with your usual Reply key. They still go in the whisper list and your history, and when you leave you get a summary of who whispered you. If the game hid a whisper from DMme during the match, it's added to your history afterwards, even if you used `/reload`. You can turn the pause off in Settings → General.

### Spam filter
Whispers from gold sellers and boosting ads don't open a window. Friends, guildmates, your group and people you're already talking to are never filtered. You can edit the word list, and Settings → Chat → Show blocked lists what was blocked or muted in the last 7 days.

### Muting
Right-click a name and choose Mute whispers. A mute lasts 1 hour, 24 hours, a week, a month or until you remove it. Muted whispers don't open a window, play a sound or show in your main chat, and the other person isn't told. You can unmute early from the same menu or from Settings → Chat → Show muted.

### Class colors and Who
Names, messages and tabs use the player's class color. Click Who to put their level, race, class and guild in the window header, and hover over the name for more.

### Unread whispers
The minimap button glows and shows how many conversations have unread whispers. Click it for a list of everyone you've talked to this session, with their last message. Middle-click or Shift-click marks everything as read. The list is kept through `/reload` and cleared when you log out.

### Floating button
If a minimap addon hides your minimap buttons, you can turn on a separate DMme button instead. Drag it where you want it and resize it with Ctrl and the mouse wheel. It's off by default.

### Delivery notices
If a whisper isn't delivered because the player is offline, the conversation says so. Their away and busy replies show there too, and so does a line when they come online or log off. These notices are saved in your history.

### Typing shortcuts
Up and Down in the text box bring back messages you sent before, as in the main chat. With Reply key opens DMme turned on, your Reply key (R by default) answers the last whisper in DMme. With Move /w and /r to DMme turned on, typing `/w name` or `/r` in the main chat opens the DMme window. `/dm r hello` replies to whoever whispered you last.

### Pinning
Right-click a name and choose Pin to top of list. Pinned people stay at the top of the whisper list, and their tabs come first.

### Busy auto-reply
Turn on the auto-reply and write your own message, for example "In a dungeon, back in 20". Each person who whispers you gets it once, and it turns off when you log in again.

### Fading and taskbar flash
Windows can fade out when nothing is happening and come back when you hover over them or type. When the game is in the background, a new whisper flashes the WoW icon on the taskbar.

### Key bindings
DMme has its own section under Keybindings. You can bind keys to show or hide the windows, reply to the last whisper, open the whisper list, switch tabs, go to the next unread whisper, close or minimize the current window, mark everything as read and turn the busy auto-reply on or off. The settings have a button that opens it.

### History
History is off by default. With it on, DMme saves your whispers between sessions, and you can browse, search and copy them in the History window. You choose how long they're kept, from a day to forever, and whether to save everyone's whispers or only those from friends, guild, Battle.net friends and pinned people.

### Settings
Settings has four tabs: General, Look, Chat and History. There you choose between tabs and separate windows, what the X button closes, the whisper sound, window size and colors. You can also pick which buttons each window shows (Party Invite, Who, History and search, Quick replies, and Guild Invite if you want it) and hide whispers from the main chat. On Retail, DMme is also in the addon menu by the minimap.

## Commands

| Command | What it does |
|---|---|
| `/dm` | Open settings |
| `/dm open <name>` | Start a conversation with someone |
| `/dm r [message]` | Open the conversation with whoever whispered you last, and send the message if you add one |
| `/dm list` | Show this session's conversations |
| `/dm read` | Mark all whispers as read |
| `/dm friends` | Show online friends, click one to chat |
| `/dm history` | Browse saved conversations |
| `/dm mute <name> [1h\|24h\|week\|month\|forever]` | Mute someone's whispers |
| `/dm unmute <name>` | Unmute someone |
| `/dm pin <name>` | Pin someone to the top of the whisper list (again to unpin) |
| `/dm busy [message\|off]` | Turn the busy auto-reply on or off, or set its message |
| `/dm tabs` | Switch between tabs and separate windows |
| `/dm theme dark\|forever\|midnight` | Switch the look |
| `/dm button [size\|reset]` | Show, resize or reset the floating button |
| `/dm help` | Show every command |

`/dmme` works too.

Emoji images are [Twemoji](https://github.com/twitter/twemoji), CC-BY 4.0.
