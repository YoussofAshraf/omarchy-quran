// Pure helpers for the Quran plugin: reciters, validation, parsing the
// api.alquran.cloud response, and moving between ayat. No QML here, so the
// tests can run it in node (tests/model.test.js).
.pragma library

var API = "https://api.alquran.cloud/v1/surah/"
var AUDIO_PREFIX = "https://cdn.islamic.network/quran/audio/"
var SURAH_COUNT = 114
var MAX_AYAT = 286          // al-Baqarah, the longest surah
var MAX_TEXT = 4000         // longest ayah is ~1300 characters; anything past this is not an ayah

// Verse-by-verse reciters on api.alquran.cloud. Only these identifiers are ever
// put in a URL, so a setting or a saved state can't steer the request elsewhere.
var RECITERS = [
  { id: "ar.alafasy",            ar: "مشاري العفاسي",               en: "Mishary Alafasy" },
  { id: "ar.abdulsamad",         ar: "عبد الباسط عبد الصمد",        en: "Abdul Basit Abdul Samad" },
  { id: "ar.abdulbasitmurattal", ar: "عبد الباسط (مرتل)",           en: "Abdul Basit (Murattal)" },
  { id: "ar.husary",             ar: "محمود خليل الحصري",           en: "Mahmoud Khalil Al-Husary" },
  { id: "ar.husarymujawwad",     ar: "الحصري (المجود)",             en: "Al-Husary (Mujawwad)" },
  { id: "ar.minshawi",           ar: "محمد صديق المنشاوي",          en: "Muhammad Siddiq Al-Minshawi" },
  { id: "ar.minshawimujawwad",   ar: "المنشاوي (المجود)",           en: "Al-Minshawi (Mujawwad)" },
  { id: "ar.abdurrahmaansudais", ar: "عبد الرحمن السديس",           en: "Abdurrahman As-Sudais" },
  { id: "ar.saoodshuraym",       ar: "سعود الشريم",                 en: "Saud Ash-Shuraim" },
  { id: "ar.mahermuaiqly",       ar: "ماهر المعيقلي",               en: "Maher Al-Muaiqly" },
  { id: "ar.shaatree",           ar: "أبو بكر الشاطري",             en: "Abu Bakr Ash-Shatri" },
  { id: "ar.ahmedajamy",         ar: "أحمد بن علي العجمي",          en: "Ahmed Al-Ajamy" },
  { id: "ar.hudhaify",           ar: "علي الحذيفي",                 en: "Ali Al-Hudhaifi" },
  { id: "ar.muhammadayyoub",     ar: "محمد أيوب",                   en: "Muhammad Ayyub" },
  { id: "ar.muhammadjibreel",    ar: "محمد جبريل",                  en: "Muhammad Jibreel" },
  { id: "ar.abdullahbasfar",     ar: "عبد الله بصفر",               en: "Abdullah Basfar" },
  { id: "ar.hanirifai",          ar: "هاني الرفاعي",                en: "Hani Ar-Rifai" },
  { id: "ar.ibrahimakhbar",      ar: "إبراهيم الأخضر",              en: "Ibrahim Al-Akhdar" },
  { id: "ar.aymanswoaid",        ar: "أيمن سويد",                   en: "Ayman Suwaid" },
  { id: "ar.parhizgar",          ar: "شهريار پرهيزگار",             en: "Shahriar Parhizgar" }
]

var DEFAULT_RECITER = "ar.alafasy"

function isReciter(id) {
  for (var i = 0; i < RECITERS.length; i++) if (RECITERS[i].id === id) return true
  return false
}

function reciter(id) {
  for (var i = 0; i < RECITERS.length; i++) if (RECITERS[i].id === id) return RECITERS[i]
  return RECITERS[0]
}

function reciterName(id, arabic) {
  var r = reciter(id)
  return arabic ? r.ar : r.en
}

function isSurah(n) {
  return typeof n === "number" && Math.floor(n) === n && n >= 1 && n <= SURAH_COUNT
}

function clampSurah(n) {
  n = Math.floor(Number(n))
  return isSurah(n) ? n : 1
}

// The one URL the plugin asks for: both parts are checked, never free text.
function surahUrl(surah, reciterId) {
  if (!isSurah(surah) || !isReciter(reciterId)) return ""
  return API + surah + "/" + reciterId
}

function isAudioUrl(u) {
  return typeof u === "string" && u.length < 300
    && u.indexOf(AUDIO_PREFIX) === 0
    && /^[A-Za-z0-9:\/._-]+\.mp3$/.test(u)
}

// Surahs 2–8 and 10–114 carry the basmala at the start of their first ayah in
// this text. It's shown once above the surah instead, so the first ayah reads
// as numbered in the mushaf.
function stripBasmala(text, surah) {
  if (surah === 1 || surah === 9) return text
  var words = text.split(" ")
  if (words.length > 4 && /^بِّ?سْمِ$/.test(words[0])) return words.slice(4).join(" ")
  return text
}

function cleanText(t) {
  return String(t).replace(/﻿/g, "").replace(/[\u0000-\u001F\u007F]/g, " ").trim()
}

// Turns the API's JSON into { surah, reciter, ayat: [{ n, text, audio, sajda }] },
// or { error } when it isn't the surah we asked for.
function parseSurah(raw, surah, reciterId) {
  var doc
  try { doc = JSON.parse(raw) } catch (e) { return { error: "parse" } }
  if (!doc || doc.code !== 200 || !doc.data || !Array.isArray(doc.data.ayahs)) return { error: "shape" }
  var d = doc.data
  if (d.number !== surah) return { error: "surah" }
  if (d.ayahs.length < 1 || d.ayahs.length > MAX_AYAT) return { error: "count" }
  var ayat = []
  for (var i = 0; i < d.ayahs.length; i++) {
    var a = d.ayahs[i]
    if (!a || a.numberInSurah !== i + 1 || typeof a.text !== "string" || a.text.length > MAX_TEXT) return { error: "ayah" }
    if (!isAudioUrl(a.audio)) return { error: "audio" }
    var text = cleanText(a.text)
    if (i === 0) text = stripBasmala(text, surah)
    ayat.push({ n: i + 1, text: text, audio: a.audio, sajda: !!a.sajda })
  }
  return { surah: surah, reciter: reciterId, ayat: ayat }
}

function showsBasmala(surah) {
  return surah !== 1 && surah !== 9
}

// Western digits to Arabic-Indic, for the ayah-end marks ۝ in the text.
function arabicDigits(n) {
  var map = "٠١٢٣٤٥٦٧٨٩"
  return String(n).replace(/[0-9]/g, function(d) { return map[Number(d)] })
}

// Where to go after `ayah` finishes: the same ayah again, the start of the
// surah again, the next surah when auto-next is on (an-Nas wraps round to
// al-Fatiha, a whole khatma), or nothing.
function after(surah, ayah, count, repeat, autoNext) {
  if (repeat === "ayah") return { surah: surah, ayah: ayah }
  if (ayah < count) return { surah: surah, ayah: ayah + 1 }
  if (repeat === "surah") return { surah: surah, ayah: 1 }
  if (autoNext) return { surah: surah < SURAH_COUNT ? surah + 1 : 1, ayah: 1 }
  return null
}

var REPEAT_MODES = ["off", "surah", "ayah"]

function nextRepeat(mode) {
  var i = REPEAT_MODES.indexOf(mode)
  return REPEAT_MODES[(i + 1) % REPEAT_MODES.length]
}

function isRepeat(mode) {
  return REPEAT_MODES.indexOf(mode) !== -1
}

// ---------- Sleep timer ----------
// Minutes, or "surah" to stop when the current surah ends.
var SLEEP_STEPS = [0, 15, 30, 45, 60, 90, "surah"]
var SLEEP_FADE_MS = 20000

function nextSleep(current) {
  var i = SLEEP_STEPS.indexOf(current)
  return SLEEP_STEPS[(i + 1) % SLEEP_STEPS.length]
}

// Volume factor while the timer runs out: full until the last 20 seconds,
// then down to silence.
function sleepFade(remainingMs) {
  if (remainingMs >= SLEEP_FADE_MS) return 1
  return Math.max(0, remainingMs / SLEEP_FADE_MS)
}

function formatCountdown(ms) {
  var s = Math.max(0, Math.ceil(ms / 1000))
  var m = Math.floor(s / 60)
  var r = s % 60
  return m + ":" + (r < 10 ? "0" : "") + r
}

// ---------- Pages and today's target ----------
// `table` is Pages.PAGE_START: [surah, ayah] where each page begins.
function pageOf(table, surah, ayah) {
  var lo = 0, hi = table.length - 1
  while (lo < hi) {
    var mid = (lo + hi + 1) >> 1
    var t = table[mid]
    if (t[0] < surah || (t[0] === surah && t[1] <= ayah)) lo = mid
    else hi = mid - 1
  }
  return lo + 1
}

// The ayah after (surah, ayah) in the mushaf, or null after an-Nas.
function nextInMushaf(surah, ayah, count) {
  if (ayah < count) return [surah, ayah + 1]
  if (surah < SURAH_COUNT) return [surah + 1, 1]
  return null
}

// Whether (surah, ayah) is the last ayah on its page: finishing it finishes the page.
function endsPage(table, surah, ayah, count) {
  var nx = nextInMushaf(surah, ayah, count)
  if (!nx) return true
  return pageOf(table, nx[0], nx[1]) !== pageOf(table, surah, ayah)
}

function pad2(n) { return (n < 10 ? "0" : "") + n }

function dayKey(date) {
  return date.getFullYear() + "-" + pad2(date.getMonth() + 1) + "-" + pad2(date.getDate())
}

function isDayKey(k) {
  return typeof k === "string" && /^\d{4}-\d{2}-\d{2}$/.test(k)
}

// Today's pages read, from saved reading progress (empty on a new day).
function pagesToday(reading, today) {
  return reading && reading.day === today ? reading.pages : []
}

// Records `page` as read today. Returns the new reading and history, and
// whether this page was new and whether it just met the target.
function recordPage(reading, history, today, page, target) {
  var pages = pagesToday(reading, today).slice()
  var fresh = pages.indexOf(page) === -1
  if (fresh) pages.push(page)
  var h = {}
  var keys = Object.keys(history || {}).filter(isDayKey).sort().slice(-59)
  for (var i = 0; i < keys.length; i++) h[keys[i]] = history[keys[i]]
  h[today] = pages.length
  return {
    reading: { day: today, pages: pages, lastPage: page },
    history: h,
    fresh: fresh,
    reachedTarget: fresh && pages.length === target
  }
}

function previousDay(k) {
  var p = k.split("-")
  var d = new Date(Number(p[0]), Number(p[1]) - 1, Number(p[2]) - 1, 12)
  return dayKey(d)
}

// Days in a row the target was met, ending today (or yesterday, when today's
// target isn't met yet, so the streak doesn't look lost in the morning).
function streak(history, today, target) {
  history = history || {}
  var day = (history[today] || 0) >= target ? today : previousDay(today)
  var n = 0
  while ((history[day] || 0) >= target && n < 3650) { n++; day = previousDay(day) }
  return n
}

// The page to carry on from for the target: the one after the last page read.
function nextPage(reading) {
  var last = reading && typeof reading.lastPage === "number" ? reading.lastPage : 0
  return last >= 604 ? 1 : last + 1
}

// ---------- Reminders ----------
function parseTime(t) {
  var m = /^([01]?\d|2[0-3]):([0-5]\d)$/.exec(String(t).trim())
  return m ? Number(m[1]) * 60 + Number(m[2]) : -1
}

function formatTime(minutes) {
  return pad2(Math.floor(minutes / 60)) + ":" + pad2(minutes % 60)
}

// Valid, unique, sorted "HH:MM" times, at most 8.
function normalizeTimes(list) {
  var seen = {}, out = []
  if (!Array.isArray(list)) return out
  for (var i = 0; i < list.length && out.length < 8; i++) {
    var m = parseTime(list[i])
    if (m < 0 || seen[m]) continue
    seen[m] = true
    out.push(m)
  }
  out.sort(function(a, b) { return a - b })
  return out.map(formatTime)
}

// When the next reminder is due after `now` (a Date), as a Date, or null.
// `days` is seven booleans, Sunday first.
function nextReminder(now, times, days) {
  var mins = normalizeTimes(times).map(parseTime)
  if (mins.length === 0 || !Array.isArray(days) || days.indexOf(true) === -1) return null
  for (var d = 0; d < 8; d++) {
    var day = new Date(now.getFullYear(), now.getMonth(), now.getDate() + d)
    if (!days[day.getDay()]) continue
    for (var i = 0; i < mins.length; i++) {
      var at = new Date(day.getFullYear(), day.getMonth(), day.getDate(), Math.floor(mins[i] / 60), mins[i] % 60)
      if (at.getTime() > now.getTime()) return at
    }
  }
  return null
}

function cleanMessage(m) {
  return String(m === undefined || m === null ? "" : m).replace(/[\u0000-\u001F\u007F]/g, " ").slice(0, 200)
}

// ---------- Saved state ----------
function defaults() {
  return {
    surah: 1, ayah: 1, reciter: DEFAULT_RECITER, repeat: "off", autoNext: true, fontScale: 1,
    target: 5,
    reading: { day: "", pages: [], lastPage: 0 },
    history: {},
    reminders: { enabled: false, times: ["20:00"], days: [true, true, true, true, true, true, true],
                 message: "", skipWhenDone: true, kahf: true }
  }
}

// Validates saved state; anything off falls back to its default.
function adoptState(s) {
  var out = defaults()
  if (!s || typeof s !== "object") return out
  if (isSurah(s.surah)) out.surah = s.surah
  if (typeof s.ayah === "number" && s.ayah >= 1 && s.ayah <= MAX_AYAT) out.ayah = Math.floor(s.ayah)
  if (isReciter(s.reciter)) out.reciter = s.reciter
  // Version 1 had repeat "continue" (go on to the next surah) and "stop".
  if (s.repeat === "continue") out.autoNext = true
  else if (s.repeat === "stop") out.autoNext = false
  else if (isRepeat(s.repeat)) out.repeat = s.repeat
  if (typeof s.autoNext === "boolean") out.autoNext = s.autoNext
  if (typeof s.fontScale === "number" && s.fontScale >= 0.7 && s.fontScale <= 2) out.fontScale = Math.round(s.fontScale * 10) / 10
  if (typeof s.target === "number" && s.target >= 1 && s.target <= 60) out.target = Math.floor(s.target)
  var r = s.reading
  if (r && isDayKey(r.day) && Array.isArray(r.pages)) {
    var pages = r.pages.filter(function(p, i, a) { return typeof p === "number" && p >= 1 && p <= 604 && Math.floor(p) === p && a.indexOf(p) === i }).slice(0, 604)
    out.reading = { day: r.day, pages: pages,
                    lastPage: typeof r.lastPage === "number" && r.lastPage >= 0 && r.lastPage <= 604 ? Math.floor(r.lastPage) : 0 }
  } else if (r && typeof r.lastPage === "number" && r.lastPage >= 0 && r.lastPage <= 604) {
    out.reading.lastPage = Math.floor(r.lastPage)
  }
  if (s.history && typeof s.history === "object") {
    var keys = Object.keys(s.history).filter(isDayKey).sort().slice(-60)
    for (var i = 0; i < keys.length; i++) {
      var v = s.history[keys[i]]
      if (typeof v === "number" && v >= 0 && v <= 604) out.history[keys[i]] = Math.floor(v)
    }
  }
  var m = s.reminders
  if (m && typeof m === "object") {
    if (typeof m.enabled === "boolean") out.reminders.enabled = m.enabled
    if (Array.isArray(m.times)) out.reminders.times = normalizeTimes(m.times)
    if (Array.isArray(m.days) && m.days.length === 7) out.reminders.days = m.days.map(function(d) { return d === true })
    out.reminders.message = cleanMessage(m.message)
    if (typeof m.skipWhenDone === "boolean") out.reminders.skipWhenDone = m.skipWhenDone
    if (typeof m.kahf === "boolean") out.reminders.kahf = m.kahf
  }
  return out
}

// Search over the surah list by number, Arabic name (with or without
// diacritics) or transliterated name.
function stripMarks(s) {
  return String(s).replace(/[ً-ٰٟۖ-ۭـ]/g, "").replace(/[ٱأإآ]/g, "ا")
}
