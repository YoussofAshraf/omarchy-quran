import QtQuick
import QtQuick.Controls
import QtMultimedia
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model
import "Surahs.js" as Data
import "Pages.js" as Pages

// The Holy Quran on the bar.
//
// Click the book to open the mushaf card: pick a surah and a reciter, press
// play, and the ayah being recited lights up and stays in view, with a thin
// line under it tracking how far through the ayah the reciter is. Click any
// ayah to recite from there. Recitation keeps going with the card closed; the
// bar shows where it is (surah:ayah). Right click on the bar plays or pauses.
//
// Window: the card pops out into a real window ("Quran" in its title) that
// Hyprland lays out like any other: tiled, floating, fullscreen, on any
// workspace. Wide windows get a sidebar with today's target and the surahs.
//
// Today's target: a number of mushaf pages a day. A page counts once its last
// ayah has been recited to the end, or read past with ↓, or marked read.
// Meeting the target every day builds a streak.
//
// Reminders: at the times and on the days you pick, a notification with your
// message (and on Fridays, al-Kahf) — skipped once today's target is met, if
// you like. Sleep timer: stop after 15–90 minutes, fading out, or at the end
// of the surah. Auto-next: carry on into the next surah.
//
// Tafseer: rest the pointer on an ayah (or press t) for a card with its
// tafseer in Arabic (al-Muyassar) and English (Saheeh International and Ibn
// Kathir, abridged), illustrated with a word-by-word breakdown of the ayah.
//
// Audio is verse by verse, one file per ayah, which is what makes the
// highlight exact. Two players take turns: while one recites, the other has
// already loaded the next ayah, so there is no gap between them.
//
// Network: when a surah is opened, its text and audio links are fetched from
// https://api.alquran.cloud (the URL is built only from a surah number 1–114
// and one of the listed reciters), and audio streams from
// https://cdn.islamic.network. The tafseer of an ayah comes from
// https://api.quran.com (the URL is built only from its surah and ayah
// numbers) when its card is opened. Nothing is fetched while the card is
// unused and nothing is playing.
//
// IPC (for Hyprland keybindings): omarchy-shell io.github.youssofashraf.quran
//   toggle | open | close | window | play | next | previous | stop | sleep | status
//
// Settings (shell.json, all optional):
//   fontFamily ("Noto Naskh Arabic")  font for the Quran text
//   volume (1.0)                      0–1
//   showPosition (true)               show surah:ayah on the bar while reciting
BarWidget {
  id: root
  moduleName: "io.github.youssofashraf.quran"

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  readonly property string ipcTarget: "io.github.youssofashraf.quran"
  readonly property string stateDir: Quickshell.env("HOME") + "/.local/state/omarchy"
  readonly property string statePath: stateDir + "/quran.json"

  readonly property string quranFont: String(setting("fontFamily", "Noto Naskh Arabic")).slice(0, 80)
  readonly property real volume: Math.max(0, Math.min(1, Number(setting("volume", 1))))
  readonly property bool showPosition: setting("showPosition", true) !== false
  readonly property bool arabicUi: Commons.I18n.rightToLeft

  // ---------- Saved state ----------
  property int surah: 1
  property int ayah: 1            // the highlighted ayah
  property string reciter: Model.DEFAULT_RECITER
  property string repeat: "off"
  property bool autoNext: true
  property real fontScale: 1
  property int target: 5
  property bool tafsirHover: false  // open the tafseer card when an ayah is hovered (opt-in: hover sends the ayah to api.quran.com)
  property var reading: ({ day: "", pages: [], lastPage: 0 })
  property var history: ({})
  property var reminders: Model.defaults().reminders
  property bool stateLoaded: false

  // ---------- Session state ----------
  property var surahData: null     // { surah, reciter, ayat: [...] } for surah + reciter
  property bool loading: false
  property string error: ""
  property bool started: false     // a recitation is under way (playing or paused)
  property bool wantPlay: false    // start reciting once the surah has loaded
  property var cache: ({})
  property string today: Model.dayKey(new Date())

  property bool popupOpen: false
  property bool windowOpen: false
  function close() { popupOpen = false }

  readonly property var meta: Data.SURAHS[surah - 1]
  readonly property int ayahCount: meta[4]
  readonly property bool ready: surahData !== null && surahData.surah === surah && surahData.reciter === reciter
  readonly property var ayat: ready ? surahData.ayat : []

  // ---------- Today's target ----------
  readonly property var pagesRead: Model.pagesToday(reading, today)
  readonly property int pagesDone: pagesRead.length
  readonly property bool targetMet: pagesDone >= target
  readonly property int streakDays: Model.streak(history, today, target)
  readonly property int currentPage: Model.pageOf(Pages.PAGE_START, surah, ayah)
  readonly property int continuePage: Model.nextPage(reading)

  function pageOf(s, a) { return Model.pageOf(Pages.PAGE_START, s, a) }

  // (s, a) has been read: recited to the end, or read past.
  function markRead(s, a, count) {
    if (!Model.endsPage(Pages.PAGE_START, s, a, count)) return
    recordPage(pageOf(s, a))
  }

  function recordPage(page) {
    today = Model.dayKey(new Date())
    var r = Model.recordPage(reading, history, today, page, target)
    reading = r.reading
    history = r.history
    saveSoon.restart()
    if (r.reachedTarget) {
      var st = Model.streak(history, today, target)
      notify(strings.t("target.doneTitle"),
             strings.t("target.doneBody")
               .arg(strings.tn("pages", target).arg(Commons.I18n.formatNumber(target)))
               .arg(strings.tn("streak.days", st).arg(Commons.I18n.formatNumber(st))))
    }
  }

  // Marks the page under the highlight read and moves to the next one.
  function markPageRead() {
    var page = currentPage
    recordPage(page)
    goToPage(page >= Pages.PAGES ? 1 : page + 1)
  }

  function goToPage(p) {
    p = Math.max(1, Math.min(Pages.PAGES, Math.floor(p)))
    var start = Pages.PAGE_START[p - 1]
    if (start[0] === surah) {
      if (started) playAyah(start[1]); else { ayah = start[1]; saveSoon.restart() }
    } else {
      openSurah(start[0], start[1], started && playing)
    }
  }

  function setTarget(n) {
    target = Math.max(1, Math.min(60, Math.floor(n)))
    saveSoon.restart()
  }

  function resetToday() {
    reading = { day: today, pages: [], lastPage: reading.lastPage }
    var h = Object.assign({}, history)
    delete h[today]
    history = h
    saveSoon.restart()
  }

  // ---------- Tafseer ----------
  // One ayah at a time, fetched when its card opens and kept for the session.
  property var tafsirCache: ({})
  property string tafsirWanted: ""    // "surah:ayah" the card is showing
  property string tafsirFetching: ""
  property string tafsirError: ""
  readonly property var tafsir: tafsirWanted !== "" && tafsirCache[tafsirWanted] ? tafsirCache[tafsirWanted] : null
  readonly property bool tafsirLoading: tafsirWanted !== "" && tafsir === null && tafsirError === ""

  function loadTafsir(s, a) {
    var key = s + ":" + a
    tafsirWanted = key
    tafsirError = ""
    if (tafsirCache[key] || tafsirFetcher.running) return   // onExited fetches whatever is wanted by then
    var urls = Model.tafsirUrls(s, a, Model.isSurah(s) ? Data.SURAHS[s - 1][4] : 0)
    if (urls.length === 0) { tafsirError = "data"; return }
    tafsirFetching = key
    tafsirFetcher.command = ["curl", "-sS", "--proto", "=https", "--max-time", "25",
                             "--max-filesize", "4000000", "-w", Model.TAFSIR_WRITE_OUT].concat(urls)
    tafsirFetcher.running = true
  }

  function setTafsirHover(on) {
    tafsirHover = on
    saveSoon.restart()
  }

  Process {
    id: tafsirFetcher
    stdout: StdioCollector { id: tafsirOut }
    onExited: function(code) {
      var key = root.tafsirFetching
      var p = key.split(":")
      var got = Model.parseTafsir(tafsirOut.text, Number(p[0]), Number(p[1]))
      if (!got.error) {
        var c = root.tafsirCache
        var keys = Object.keys(c)
        if (keys.length >= 40) delete c[keys[0]]
        c[key] = got
        root.tafsirCache = Object.assign({}, c)
      }
      if (key !== root.tafsirWanted) {
        if (root.tafsirWanted !== "") {
          var w = root.tafsirWanted.split(":")
          root.loadTafsir(Number(w[0]), Number(w[1]))
        }
        return
      }
      if (got.error) root.tafsirError = got.error
    }
  }

  // ---------- Players ----------
  // Two players take turns; `active` is the one reciting.
  property int activeIndex: 0
  readonly property var active: activeIndex === 0 ? playerA : playerB
  readonly property var idle: activeIndex === 0 ? playerB : playerA
  readonly property bool playing: active.playbackState === MediaPlayer.PlayingState
  readonly property bool buffering: started && (active.mediaStatus === MediaPlayer.LoadingMedia
    || active.mediaStatus === MediaPlayer.BufferingMedia || active.mediaStatus === MediaPlayer.StalledMedia)
  readonly property real progress: active.duration > 0 ? Math.min(1, active.position / active.duration) : 0
  readonly property real outputVolume: volume * sleepFadeFactor

  // Follows the system's default output, so a headset paired later takes over
  // a stream that is already playing. Without this, Qt pins the stream to the
  // device that was default when it was created.
  MediaDevices { id: outputDevices }

  component Reciter: MediaPlayer {
    id: player
    audioOutput: AudioOutput { volume: root.outputVolume; device: outputDevices.defaultAudioOutput }
    onMediaStatusChanged: if (player === root.active && mediaStatus === MediaPlayer.EndOfMedia) root.advance()
    onErrorOccurred: function(err, message) {
      if (player !== root.active || !root.started) return
      console.warn("quran: audio error", err, message)
      root.error = "audio"
      root.stop()
    }
  }
  Reciter { id: playerA }
  Reciter { id: playerB }

  function audioFor(n) {
    return ready && n >= 1 && n <= ayat.length ? ayat[n - 1].audio : ""
  }

  function playAyah(n) {
    if (!ready) { ayah = n; wantPlay = true; load(); return }
    n = Math.max(1, Math.min(ayat.length, n))
    var url = audioFor(n)
    ayah = n
    error = ""
    started = true
    if (String(idle.source) === url && url !== "") {
      active.stop()
      activeIndex = 1 - activeIndex
    } else if (String(active.source) === url) {
      active.position = 0
    } else {
      active.source = url
    }
    active.play()
    preloadNext()
    saveSoon.restart()
  }

  function preloadNext() {
    var nx = Model.after(surah, ayah, ayat.length, repeat, autoNext)
    var url = nx && nx.surah === surah && nx.ayah !== ayah ? audioFor(nx.ayah) : ""
    if (url !== "" && String(idle.source) !== url) {
      idle.stop()
      idle.source = url
    }
  }

  function advance() {
    markRead(surah, ayah, ayat.length)
    var lastAyah = ayah === ayat.length
    if (sleep === "surah" && lastAyah && repeat !== "ayah") { stop(); setSleep(0); return }
    var nx = Model.after(surah, ayah, ayat.length, repeat, autoNext)
    if (!nx) { stop(); ayah = 1; return }
    if (nx.surah === surah) { playAyah(nx.ayah); return }
    openSurah(nx.surah, 1, true)
  }

  function togglePlay() {
    if (playing) { active.pause(); return }
    if (started && active.playbackState === MediaPlayer.PausedState) { active.play(); return }
    playAyah(ayah)
  }

  function stop() {
    started = false
    wantPlay = false
    playerA.stop()
    playerB.stop()
  }

  function step(delta) {
    var n = ayah + delta
    if (n < 1 || n > ayahCount) return
    // Reading on without audio: the ayah left behind counts as read.
    if (delta > 0 && !playing) markRead(surah, ayah, ayahCount)
    if (started) playAyah(n)
    else { ayah = n; saveSoon.restart() }
  }

  function openSurah(n, startAyah, play) {
    n = Model.clampSurah(n)
    var wasPlaying = play === undefined ? (started && playing) : play
    if (n !== surah) {
      playerA.stop(); playerB.stop()
      playerA.source = ""; playerB.source = ""
      started = false
    }
    surah = n
    ayah = startAyah || 1
    wantPlay = wasPlaying
    load()
    saveSoon.restart()
  }

  function setReciter(id) {
    if (!Model.isReciter(id) || id === reciter) return
    var wasPlaying = started && playing
    playerA.stop(); playerB.stop()
    playerA.source = ""; playerB.source = ""
    started = false
    reciter = id
    wantPlay = wasPlaying
    load()
    saveSoon.restart()
  }

  function cycleRepeat() {
    repeat = Model.nextRepeat(repeat)
    if (started) preloadNext()
    saveSoon.restart()
  }

  function setAutoNext(on) {
    autoNext = on
    if (started) preloadNext()
    saveSoon.restart()
  }

  function setFontScale(s) {
    fontScale = Math.max(0.7, Math.min(2, Math.round(s * 10) / 10))
    saveSoon.restart()
  }

  // ---------- Sleep timer ----------
  // 0 (off), minutes, or "surah" (stop when this surah ends).
  property var sleep: 0
  property real sleepEndsAt: 0
  property real sleepNow: 0
  readonly property bool sleepTimed: typeof sleep === "number" && sleep > 0
  readonly property real sleepRemaining: sleepTimed ? Math.max(0, sleepEndsAt - sleepNow) : 0
  readonly property real sleepFadeFactor: sleepTimed ? Model.sleepFade(sleepRemaining) : 1

  function setSleep(v) {
    sleep = v
    sleepNow = Date.now()
    sleepEndsAt = sleepTimed ? sleepNow + sleep * 60000 : 0
  }

  function cycleSleep() { setSleep(Model.nextSleep(sleep)) }

  Timer {
    interval: 1000
    repeat: true
    running: root.sleepTimed
    onTriggered: {
      root.sleepNow = Date.now()
      if (root.sleepRemaining <= 0) { root.stop(); root.setSleep(0) }
    }
  }

  // ---------- Reminders ----------
  property real reminderDue: 0
  readonly property bool reminderLeader: ipc.enabled

  function setReminders(patch) {
    reminders = Model.adoptState({ reminders: Object.assign({}, reminders, patch) }).reminders
    saveSoon.restart()
    scheduleReminder()
  }

  function addReminderTime(t) {
    if (Model.parseTime(t) < 0) return false
    setReminders({ times: reminders.times.concat([t]) })
    return true
  }

  function removeReminderTime(t) {
    setReminders({ times: reminders.times.filter(function(x) { return x !== t }) })
  }

  function toggleReminderDay(i) {
    var d = reminders.days.slice()
    d[i] = !d[i]
    setReminders({ days: d })
  }

  function scheduleReminder() {
    reminderTimer.stop()
    reminderDue = 0
    if (!stateLoaded || !reminders.enabled) return
    var at = Model.nextReminder(new Date(), reminders.times, reminders.days)
    if (!at) return
    reminderDue = at.getTime()
    // Wake at most every 6 hours to re-check, so a suspend or a clock change
    // can't leave the reminder far off.
    reminderTimer.interval = Math.max(1000, Math.min(reminderDue - Date.now(), 6 * 3600000))
    reminderTimer.start()
  }

  function remind(test) {
    today = Model.dayKey(new Date())
    if (!test && reminders.skipWhenDone && targetMet) return
    var friday = new Date().getDay() === 5
    var body = reminders.message !== "" ? reminders.message
      : strings.t("reminder.body")
          .arg(Commons.I18n.formatNumber(pagesDone))
          .arg(strings.tn("pages", target).arg(Commons.I18n.formatNumber(target)))
    if (friday && reminders.kahf) body += "\n" + strings.t("reminder.kahf")
    notify(strings.t("reminder.title"), body)
  }

  Timer {
    id: reminderTimer
    onTriggered: {
      if (root.reminderDue > 0 && Date.now() >= root.reminderDue - 30000 && root.reminderLeader) root.remind(false)
      root.scheduleReminder()
    }
  }

  // Rolls "today" over at midnight, so the target starts fresh.
  Timer {
    running: true
    interval: {
      var n = new Date()
      return new Date(n.getFullYear(), n.getMonth(), n.getDate() + 1, 0, 0, 5).getTime() - n.getTime()
    }
    onTriggered: { root.today = Model.dayKey(new Date()); restart() }
  }

  // Arguments go straight to the program, never through a shell.
  function notify(title, body) {
    Quickshell.execDetached(["omarchy-notification-send", "--app-name", "Quran", "-g", "\u{F05DA}",
                             String(title), String(body),
                             "--action", strings.t("reminder.open"), "omarchy-shell", "-q", ipcTarget, "window"])
  }

  // ---------- Loading ----------
  property string fetchKey: ""

  function load() {
    var key = surah + "|" + reciter
    if (ready) { afterLoad(); return }
    if (cache[key]) { surahData = cache[key]; afterLoad(); return }
    if (fetcher.running) return   // onExited loads whatever is wanted by then
    var url = Model.surahUrl(surah, reciter)
    if (url === "") return
    error = ""
    loading = true
    fetchKey = key
    fetcher.command = ["curl", "-sS", "--fail", "--proto", "=https", "--max-time", "25",
                       "--max-filesize", "4000000", url]
    fetcher.running = true
  }

  function afterLoad() {
    if (ayah > ayat.length) ayah = 1
    if (wantPlay) { wantPlay = false; playAyah(ayah) }
  }

  Process {
    id: fetcher
    stdout: StdioCollector { id: fetched }
    onExited: function(code) {
      var parts = root.fetchKey.split("|")
      var got = code === 0 ? Model.parseSurah(fetched.text, Number(parts[0]), parts[1]) : { error: "network" }
      root.loading = false
      if (!got.error) {
        var c = root.cache
        var keys = Object.keys(c)
        if (keys.length >= 12) delete c[keys[0]]
        c[root.fetchKey] = got
        root.cache = c
      }
      if (root.fetchKey !== root.surah + "|" + root.reciter) { root.load(); return }
      if (got.error) { root.error = got.error === "network" ? "network" : "data"; root.wantPlay = false; return }
      root.surahData = got
      root.afterLoad()
    }
  }

  // ---------- Saving ----------
  function saveState() {
    if (!stateLoaded) return
    stateFile.setText(JSON.stringify({
      version: 2,
      surah: surah, ayah: ayah, reciter: reciter, repeat: repeat, autoNext: autoNext,
      fontScale: fontScale, target: target, tafsirHover: tafsirHover, reading: reading, history: history, reminders: reminders
    }) + "\n")
  }

  Timer { id: saveSoon; interval: 1500; onTriggered: root.saveState() }

  FileView {
    id: stateFile
    path: root.statePath
    atomicWrites: true
    printErrors: false
    onLoaded: {
      var s = {}
      try { s = JSON.parse(text()) } catch (e) {}
      var st = Model.adoptState(s)
      root.surah = st.surah
      root.ayah = Math.min(st.ayah, Data.SURAHS[st.surah - 1][4])
      root.reciter = st.reciter
      root.repeat = st.repeat
      root.autoNext = st.autoNext
      root.fontScale = st.fontScale
      root.target = st.target
      root.tafsirHover = st.tafsirHover
      root.reading = st.reading
      root.history = st.history
      root.reminders = st.reminders
      root.stateLoaded = true
      root.scheduleReminder()
    }
    onLoadFailed: { root.stateLoaded = true; root.scheduleReminder() }
  }

  Process {
    running: true
    command: ["mkdir", "-p", root.stateDir]
  }

  // ---------- IPC ----------
  // Bind keys in Hyprland (~/.config/hypr/bindings.lua), e.g.
  //   o.bind("SUPER + ALT + Q", "Quran", "omarchy-shell io.github.youssofashraf.quran window")
  ShellIpc {
    id: ipc
    target: root.ipcTarget
    function toggle(): void { root.popupOpen = !root.popupOpen; if (root.popupOpen) root.load() }
    function open(): void { root.popupOpen = true; root.load() }
    function close(): void { root.popupOpen = false }
    function window(): void { root.toggleWindow() }
    function play(): void { root.togglePlay() }
    function next(): void { root.step(1) }
    function previous(): void { root.step(-1) }
    function stop(): void { root.stop() }
    function sleep(): string { root.cycleSleep(); return String(root.sleep) }
    function status(): string {
      return JSON.stringify({ surah: root.surah, ayah: root.ayah, playing: root.playing, reciter: root.reciter,
                              pagesToday: root.pagesDone, target: root.target, streak: root.streakDays, sleep: root.sleep })
    }
  }

  // ---------- Bar ----------
  readonly property string positionText: Commons.I18n.formatNumber(surah) + ":" + Commons.I18n.formatNumber(ayah)

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: root.started && root.showPosition && !root.vertical
      ? (root.playing ? "\u{F05DA}" : "\u{F03E4}") + " " + root.positionText + (root.sleep !== 0 ? " \u{F04B2}" : "")
      : "\u{F05DA}"
    tooltipText: (root.started
      ? strings.t("tooltip.playing").arg(root.surahName(root.surah)).arg(Commons.I18n.formatNumber(root.ayah)).arg(root.reciterLabel(root.reciter))
      : strings.t("tooltip.idle"))
      + "\n" + strings.t("target.short").arg(Commons.I18n.formatNumber(root.pagesDone)).arg(Commons.I18n.formatNumber(root.target))
    onPressed: function(mouseButton) {
      if (mouseButton === Qt.RightButton) root.togglePlay()
      else if (mouseButton === Qt.MiddleButton) root.toggleWindow()
      else {
        if (root.windowOpen) { quranWindow.visible = false; return }
        root.popupOpen = !root.popupOpen
        if (root.popupOpen) root.load()
      }
    }
  }

  // ---------- Names ----------
  function surahName(n) {
    var m = Data.SURAHS[n - 1]
    return arabicUi ? Model.stripMarks(m[1]).replace(/^سورة /, "") : m[2]
  }

  function reciterLabel(id) {
    return Model.reciterName(id, arabicUi)
  }

  readonly property var surahOptions: {
    var out = []
    for (var i = 0; i < Data.SURAHS.length; i++) {
      var m = Data.SURAHS[i]
      var plain = Model.stripMarks(m[1]).replace(/^سورة /, "")
      out.push({
        value: String(m[0]),
        label: arabicUi ? Commons.I18n.formatNumber(m[0]) + ". " + plain + " — " + m[2]
                        : m[0] + ". " + m[2] + " — " + plain,
        description: strings.tn("surah.ayat", m[4]).arg(Commons.I18n.formatNumber(m[4])) + " · " + m[3]
      })
    }
    return out
  }

  readonly property var reciterOptions: {
    var out = []
    for (var i = 0; i < Model.RECITERS.length; i++) {
      var r = Model.RECITERS[i]
      out.push({ value: r.id, label: arabicUi ? r.ar : r.en, description: arabicUi ? r.en : r.ar })
    }
    return out
  }

  // ---------- Window ----------
  // A normal toplevel, so Hyprland tiles, floats, fullscreens and moves it
  // like any app window. Match it in window rules by its title, "Quran".
  function toggleWindow() {
    if (quranWindow.visible) { quranWindow.visible = false; return }
    popupOpen = false
    quranWindow.visible = true
    load()
  }

  FloatingWindow {
    id: quranWindow
    visible: false
    title: "Quran — القرآن الكريم"
    color: Commons.Color.popups.background
    implicitWidth: 1100
    implicitHeight: 800
    minimumSize: Qt.size(420, 480)
    onVisibleChanged: {
      root.windowOpen = visible
      if (visible) Qt.callLater(function() { windowReader.keyTarget.forceActiveFocus() })
    }

    Reader {
      id: windowReader
      anchors.fill: parent
      anchors.margins: Style.space(18)
      q: root
      windowed: true
      onCloseRequested: quranWindow.visible = false
    }
  }

  // ---------- Card ----------
  KeyboardPanel {
    id: popup
    anchorItem: root
    bar: root.bar
    owner: root
    open: root.popupOpen
    focusTarget: reader.keyTarget
    contentWidth: popup.fittedContentWidth(Style.space(560))
    contentHeight: popup.fittedContentHeight(Style.space(680))

    Reader {
      id: reader
      anchors.fill: parent
      q: root
      onCloseRequested: root.close()
    }
  }
}
