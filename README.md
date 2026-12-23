# Quran for Omarchy — القرآن الكريم

Listen to the Holy Quran from your [Omarchy](https://omarchy.org) bar and follow along ayah by ayah. Keep a daily reading target and get reminded to read.

![Quran for Omarchy](showcase.png)

## Features

- **All 114 surahs.** Search by number, Arabic name or transliteration.
- **20 reciters**, including Alafasy, Abdul Basit (Mujawwad and Murattal), Al-Husary, Al-Minshawi, As-Sudais, Ash-Shuraim, Maher Al-Muaiqly, Ash-Shatri and Al-Ajamy. Changing reciter mid-surah carries on from the same ayah.
- **Ayah highlight tracker.** The ayah being recited is framed and kept in view, the other ayat fade back, and a line under it fills as the reciter goes. Click any ayah to recite from there.
- **No gaps between ayat.** Audio is one file per ayah, which is what makes the highlight exact. Two players take turns, so the next ayah is already loaded while the current one plays.
- **Auto-play the next surah.** When a surah ends, the next one starts. After an-Nas it goes back to al-Fatiha, for a complete khatma. You can also repeat the surah or a single ayah.
- **Sleep timer.** Stop after 15, 30, 45, 60 or 90 minutes, fading out over the last 20 seconds, or at the end of the surah.
- **Today's target.** Set how many mushaf pages you want to read each day (Madinah mushaf, 604 pages). A page counts once its last ayah has been recited to the end, read past with ↓, or marked read. Meeting the target every day builds a 🔥 streak. **Continue at page N** picks up where you stopped.
- **Reminders you can customize.** Choose your times, your days and your own message, or leave the message empty to show today's progress. Optionally skip the reminder once the target is met, and get reminded of Surah al-Kahf on Fridays. The notification's **Open** button opens the Quran window.
- **Hyprland window.** Pop the card out into a normal window that you can tile, float, fullscreen or send to another workspace. It works in every Omarchy workspace layout. Wide windows get a sidebar with today's target and the surah list.
- **Tafseer on hover.** Press `t` for the current ayah, or the pin on a card, and its tafseer opens next to it, in Arabic and English. Turn on hover in settings to open it by resting the pointer on any ayah:
  - **Word by word**, as an illustration: each word of the ayah with its meaning and transliteration, read right to left.
  - **Where it sits**: Meccan or Medinan, juz, hizb, page, and a ۩ mark on ayat of prostration.
  - **Tafsir al-Muyassar** (Arabic), from the King Fahd Complex for the Printing of the Holy Quran.
  - **Tafsir Ibn Kathir** in its Arabic original.
  - The same two in English: the **Saheeh International** translation and **Tafsir Ibn Kathir** abridged (Darussalam). Each English part sits under its Arabic one, and in the English interface every label is in both languages.
  - Long commentary shows its first part, with the rest one click away.

  Moving onto the card keeps it open, and the pin keeps it there while you read on. Hover is off by default because resting the pointer sends that ayah to api.quran.com; `t` works either way.
- **Keeps reciting with the card closed.** The bar shows where it is (`2:255`).
- **English and Arabic** interface, following Omarchy's language setting.

| The card | The window | Settings |
|---|---|---|
| ![Card](preview.png) | ![Window](preview-window.png) | ![Settings](preview-settings.png) |

## All in one

<table>
  <tr>
    <td><img src="marketing/01-all-in-one.jpg" alt="Quran for Omarchy. All in one."></td>
    <td><img src="marketing/02-ayah-highlight.jpg" alt="Every ayah, highlighted as it's recited"></td>
    <td><img src="marketing/03-autoplay-sleep.jpg" alt="Surah after surah. Sleeps when you do."></td>
  </tr>
  <tr>
    <td><img src="marketing/04-daily-target.jpg" alt="Your daily wird, as a mission"></td>
    <td><img src="marketing/05-reminders.jpg" alt="Reminded on your schedule"></td>
    <td><img src="marketing/06-hyprland-window.jpg" alt="Tile it. Float it. Make it yours."></td>
  </tr>
</table>

## Install

```bash
omarchy plugin add https://github.com/YoussofAshraf/omarchy-quran.git --enable
```

Or put it on the bar later:

```bash
omarchy plugin enable io.github.youssofashraf.quran
```

### Requirements

- Omarchy with the Quickshell-based shell (it uses the shell's own Qt Multimedia for audio).
- `curl`, which Omarchy ships, to fetch surah text.
- An internet connection. Text comes from [api.alquran.cloud](https://alquran.cloud/api), recitations from `cdn.islamic.network` and tafseer from [api.quran.com](https://api-docs.quran.com). Nothing else is installed.

## Remove

```bash
omarchy plugin remove io.github.youssofashraf.quran
```

This takes it off the bar and deletes the plugin folder. Your saved position, target history and reminders are kept in `~/.local/state/omarchy/quran.json`; delete that file too for a clean removal:

```bash
rm -f ~/.local/state/omarchy/quran.json
```

If you added the Hyprland keybinding or window rule, remove those lines from your Hyprland config (the README and the settings screen suggest `~/.config/hypr/bindings.lua`).

## Controls

| Where | Input | Action |
|---|---|---|
| Bar | Left click | Open or close the card |
| Bar | Right click | Play / pause |
| Bar | Middle click | Open or close the window |
| Card | `Space` | Play / pause |
| Card | `↓` / `↑` (or `j` / `k`) | Next / previous ayah |
| Card | `n` / `p` | Next / previous surah |
| Card | `s` | Sleep timer: off → 15 → 30 → 45 → 60 → 90 min → end of surah |
| Card | `r` | Repeat: off → surah → ayah |
| Card | `a` | Auto-play the next surah on or off |
| Card | `t` | Tafseer of the current ayah (again to close) |
| Card | `m` | Mark the current page read and go to the next |
| Card | `w` | Open in a window |
| Card | `+` / `-` | Larger / smaller text |
| Card | `,` | Settings |
| Card | `Esc` | Close the tafseer, the settings, then the card |

## Hyprland

The window is titled `Quran — القرآن الكريم`. To open it with a key, or always float it, add this to `~/.config/hypr/bindings.lua`:

```lua
o.bind("SUPER + ALT + Q", "Quran", "omarchy-shell io.github.youssofashraf.quran window")
o.window({ title = "^Quran" }, { float = true, center = true, size = { 1100, 800 } })
```

Every action is also available over IPC: `omarchy-shell io.github.youssofashraf.quran <toggle|open|close|window|play|next|previous|stop|sleep|status>`. The `status` command prints JSON with the position, today's pages, the target and the streak.

## Settings

Reading, reminders, target and auto-next are set in the card's settings (`,`). A few display options are optional and go in the widget's entry in `~/.config/omarchy/shell.json`:

| Key | Default | |
|---|---|---|
| `fontFamily` | `"Noto Naskh Arabic"` | Font for the Quran text. Use something like `"Amiri Quran"` if you have it installed. |
| `volume` | `1.0` | Volume, from 0 to 1. |
| `showPosition` | `true` | Show `surah:ayah` on the bar while reciting. |

## Network and privacy

When you open a surah, its Uthmani text and the audio links for the chosen reciter come from `https://api.alquran.cloud`. The request URL is built only from a surah number (1–114) and a reciter on the built-in list. Audio streams from `https://cdn.islamic.network`, and only links on that CDN are accepted. Responses are capped at 4 MB, time out after 25 s, and are checked before anything is shown. All text is displayed as plain text. Nothing is fetched while the card is unused and nothing is playing.

Tafseer comes from `https://api.quran.com`, only when a tafseer card opens: one request for the ayah's words and translation, one for al-Muyassar and one each for Ibn Kathir in Arabic and in English. The URLs are built only from the surah and ayah numbers. The same limits apply, every answer must name the ayah and the tafseer that was asked for, the commentary is cut at 60,000 characters, and its HTML is turned into plain text before it is shown. The last 40 ayat looked up are kept in memory until the shell restarts, not on disk.

Your position, target, reading history (last 60 days) and reminders are saved to `~/.local/state/omarchy/quran.json`. Nothing leaves your machine.

## Tests

```bash
node tests/model.test.js
```

## License

MIT
