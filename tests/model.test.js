// Run: node tests/model.test.js
const fs = require("fs")
const assert = require("assert")
const load = (f, names) => {
  const src = fs.readFileSync(__dirname + "/../" + f, "utf8").replace(".pragma library", "")
  const M = {}
  new Function("exports", src + "\nObject.assign(exports,{" + names + "})")(M)
  return M
}
const M = load("Model.js", "RECITERS,DEFAULT_RECITER,isReciter,isSurah,clampSurah,surahUrl,isAudioUrl,stripBasmala,parseSurah,showsBasmala,arabicDigits,after,nextRepeat,adoptState,stripMarks,nextSleep,sleepFade,formatCountdown,pageOf,endsPage,dayKey,recordPage,streak,nextPage,parseTime,normalizeTimes,nextReminder,cleanMessage,defaults,tafsirUrls,parseTafsir,plainText,htmlBlocks,previewBlocks,splitResponses,coveredAyat,TAFSIR_WRITE_OUT")
const P = load("Pages.js", "PAGES,PAGE_START")
const D = load("Surahs.js", "SURAHS")
let n = 0
const t = (name, fn) => { fn(); n++ }

t("114 surahs, 6236 ayat", () => {
  assert.strictEqual(D.SURAHS.length, 114)
  assert.strictEqual(D.SURAHS.reduce((s, x) => s + x[4], 0), 6236)
  D.SURAHS.forEach((s, i) => assert.strictEqual(s[0], i + 1))
})

t("reciters are unique, well-formed ids", () => {
  const ids = M.RECITERS.map(r => r.id)
  assert.strictEqual(new Set(ids).size, ids.length)
  ids.forEach(id => assert.match(id, /^ar\.[a-z]+$/))
  assert.ok(M.isReciter(M.DEFAULT_RECITER))
})

t("URLs are only built from a valid surah and a listed reciter", () => {
  assert.strictEqual(M.surahUrl(2, "ar.alafasy"), "https://api.alquran.cloud/v1/surah/2/ar.alafasy")
  assert.strictEqual(M.surahUrl(0, "ar.alafasy"), "")
  assert.strictEqual(M.surahUrl(115, "ar.alafasy"), "")
  assert.strictEqual(M.surahUrl(2.5, "ar.alafasy"), "")
  assert.strictEqual(M.surahUrl("2", "ar.alafasy"), "")
  assert.strictEqual(M.surahUrl(2, "ar.alafasy/../../x"), "")
  assert.strictEqual(M.surahUrl(2, "en.walk"), "")
  assert.strictEqual(M.clampSurah("abc"), 1)
  assert.strictEqual(M.clampSurah(114), 114)
})

t("audio URLs must be on the Islamic Network CDN", () => {
  assert.ok(M.isAudioUrl("https://cdn.islamic.network/quran/audio/128/ar.alafasy/1.mp3"))
  assert.ok(!M.isAudioUrl("https://evil.example/quran/audio/1.mp3"))
  assert.ok(!M.isAudioUrl("http://cdn.islamic.network/quran/audio/128/ar.alafasy/1.mp3"))
  assert.ok(!M.isAudioUrl("https://cdn.islamic.network/quran/audio/128/a b.mp3"))
  assert.ok(!M.isAudioUrl("https://cdn.islamic.network/quran/audio/x?.mp3"))
})

t("basmala is lifted from the first ayah, except al-Fatiha and at-Tawba", () => {
  const b = "بِسْمِ ٱللَّهِ ٱلرَّحْمَٰنِ ٱلرَّحِيمِ"
  assert.strictEqual(M.stripBasmala(b + " الٓمٓ", 2), "الٓمٓ")
  assert.strictEqual(M.stripBasmala("بِّسْمِ ٱللَّهِ ٱلرَّحْمَٰنِ ٱلرَّحِيمِ قُلْ", 95), "قُلْ")
  assert.strictEqual(M.stripBasmala(b, 1), b)
  assert.strictEqual(M.stripBasmala("بَرَآءَةٌۭ مِّنَ ٱللَّهِ وَرَسُولِهِۦٓ إِلَى", 9), "بَرَآءَةٌۭ مِّنَ ٱللَّهِ وَرَسُولِهِۦٓ إِلَى")
  assert.ok(!M.showsBasmala(1) && !M.showsBasmala(9) && M.showsBasmala(2))
})

t("parses a real response", () => {
  const raw = fs.readFileSync(__dirname + "/fixture-112-husary.json", "utf8")
  const s = M.parseSurah(raw, 112, "ar.husary")
  assert.ok(!s.error, s.error)
  assert.strictEqual(s.ayat.length, 4)
  assert.strictEqual(s.ayat[0].n, 1)
  assert.ok(s.ayat[0].text.startsWith("قُلْ"), s.ayat[0].text)
  assert.ok(s.ayat.every(a => M.isAudioUrl(a.audio)))
})

t("rejects the wrong surah, bad shapes and bad audio", () => {
  const raw = fs.readFileSync(__dirname + "/fixture-112-husary.json", "utf8")
  assert.strictEqual(M.parseSurah(raw, 113, "ar.husary").error, "surah")
  assert.strictEqual(M.parseSurah("not json", 112, "ar.husary").error, "parse")
  assert.strictEqual(M.parseSurah('{"code":404}', 112, "ar.husary").error, "shape")
  const doc = JSON.parse(raw)
  doc.data.ayahs[1].audio = "https://evil.example/x.mp3"
  assert.strictEqual(M.parseSurah(JSON.stringify(doc), 112, "ar.husary").error, "audio")
  const doc2 = JSON.parse(raw)
  doc2.data.ayahs[2].text = "x".repeat(5000)
  assert.strictEqual(M.parseSurah(JSON.stringify(doc2), 112, "ar.husary").error, "ayah")
})

t("markup-shaped text stays text (shown as PlainText) and control chars are removed", () => {
  const doc = JSON.parse(fs.readFileSync(__dirname + "/fixture-112-husary.json", "utf8"))
  doc.data.ayahs[1].text = '<img src="https://example.invalid/t">\u0007'
  const s = M.parseSurah(JSON.stringify(doc), 112, "ar.husary")
  assert.strictEqual(s.ayat[1].text, '<img src="https://example.invalid/t">')
})

t("what comes after an ayah", () => {
  assert.deepStrictEqual(M.after(1, 3, 7, "off", true), { surah: 1, ayah: 4 })
  assert.deepStrictEqual(M.after(1, 7, 7, "off", true), { surah: 2, ayah: 1 })
  assert.deepStrictEqual(M.after(114, 6, 6, "off", true), { surah: 1, ayah: 1 })
  assert.strictEqual(M.after(1, 7, 7, "off", false), null)
  assert.deepStrictEqual(M.after(1, 7, 7, "surah", true), { surah: 1, ayah: 1 })
  assert.deepStrictEqual(M.after(1, 5, 7, "ayah", true), { surah: 1, ayah: 5 })
  assert.strictEqual(M.nextRepeat("ayah"), "off")
})

t("saved state is validated, and version 1 state carries over", () => {
  assert.deepStrictEqual(M.adoptState(null), M.defaults())
  const s = M.adoptState({ surah: 36, ayah: 12, reciter: "ar.husary", repeat: "ayah", fontScale: 1.3, target: 10 })
  assert.strictEqual(s.surah, 36); assert.strictEqual(s.repeat, "ayah"); assert.strictEqual(s.target, 10)
  const bad = M.adoptState({ surah: 999, ayah: -1, reciter: "$(rm -rf ~)", repeat: "x", fontScale: 50, target: 1e9,
    reading: { day: "../x", pages: [1] }, history: { "x": 3, "2026-01-01": "y" },
    reminders: { times: ["25:00", "nope", "07:05", "7:05"], days: [1, 2], message: "a\u0000b".repeat(200) } })
  const d = M.defaults()
  assert.strictEqual(bad.surah, 1); assert.strictEqual(bad.reciter, d.reciter); assert.strictEqual(bad.target, d.target)
  assert.deepStrictEqual(bad.history, {})
  assert.deepStrictEqual(bad.reading, d.reading)
  assert.deepStrictEqual(bad.reminders.times, ["07:05"])
  assert.deepStrictEqual(bad.reminders.days, d.reminders.days)
  assert.ok(bad.reminders.message.length <= 200 && bad.reminders.message.indexOf("\u0000") === -1)
  assert.strictEqual(M.adoptState({ repeat: "continue" }).autoNext, true)
  assert.strictEqual(M.adoptState({ repeat: "stop" }).autoNext, false)
  assert.strictEqual(M.adoptState({ repeat: "stop" }).repeat, "off")
})

t("sleep timer steps and fade", () => {
  assert.strictEqual(M.nextSleep(0), 15)
  assert.strictEqual(M.nextSleep(90), "surah")
  assert.strictEqual(M.nextSleep("surah"), 0)
  assert.strictEqual(M.sleepFade(60000), 1)
  assert.strictEqual(M.sleepFade(10000), 0.5)
  assert.strictEqual(M.sleepFade(-5), 0)
  assert.strictEqual(M.formatCountdown(61000), "1:01")
})

t("pages of the mushaf", () => {
  const T = P.PAGE_START
  assert.strictEqual(T.length, 604)
  assert.strictEqual(M.pageOf(T, 1, 1), 1)
  assert.strictEqual(M.pageOf(T, 1, 7), 1)
  assert.strictEqual(M.pageOf(T, 2, 1), 2)
  assert.strictEqual(M.pageOf(T, 2, 255), 42)
  assert.strictEqual(M.pageOf(T, 18, 1), 293)
  assert.strictEqual(M.pageOf(T, 114, 6), 604)
  assert.ok(M.endsPage(T, 1, 7, 7))
  assert.ok(!M.endsPage(T, 1, 6, 7))
  assert.ok(M.endsPage(T, 114, 6, 6))
  assert.ok(!M.endsPage(T, 112, 4, 4))   // 112–114 share page 604
})

t("today's target, history and streak", () => {
  let r = M.recordPage({ day: "2026-12-15", pages: [1, 2, 3], lastPage: 3 }, {}, "2026-12-16", 4, 2)
  assert.deepStrictEqual(r.reading, { day: "2026-12-16", pages: [4], lastPage: 4 })
  assert.ok(r.fresh && !r.reachedTarget)
  r = M.recordPage(r.reading, r.history, "2026-12-16", 5, 2)
  assert.ok(r.reachedTarget)
  r = M.recordPage(r.reading, r.history, "2026-12-16", 5, 2)
  assert.ok(!r.fresh && !r.reachedTarget)
  const h = { "2026-12-13": 5, "2026-12-14": 5, "2026-12-15": 6, "2026-12-16": 1 }
  assert.strictEqual(M.streak(h, "2026-12-16", 5), 3)
  h["2026-12-16"] = 5
  assert.strictEqual(M.streak(h, "2026-12-16", 5), 4)
  assert.strictEqual(M.streak({}, "2026-12-16", 5), 0)
  assert.strictEqual(M.streak({ "2026-02-28": 5, "2026-03-01": 5 }, "2026-03-01", 5), 2)
  assert.strictEqual(M.nextPage({ lastPage: 604 }), 1)
  assert.strictEqual(M.nextPage({ lastPage: 41 }), 42)
  assert.strictEqual(M.nextPage(null), 1)
  assert.strictEqual(M.dayKey(new Date(2026, 0, 5)), "2026-01-05")
})

t("reminder times", () => {
  assert.strictEqual(M.parseTime("05:30"), 330)
  assert.strictEqual(M.parseTime("24:00"), -1)
  assert.deepStrictEqual(M.normalizeTimes(["21:00", "5:30", "21:00", "x"]), ["05:30", "21:00"])
  const all = [true, true, true, true, true, true, true]
  const now = new Date(2026, 11, 16, 6, 0)            // a Wednesday
  assert.strictEqual(M.nextReminder(now, ["05:30", "21:00"], all).getTime(), new Date(2026, 11, 16, 21, 0).getTime())
  assert.strictEqual(M.nextReminder(new Date(2026, 11, 16, 22, 0), ["05:30"], all).getTime(), new Date(2026, 11, 17, 5, 30).getTime())
  const fridays = [false, false, false, false, false, true, false]
  assert.strictEqual(M.nextReminder(now, ["09:00"], fridays).getTime(), new Date(2026, 11, 18, 9, 0).getTime())
  assert.strictEqual(M.nextReminder(now, [], all), null)
  assert.strictEqual(M.nextReminder(now, ["09:00"], [false, false, false, false, false, false, false]), null)
  assert.strictEqual(M.cleanMessage("hi\nthere"), "hi there")
})

t("digits and names", () => {
  assert.strictEqual(M.arabicDigits(255), "٢٥٥")
  assert.strictEqual(M.stripMarks("سُورَةُ ٱلْفَاتِحَةِ"), "سورة الفاتحة")
})

t("tafseer URLs are only built from a real ayah", () => {
  const u = M.tafsirUrls(2, 255, 286)
  assert.strictEqual(u.length, 4)
  assert.strictEqual(u[0], "https://api.quran.com/api/v4/verses/by_key/2:255?words=true&word_fields=text_uthmani&translations=20")
  assert.strictEqual(u[1], "https://api.quran.com/api/v4/tafsirs/16/by_ayah/2:255")
  assert.strictEqual(u[2], "https://api.quran.com/api/v4/tafsirs/169/by_ayah/2:255")
  assert.strictEqual(u[3], "https://api.quran.com/api/v4/tafsirs/14/by_ayah/2:255")
  assert.deepStrictEqual(M.tafsirUrls(2, 287, 286), [])
  assert.deepStrictEqual(M.tafsirUrls(2, 0, 286), [])
  assert.deepStrictEqual(M.tafsirUrls(115, 1, 5), [])
  assert.deepStrictEqual(M.tafsirUrls("2", 1, 286), [])
  assert.deepStrictEqual(M.tafsirUrls(2, 1.5, 286), [])
  assert.deepStrictEqual(M.tafsirUrls(2, 1, 999), [])
  assert.strictEqual(M.TAFSIR_WRITE_OUT, "\u001e%{http_code}\u001e")
})

t("parses a real tafseer response (112:1)", () => {
  const raw = fs.readFileSync(__dirname + "/fixture-tafsir-112-1.txt", "utf8")
  const r = M.parseTafsir(raw, 112, 1)
  assert.ok(!r.error, r.error)
  assert.strictEqual(r.words.length, 4)
  assert.strictEqual(r.words[0].ar, "قُلْ")
  assert.strictEqual(r.words[3].ar, "أَحَدٌ")
  assert.strictEqual(r.words[2].en, "(is) Allah")
  assert.strictEqual(r.words[0].en, "Say")
  assert.strictEqual(r.words[0].tr, "qul")
  assert.ok(r.translation.startsWith("Say, \"He is All"), r.translation)
  assert.ok(!/<|foot_note/.test(r.translation), r.translation)
  assert.ok(r.muyassar.startsWith("قل"), r.muyassar)
  assert.strictEqual(r.juz, 30); assert.strictEqual(r.page, 604); assert.strictEqual(r.sajda, false)
  assert.ok(r.kathir.length > 5)
  assert.ok(r.kathir[0].heading)
  assert.ok(r.kathir.some(b => b.arabic))
  assert.ok(r.kathir.every(b => b.text.indexOf("<") === -1 || !/<\/?(p|h2)/.test(b.text)))
  assert.strictEqual(r.kathirFrom, 1); assert.strictEqual(r.kathirTo, 4)
  // The Arabic original of Ibn Kathir, beside the English abridgment.
  assert.ok(r.kathirAr.length > 10)
  assert.ok(r.kathirAr.every(b => !b.arabic && !/[<>]/.test(b.text)))
  assert.ok(/[\u0600-\u06FF]/.test(r.kathirAr[0].text) && !/[A-Za-z]/.test(r.kathirAr.map(b => b.text).join("")))
})

t("a tafseer response for another ayah, or a broken one, is not shown", () => {
  const raw = fs.readFileSync(__dirname + "/fixture-tafsir-112-1.txt", "utf8")
  assert.ok(M.parseTafsir(raw, 113, 1).error)
  assert.strictEqual(M.parseTafsir("garbage", 112, 1).error, "network")
  assert.strictEqual(M.parseTafsir("\u001e000\u001e\u001e000\u001e\u001e000\u001e\u001e000\u001e", 112, 1).error, "network")
  assert.strictEqual(M.parseTafsir("x\u001e500\u001ey\u001e404\u001e{\u001e200\u001ez\u001e200\u001e", 112, 1).error, "data")
  // One part failing leaves the others.
  const parts = M.splitResponses(raw)
  const partial = parts[0].body + "\u001e200\u001e" + "oops\u001e503\u001e" + parts[2].body + "\u001e200\u001e" + "{}\u001e200\u001e"
  const r = M.parseTafsir(partial, 112, 1)
  assert.ok(!r.error && r.muyassar === "" && r.words.length === 4 && r.kathir.length > 0 && r.kathirAr.length === 0)
  // Only three responses means the run was cut short.
  const three = parts.slice(0, 3).map(p => p.body + "\u001e200\u001e").join("")
  assert.strictEqual(M.parseTafsir(three, 112, 1).error, "network")
  // A tafseer from another work is not passed off as the Arabic Ibn Kathir.
  const wrong = parts.slice(0, 3).map(p => p.body + "\u001e200\u001e").join("") + parts[3].body.replace('"resource_id":14', '"resource_id":15') + "\u001e200\u001e"
  assert.strictEqual(M.parseTafsir(wrong, 112, 1).kathirAr.length, 0)
})

t("tafseer HTML becomes plain text; markup-shaped input stays inert", () => {
  assert.strictEqual(M.plainText('a<span class="blue"> b</span> &amp; c<sup foot_note=1>1</sup>'), "a b & c")
  assert.strictEqual(M.plainText("&lt;img src=x&gt;"), "<img src=x>")   // shown as PlainText
  assert.strictEqual(M.plainText('<img src="https://example.invalid/t">hi'), "hi")
  assert.strictEqual(M.plainText("x&#0;y&#x7;z&#1600;"), "x y zـ")
  assert.strictEqual(M.plainText("a\u0000\nb"), "a b")
  assert.strictEqual(M.plainText(null), "")
  assert.strictEqual(M.plainText("x".repeat(10), 4), "xxxx")
  const b = M.htmlBlocks("<h2>Title</h2><p>Allah said,</p><p>قُلْ هُوَ ٱللَّهُ</p><p></p><p>(Say) <b>more</b></p><script>x</script>")
  assert.deepStrictEqual(b, [
    { heading: true, arabic: false, text: "Title" },
    { heading: false, arabic: false, text: "Allah said," },
    { heading: false, arabic: true, text: "قُلْ هُوَ ٱللَّهُ" },
    { heading: false, arabic: false, text: "(Say) more" }
  ])
  assert.ok(M.htmlBlocks("<p>" + "x".repeat(100000) + "</p>")[0].text.length <= 60000)
  // Malformed remote markup must parse in linear time (it runs on the shell's thread).
  const hostile = [
    "<sup>x".repeat(20000), "<script>x".repeat(20000), "<style>".repeat(15000),
    "<".repeat(120000), "<sup><b>".repeat(20000) + "</sup>", "<sup " + "a".repeat(120000),
  ]
  for (const h of hostile) {
    const t0 = Date.now()
    M.plainText(h); M.htmlBlocks(h)
    assert.ok(Date.now() - t0 < 2000, "malformed markup took " + (Date.now() - t0) + " ms")
  }
  assert.strictEqual(M.plainText("a<sup>1 never closed b"), "a")   // unclosed footnote: the rest is dropped
  assert.strictEqual(M.htmlBlocks("<p>one</p><p>two")[1].text, "two")
  const blocks = [{ text: "a".repeat(400) }, { text: "b".repeat(400) }, { text: "c".repeat(400) }]
  assert.strictEqual(M.previewBlocks(blocks, 900).length, 2)
  assert.strictEqual(M.previewBlocks([{ text: "z".repeat(5000) }], 900).length, 1)
  assert.deepStrictEqual(M.coveredAyat({ "112:1": {}, "112:3": {}, "113:1": {}, "x": {} }, 112, 2), [1, 3])
  assert.deepStrictEqual(M.coveredAyat(null, 5, 7), [7, 7])
})

t("tafseer-on-hover setting is saved and validated", () => {
  assert.strictEqual(M.defaults().tafsirHover, false)
  assert.strictEqual(M.adoptState({ tafsirHover: false }).tafsirHover, false)
  assert.strictEqual(M.adoptState({ tafsirHover: "no" }).tafsirHover, false)
})

console.log("ok - " + n + " tests")
