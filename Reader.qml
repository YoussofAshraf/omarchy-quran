import QtQuick
import QtQuick.Controls
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model

// The mushaf card's content: header with the surah and reciter pickers, the
// ayat with the one being recited highlighted, and the transport. All state
// lives in the bar widget (`q`); this only draws it and calls back.
Item {
  id: reader
  required property var q
  readonly property Item keyTarget: keys
  // In its own window rather than the bar's card.
  property bool windowed: false
  property bool showSettings: false
  signal closeRequested()

  // Wide (a big window): today's target and the surah list sit in a sidebar.
  readonly property bool wide: width >= Style.space(860)
  readonly property real sideWidth: wide ? Math.min(Style.space(320), width * 0.3) : 0
  readonly property real mainX: wide ? sideWidth + gap * 1.6 : 0
  readonly property real mainWidth: width - mainX

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  readonly property real gap: Style.space(10)
  readonly property real quranSize: Math.round(Style.font.heading * 1.45 * q.fontScale)
  readonly property color accent: Commons.Color.accent
  function tint(c, a) { return Qt.rgba(c.r, c.g, c.b, a) }

  component Label: Text {
    textFormat: Text.PlainText
    color: Commons.Color.popups.text
    font.family: Style.font.family
    font.pixelSize: Style.font.body
  }

  component Dim: Label {
    color: Qt.darker(Commons.Color.popups.text, 1.45)
    font.pixelSize: Style.font.bodySmall
  }

  Item {
    id: keys
    focus: true
    Keys.onPressed: function(event) {
      var k = event.key
      if (k === Qt.Key_Space) q.togglePlay()
      else if (k === Qt.Key_Down || k === Qt.Key_J) q.step(1)
      else if (k === Qt.Key_Up || k === Qt.Key_K) q.step(-1)
      else if (k === Qt.Key_N) { if (q.surah < 114) q.openSurah(q.surah + 1) }
      else if (k === Qt.Key_P) { if (q.surah > 1) q.openSurah(q.surah - 1) }
      else if (k === Qt.Key_Plus || k === Qt.Key_Equal) q.setFontScale(q.fontScale + 0.1)
      else if (k === Qt.Key_Minus) q.setFontScale(q.fontScale - 0.1)
      else if (k === Qt.Key_S) q.cycleSleep()
      else if (k === Qt.Key_A) q.setAutoNext(!q.autoNext)
      else if (k === Qt.Key_R) q.cycleRepeat()
      else if (k === Qt.Key_M) q.markPageRead()
      else if (k === Qt.Key_W) q.toggleWindow()
      else if (k === Qt.Key_T) reader.toggleTafsir()
      else if (k === Qt.Key_Comma) { reader.hideTafsir(); reader.showSettings = !reader.showSettings }
      else if (k === Qt.Key_Escape) {
        if (reader.tafsirAyah > 0) reader.hideTafsir()
        else if (reader.showSettings) reader.showSettings = false
        else reader.closeRequested()
      }
      else return
      event.accepted = true
    }
  }

  // ---------- Tafseer card ----------
  // Resting on an ayah opens its tafseer next to it; moving onto the card keeps
  // it open. Pinned (the pin button, or `t` for the current ayah) it stays
  // until closed.
  property int tafsirAyah: 0        // the ayah the card shows; 0 when it's closed
  property bool tafsirPinned: false
  property int hoverAyah: 0
  property real tafsirRowTop: 0     // the ayah's row, in the page's coordinates
  property real tafsirRowBottom: 0

  function openTafsir(n, pin) {
    if (!q.ready || n < 1 || n > q.ayat.length) return
    var item = list.itemAtIndex(n - 1)
    if (item) {
      var p = item.mapToItem(page, 0, 0)
      tafsirRowTop = p.y
      tafsirRowBottom = p.y + item.height
    } else {
      tafsirRowTop = tafsirRowBottom = page.height * 0.3
    }
    tafsirAyah = n
    tafsirPinned = pin
    q.loadTafsir(q.surah, n)
  }

  function hideTafsir() {
    tafsirAyah = 0
    tafsirPinned = false
    hoverOpen.stop()
    hoverClose.stop()
  }

  // `t`: the current ayah's tafseer, pinned; again to close it.
  function toggleTafsir() {
    if (tafsirAyah === q.ayah && tafsirPinned) hideTafsir()
    else { showSettings = false; Qt.callLater(openTafsir, q.ayah, true) }
  }

  function rowHovered(n, inside) {
    if (inside) {
      hoverAyah = n
      if (n === tafsirAyah) { hoverClose.stop(); return }
      if (tafsirPinned || !q.tafsirHover) return
      // Quicker from one ayah to the next once a card is up.
      hoverOpen.interval = tafsirAyah > 0 ? 250 : 550
      hoverOpen.restart()
    } else {
      if (hoverAyah === n) hoverAyah = 0
      hoverOpen.stop()
      if (tafsirAyah > 0 && !tafsirPinned) hoverClose.restart()
    }
  }

  Timer {
    id: hoverOpen
    onTriggered: if (reader.hoverAyah > 0 && !reader.tafsirPinned) reader.openTafsir(reader.hoverAyah, false)
  }
  Timer {
    id: hoverClose
    interval: 350
    onTriggered: {
      if (reader.tafsirPinned || tafsirCard.hovered) return
      if (reader.hoverAyah > 0 && reader.hoverAyah === reader.tafsirAyah) return
      reader.hideTafsir()
    }
  }

  Connections {
    target: q
    function onSurahChanged() { reader.hideTafsir() }
    function onReadyChanged() { if (!q.ready) reader.hideTafsir() }
  }
  onShowSettingsChanged: if (showSettings) hideTafsir()

  // Header: surah title and the two pickers.
  Column {
    id: head
    x: reader.mainX
    width: reader.mainWidth
    spacing: reader.gap

    Item {
      width: parent.width
      height: Math.max(titleCol.implicitHeight, tools.implicitHeight)

      Column {
        id: titleCol
        width: parent.width - tools.width - Style.space(8)
        spacing: Style.space(2)
        Dim {
          text: strings.t("title")
          font.bold: true
          color: reader.accent
          font.pixelSize: Style.font.caption
        }
        Text {
          width: parent.width
          elide: Text.ElideRight
          textFormat: Text.PlainText
          horizontalAlignment: Text.AlignLeft
          text: q.meta[1]
          color: Commons.Color.popups.text
          font.family: q.quranFont
          font.pixelSize: Math.round(Style.font.heading * 1.5)
          font.bold: true
        }
        Dim {
          width: parent.width
          elide: Text.ElideRight
          text: strings.t("surah.subtitle")
            .arg(q.meta[2] + " (" + q.meta[3] + ")")
            .arg(strings.tn("surah.ayat", q.ayahCount).arg(Commons.I18n.formatNumber(q.ayahCount)))
            .arg(strings.t(q.meta[5] === "Meccan" ? "surah.meccan" : "surah.medinan"))
        }
      }

      Row {
        id: tools
        anchors.right: parent.right
        anchors.top: parent.top
        spacing: Style.space(4)
        PanelActionButton {
          iconText: reader.showSettings ? "\u{F0156}" : "\u{F08BB}"
          foreground: reader.showSettings ? reader.accent : Commons.Color.popups.text
          tooltipText: strings.t(reader.showSettings ? "settings.close" : "settings.open")
          onClicked: reader.showSettings = !reader.showSettings
        }
        PanelActionButton {
          iconText: q.tafsirHover ? "\u{F0208}" : "\u{F0209}"
          foreground: q.tafsirHover ? reader.accent : Commons.Color.popups.text
          tooltipText: strings.t("tafsir.hoverLabel")
          onClicked: q.setTafsirHover(!q.tafsirHover)
        }
        PanelActionButton {
          iconText: reader.windowed ? "\u{F0156}" : "\u{F03CC}"
          foreground: Commons.Color.popups.text
          tooltipText: strings.t(reader.windowed ? "window.close" : "window.open")
          onClicked: reader.windowed ? reader.closeRequested() : q.toggleWindow()
        }
        PanelActionButton {
          iconText: "\u{F09F3}"
          foreground: Commons.Color.popups.text
          opacity: q.fontScale > 0.7 ? 1 : 0.35
          tooltipText: strings.t("font.smaller")
          onClicked: q.setFontScale(q.fontScale - 0.1)
        }
        PanelActionButton {
          iconText: "\u{F09F4}"
          foreground: Commons.Color.popups.text
          opacity: q.fontScale < 2 ? 1 : 0.35
          tooltipText: strings.t("font.larger")
          onClicked: q.setFontScale(q.fontScale + 0.1)
        }
      }
    }

    Row {
      width: parent.width
      spacing: reader.gap
      SearchableDropdown {
        width: (parent.width - reader.gap) / 2
        label: strings.t("pick.surah")
        value: String(q.surah)
        options: q.surahOptions
        placeholderText: strings.t("pick.surahSearch")
        onChanged: function(v) { q.openSurah(Number(v)) }
      }
      SearchableDropdown {
        width: (parent.width - reader.gap) / 2
        label: strings.t("pick.reciter")
        value: q.reciter
        options: q.reciterOptions
        placeholderText: strings.t("pick.reciterSearch")
        onChanged: function(v) { q.setReciter(v) }
      }
    }

    // Today's target, compact, when there is no sidebar.
    TargetStrip {
      visible: !reader.wide
      width: parent.width
    }
  }

  // The ayat.
  Rectangle {
    id: page
    anchors.top: head.bottom
    anchors.topMargin: reader.gap
    anchors.bottom: controls.top
    anchors.bottomMargin: reader.gap
    x: reader.mainX
    width: reader.mainWidth
    visible: !reader.showSettings
    radius: Style.space(6)
    color: reader.tint(Commons.Color.popups.text, 0.03)
    border.width: 1
    border.color: reader.tint(Commons.Color.popups.text, 0.08)
    clip: true

    ListView {
      id: list
      anchors.fill: parent
      anchors.margins: Style.space(8)
      model: q.ayat
      spacing: Style.space(4)
      boundsBehavior: Flickable.StopAtBounds
      ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
      WheelScroll { flickable: list; acceptedModifiers: Qt.NoModifier }

      // Keep the highlighted ayah in view: leave the view alone while it sits
      // in the upper part, otherwise glide it to just above the middle.
      function follow(animate) {
        var i = q.ayah - 1
        if (i < 0 || i >= count) return
        var item = itemAtIndex(i)
        if (item) {
          var top = item.y - contentY
          if (top >= height * 0.05 && top + Math.min(item.height, height * 0.5) <= height * 0.7) return
        }
        var from = contentY
        positionViewAtIndex(i, item && item.height > height * 0.6 ? ListView.Beginning : ListView.Center)
        if (i === 0) positionViewAtBeginning()
        var to = contentY
        if (!animate || Math.abs(to - from) < 1) return
        contentY = from
        glide.from = from
        glide.to = to
        glide.restart()
      }

      NumberAnimation {
        id: glide
        target: list
        property: "contentY"
        duration: Style.duration(280)
        easing.type: Easing.Bezier
        easing.bezierCurve: Style.easeOut
      }

      Connections {
        target: q
        function onAyahChanged() { Qt.callLater(list.follow, true) }
        function onFontScaleChanged() { Qt.callLater(list.follow, false) }
      }
      onCountChanged: Qt.callLater(list.follow, false)
      // The card belongs next to its ayah: when the ayat scroll away, an
      // unpinned card the pointer isn't on closes.
      onContentYChanged: if (reader.tafsirAyah > 0 && !reader.tafsirPinned && !tafsirCard.hovered) reader.hideTafsir()
      Component.onCompleted: Qt.callLater(list.follow, false)

      header: Item {
        width: list.width
        height: Model.showsBasmala(reader.q.surah) && reader.q.ready ? basmala.implicitHeight + Style.space(16) : 0
        visible: height > 0
        Text {
          id: basmala
          anchors.centerIn: parent
          textFormat: Text.PlainText
          text: "بِسْمِ ٱللَّهِ ٱلرَّحْمَٰنِ ٱلرَّحِيمِ"
          color: reader.accent
          font.family: reader.q.quranFont
          font.pixelSize: Math.round(reader.quranSize * 1.1)
        }
      }

      delegate: Rectangle {
        id: row
        required property var modelData
        required property int index
        readonly property bool current: row.index === reader.q.ayah - 1
        readonly property bool live: current && reader.q.started
        readonly property real badge: Math.round(reader.quranSize * 1.15)
        LayoutMirroring.enabled: false
        LayoutMirroring.childrenInherit: true
        width: list.width - (list.contentHeight > list.height ? Style.space(10) : 0)
        height: Math.max(ayahText.implicitHeight, badge) + Style.space(20)
        radius: Style.space(6)
        color: current ? reader.tint(reader.accent, live ? 0.16 : 0.08)
          : rowMouse.containsMouse ? reader.tint(Commons.Color.popups.text, 0.05) : "transparent"
        border.width: current ? 1 : 0
        border.color: reader.tint(reader.accent, live ? 0.6 : 0.3)
        Behavior on color { ColorAnimation { duration: Style.duration(160) } }

        // The ayah number, on the side the line starts from.
        Rectangle {
          id: numberBadge
          anchors.right: parent.right
          anchors.rightMargin: Style.space(10)
          y: Style.space(10) + Math.max(0, (Math.min(ayahText.implicitHeight, reader.quranSize * 2) - height) / 2)
          width: row.badge
          height: row.badge
          radius: width / 2
          color: row.current ? reader.accent : "transparent"
          border.width: 1
          border.color: row.current ? reader.accent : reader.tint(Commons.Color.popups.text, 0.3)
          Text {
            anchors.centerIn: parent
            textFormat: Text.PlainText
            text: Model.arabicDigits(row.modelData.n)
            color: row.current ? Commons.Color.popups.background : Qt.darker(Commons.Color.popups.text, 1.2)
            font.family: reader.q.quranFont
            font.pixelSize: Math.round(row.badge * (row.modelData.n > 99 ? 0.4 : 0.48))
            font.bold: true
          }
        }

        Text {
          id: ayahText
          anchors.left: parent.left
          anchors.leftMargin: Style.space(14)
          anchors.right: numberBadge.left
          anchors.rightMargin: Style.space(12)
          y: Style.space(10)
          textFormat: Text.PlainText
          wrapMode: Text.Wrap
          horizontalAlignment: Text.AlignRight
          lineHeight: 1.2
          text: row.modelData.text + (row.modelData.sajda ? " ۩" : "")
          color: Commons.Color.popups.text
          // While reciting, the other ayat step back so the one being read stands out.
          opacity: !reader.q.started || row.current ? 1 : 0.5
          font.family: reader.q.quranFont
          font.pixelSize: reader.quranSize
          Behavior on opacity { NumberAnimation { duration: Style.duration(180); easing.type: Easing.OutCubic } }
        }

        // How far through this ayah the reciter is, filling right to left.
        Rectangle {
          visible: row.live
          anchors.bottom: parent.bottom
          anchors.bottomMargin: Style.space(4)
          anchors.right: parent.right
          anchors.rightMargin: Style.space(10)
          height: Math.max(2, Style.space(3))
          radius: height / 2
          width: (parent.width - Style.space(20)) * reader.q.progress
          color: reader.accent
        }

        MouseArea {
          id: rowMouse
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: reader.q.playAyah(row.modelData.n)
          onContainsMouseChanged: reader.rowHovered(row.modelData.n, containsMouse)
        }
      }
    }

    // Loading / error / empty.
    Column {
      visible: !q.ready
      anchors.centerIn: parent
      width: parent.width - Style.space(40)
      spacing: Style.space(10)
      Label {
        width: parent.width
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.Wrap
        font.pixelSize: Style.font.icon * 1.6
        color: q.error !== "" ? Commons.Color.urgent : reader.accent
        text: q.error !== "" ? "\u{F05D6}" : "\u{F05DA}"
      }
      Label {
        width: parent.width
        horizontalAlignment: Text.AlignHCenter
        wrapMode: Text.Wrap
        text: q.error !== "" ? strings.t("error." + q.error) : strings.t("loading")
      }
      Button {
        visible: q.error !== ""
        anchors.horizontalCenter: parent.horizontalCenter
        iconText: "\u{F0450}"
        text: strings.t("retry")
        bordered: true
        onClicked: { q.error = ""; q.load() }
      }
    }

    // Below the ayah when it sits in the upper half of the page, above it otherwise.
    Tafsir {
      id: tafsirCard
      q: reader.q
      ayah: reader.tafsirAyah
      pinned: reader.tafsirPinned
      readonly property real margin: Style.space(8)
      readonly property bool below: (reader.tafsirRowTop + reader.tafsirRowBottom) / 2 < page.height / 2
      width: Math.min(page.width - margin * 2, Style.space(reader.windowed ? 680 : 540))
      height: Math.min(implicitHeight, Math.max(Style.space(160), page.height * (reader.windowed ? 0.7 : 0.66)))
      x: (page.width - width) / 2
      y: below ? Math.max(margin, Math.min(reader.tafsirRowBottom + Style.space(4), page.height - height - margin))
               : Math.max(margin, Math.min(reader.tafsirRowTop - height - Style.space(4), page.height - height - margin))
      z: 10
      readonly property bool shown: reader.tafsirAyah > 0
      visible: opacity > 0
      opacity: shown ? 1 : 0
      scale: shown ? 1 : 0.97
      Behavior on opacity { NumberAnimation { duration: Style.duration(tafsirCard.shown ? 160 : 110); easing.type: Easing.OutCubic } }
      Behavior on scale { NumberAnimation { duration: Style.duration(160); easing.type: Easing.Bezier; easing.bezierCurve: Style.easeOut } }
      onPinRequested: reader.tafsirPinned = !reader.tafsirPinned
      onCloseRequested: reader.hideTafsir()
      onHoveredChanged: {
        if (hovered) hoverClose.stop()
        else if (reader.tafsirAyah > 0 && !reader.tafsirPinned) hoverClose.restart()
      }
    }
  }

  // Transport.
  Item {
    id: controls
    anchors.bottom: parent.bottom
    x: reader.mainX
    width: reader.mainWidth
    height: transport.implicitHeight + status.implicitHeight + Style.space(6)

    Dim {
      id: status
      anchors.top: parent.top
      width: parent.width
      horizontalAlignment: Text.AlignHCenter
      elide: Text.ElideRight
      text: q.error === "audio" ? strings.t("error.audio")
        : strings.t("status.position")
            .arg(Commons.I18n.formatNumber(q.ayah))
            .arg(Commons.I18n.formatNumber(q.ayahCount))
            .arg(q.reciterLabel(q.reciter))
        + (q.buffering ? "  ·  " + strings.t("status.buffering") : "")
        + (q.sleepTimed ? "  ·  " + strings.t("sleep.left").arg(Model.formatCountdown(q.sleepRemaining))
           : q.sleep === "surah" ? "  ·  " + strings.t("sleep.atSurahEnd") : "")
    }

    Row {
      id: transport
      anchors.bottom: parent.bottom
      anchors.horizontalCenter: parent.horizontalCenter
      spacing: Style.space(6)

      PanelActionButton {
        iconText: q.sleep === 0 ? "\u{F04B3}" : "\u{F04B2}"
        foreground: q.sleep === 0 ? reader.dim : reader.accent
        tooltipText: q.sleep === 0 ? strings.t("sleep.off")
          : q.sleep === "surah" ? strings.t("sleep.atSurahEnd")
          : strings.t("sleep.minutes").arg(Commons.I18n.formatNumber(q.sleep))
        onClicked: q.cycleSleep()
      }
      PanelActionButton {
        iconText: reader.repeatIcon
        foreground: q.repeat === "off" ? reader.dim : reader.accent
        tooltipText: strings.t("repeat." + q.repeat)
        onClicked: q.cycleRepeat()
      }
      PanelActionButton {
        iconText: "\u{F04AE}"
        foreground: Commons.Color.popups.text
        opacity: q.ayah > 1 ? 1 : 0.35
        tooltipText: strings.t("prev")
        onClicked: q.step(-1)
      }
      PanelActionButton {
        iconText: q.playing ? "\u{F03E4}" : "\u{F040A}"
        foreground: reader.accent
        fontSize: Style.font.icon * 1.5
        tooltipText: strings.t(q.playing ? "pause" : "play")
        onClicked: q.togglePlay()
      }
      PanelActionButton {
        iconText: "\u{F04AD}"
        foreground: Commons.Color.popups.text
        opacity: q.ayah < q.ayahCount ? 1 : 0.35
        tooltipText: strings.t("next")
        onClicked: q.step(1)
      }
      PanelActionButton {
        iconText: "\u{F04DB}"
        foreground: Commons.Color.popups.text
        opacity: q.started ? 1 : 0.35
        tooltipText: strings.t("stop")
        onClicked: q.stop()
      }
      PanelActionButton {
        iconText: "\u{F0662}"
        foreground: q.autoNext ? reader.accent : reader.dim
        tooltipText: strings.t(q.autoNext ? "autoNext.on" : "autoNext.off")
        onClicked: q.setAutoNext(!q.autoNext)
      }
    }
  }

  readonly property string repeatIcon: q.repeat === "surah" ? "\u{F0456}"
    : q.repeat === "ayah" ? "\u{F0458}"
    : "\u{F0457}"
  readonly property color dim: Qt.darker(Commons.Color.popups.text, 1.6)

  // ---------- Sidebar (wide) ----------
  Column {
    id: side
    visible: reader.wide
    width: reader.sideWidth
    height: parent.height
    spacing: reader.gap

    TargetCard { width: parent.width }

    Dim {
      width: parent.width
      wrapMode: Text.Wrap
      visible: text !== ""
      text: q.reminders.enabled && q.reminderDue > 0
        ? "\u{F009E}  " + strings.t("reminder.next").arg(Qt.formatDateTime(new Date(q.reminderDue), "ddd HH:mm"))
        : ""
    }

    PanelSectionHeader {
      text: strings.t("pick.surah")
      foreground: Commons.Color.popups.text
    }

    TextField {
      id: surahFilter
      width: parent.width
      placeholderText: strings.t("pick.surahSearch")
    }

    ListView {
      id: surahList
      width: parent.width
      height: Math.max(0, side.height - y)
      clip: true
      boundsBehavior: Flickable.StopAtBounds
      ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
      WheelScroll { flickable: surahList; acceptedModifiers: Qt.NoModifier }
      model: {
        var f = Model.stripMarks(surahFilter.text.toLowerCase().trim())
        if (f === "") return q.surahOptions
        return q.surahOptions.filter(function(o) {
          return Model.stripMarks(o.label.toLowerCase()).indexOf(f) !== -1 || o.description.toLowerCase().indexOf(f) !== -1
        })
      }
      currentIndex: -1
      Component.onCompleted: positionViewAtIndex(q.surah - 1, ListView.Center)
      delegate: Rectangle {
        id: srow
        required property var modelData
        readonly property bool current: Number(modelData.value) === q.surah
        width: surahList.width - Style.space(10)
        height: scol.implicitHeight + Style.space(10)
        radius: Style.space(4)
        color: current ? reader.tint(reader.accent, 0.16)
          : smouse.containsMouse ? reader.tint(Commons.Color.popups.text, 0.06) : "transparent"
        Column {
          id: scol
          x: Style.space(8)
          width: parent.width - Style.space(16)
          anchors.verticalCenter: parent.verticalCenter
          Label { width: parent.width; elide: Text.ElideRight; text: srow.modelData.label; font.bold: srow.current }
          Dim { width: parent.width; elide: Text.ElideRight; text: srow.modelData.description }
        }
        MouseArea {
          id: smouse
          anchors.fill: parent
          hoverEnabled: true
          cursorShape: Qt.PointingHandCursor
          onClicked: q.openSurah(Number(srow.modelData.value))
        }
      }
    }
  }

  // ---------- Today's target ----------
  component ProgressBar: Rectangle {
    property real value: 0
    height: Math.max(4, Style.space(5))
    radius: height / 2
    color: reader.tint(Commons.Color.popups.text, 0.1)
    Rectangle {
      height: parent.height
      radius: parent.radius
      width: parent.width * Math.max(0, Math.min(1, parent.value))
      color: reader.accent
      Behavior on width { NumberAnimation { duration: Style.duration(240); easing.type: Easing.OutCubic } }
    }
  }

  component TargetStrip: Item {
    implicitHeight: stripRow.implicitHeight
    Row {
      id: stripRow
      width: parent.width
      spacing: Style.space(8)
      Label {
        id: stripLabel
        anchors.verticalCenter: parent.verticalCenter
        font.pixelSize: Style.font.bodySmall
        color: q.targetMet ? reader.accent : Commons.Color.popups.text
        text: (q.targetMet ? "\u{F05E0} " : "\u{F04FE} ")
          + strings.t("target.short").arg(Commons.I18n.formatNumber(q.pagesDone)).arg(Commons.I18n.formatNumber(q.target))
          + (q.streakDays > 0 ? "   \u{F0238} " + Commons.I18n.formatNumber(q.streakDays) : "")
      }
      ProgressBar {
        anchors.verticalCenter: parent.verticalCenter
        width: Math.max(Style.space(40), parent.width - stripLabel.width - stripButton.width - Style.space(16))
        value: q.pagesDone / q.target
      }
      Button {
        id: stripButton
        anchors.verticalCenter: parent.verticalCenter
        iconText: "\u{F00C1}"
        text: strings.t("target.markShort").arg(Commons.I18n.formatNumber(q.currentPage))
        fontSize: Style.font.bodySmall
        bordered: true
        tooltipText: strings.t("target.markTip")
        onClicked: q.markPageRead()
      }
    }
  }

  component TargetCard: Rectangle {
    implicitHeight: card.implicitHeight + Style.space(24)
    radius: Style.space(8)
    color: reader.tint(reader.accent, q.targetMet ? 0.14 : 0.06)
    border.width: 1
    border.color: reader.tint(reader.accent, 0.3)
    Column {
      id: card
      x: Style.space(12)
      y: Style.space(12)
      width: parent.width - Style.space(24)
      spacing: Style.space(8)
      Dim {
        text: strings.t("target.title")
        font.bold: true
        color: reader.accent
        font.pixelSize: Style.font.caption
      }
      Row {
        spacing: Style.space(6)
        Label {
          text: Commons.I18n.formatNumber(q.pagesDone)
          font.pixelSize: Style.font.display
          font.bold: true
        }
        Dim {
          anchors.baseline: parent.children[0].baseline
          text: "/ " + strings.tn("pages", q.target).arg(Commons.I18n.formatNumber(q.target))
          font.pixelSize: Style.font.body
        }
      }
      ProgressBar { width: parent.width; value: q.pagesDone / q.target }
      Dim {
        width: parent.width
        wrapMode: Text.Wrap
        text: q.targetMet ? "\u{F05E0}  " + strings.t("target.met")
          : strings.t("target.left").arg(strings.tn("pages", q.target - q.pagesDone).arg(Commons.I18n.formatNumber(q.target - q.pagesDone)))
      }
      Dim {
        visible: q.streakDays > 0
        text: "\u{F0238}  " + strings.tn("streak.days", q.streakDays).arg(Commons.I18n.formatNumber(q.streakDays))
        color: reader.accent
      }
      Flow {
        width: parent.width
        spacing: Style.space(6)
        Button {
          iconText: "\u{F0BB0}"
          text: strings.t("target.continue").arg(Commons.I18n.formatNumber(q.continuePage))
          bordered: true
          onClicked: q.goToPage(q.continuePage)
        }
        Button {
          iconText: "\u{F00C1}"
          text: strings.t("target.mark").arg(Commons.I18n.formatNumber(q.currentPage))
          bordered: true
          tooltipText: strings.t("target.markTip")
          onClicked: q.markPageRead()
        }
      }
    }
  }

  // ---------- Settings ----------
  Flickable {
    id: settings
    visible: reader.showSettings
    anchors.top: head.bottom
    anchors.topMargin: reader.gap
    anchors.bottom: controls.top
    anchors.bottomMargin: reader.gap
    x: reader.mainX
    width: reader.mainWidth
    contentWidth: width
    contentHeight: settingsCol.implicitHeight
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
    WheelScroll { flickable: settings; acceptedModifiers: Qt.NoModifier }

    Column {
      id: settingsCol
      width: settings.width - Style.space(12)
      spacing: reader.gap

      PanelSectionHeader { text: strings.t("settings.playback"); foreground: Commons.Color.popups.text }
      Toggle {
        width: parent.width
        label: strings.t("autoNext.label")
        description: strings.t("autoNext.desc")
        checked: q.autoNext
        foreground: Commons.Color.popups.text
        onClicked: q.setAutoNext(!q.autoNext)
      }

      PanelSectionHeader { text: strings.t("tafsir.title"); foreground: Commons.Color.popups.text }
      Toggle {
        width: parent.width
        label: strings.t("tafsir.hoverLabel")
        description: strings.t("tafsir.hoverDesc")
        checked: q.tafsirHover
        foreground: Commons.Color.popups.text
        onClicked: q.setTafsirHover(!q.tafsirHover)
      }
      Dim {
        width: parent.width
        wrapMode: Text.Wrap
        text: strings.t("tafsir.sources")
      }

      PanelSectionHeader { text: strings.t("target.title"); foreground: Commons.Color.popups.text }
      NumberField {
        label: strings.t("target.perDay")
        from: 1
        to: 60
        value: q.target
        foreground: Commons.Color.popups.text
        onModified: function(v) { q.setTarget(v) }
      }
      Dim {
        width: parent.width
        wrapMode: Text.Wrap
        text: strings.t("target.howCounted")
      }
      Button {
        iconText: "\u{F0450}"
        text: strings.t("target.reset")
        bordered: true
        onClicked: q.resetToday()
      }

      PanelSectionHeader { text: strings.t("reminder.section"); foreground: Commons.Color.popups.text }
      Toggle {
        width: parent.width
        label: strings.t("reminder.enabled")
        description: q.reminders.enabled && q.reminderDue > 0
          ? strings.t("reminder.next").arg(Qt.formatDateTime(new Date(q.reminderDue), "ddd HH:mm"))
          : strings.t("reminder.desc")
        checked: q.reminders.enabled
        foreground: Commons.Color.popups.text
        onClicked: q.setReminders({ enabled: !q.reminders.enabled })
      }

      Column {
        width: parent.width
        spacing: reader.gap
        opacity: q.reminders.enabled ? 1 : 0.45

        Dim { text: strings.t("reminder.times"); font.bold: true }
        Flow {
          width: parent.width
          spacing: Style.space(6)
          Repeater {
            model: q.reminders.times
            delegate: Button {
              required property string modelData
              text: modelData
              iconText: "\u{F0156}"
              bordered: true
              tooltipText: strings.t("reminder.remove")
              onClicked: q.removeReminderTime(modelData)
            }
          }
          TextField {
            id: timeField
            width: Style.space(90)
            placeholderText: "HH:MM"
            maximumLength: 5
            onAccepted: if (q.addReminderTime(text)) text = ""
          }
          Button {
            iconText: "\u{F0415}"
            text: strings.t("reminder.add")
            bordered: true
            enabled: Model.parseTime(timeField.text) >= 0
            opacity: enabled ? 1 : 0.45
            onClicked: if (q.addReminderTime(timeField.text)) timeField.text = ""
          }
        }

        Dim { text: strings.t("reminder.days"); font.bold: true }
        Flow {
          width: parent.width
          spacing: Style.space(4)
          Repeater {
            model: 7
            delegate: Button {
              required property int index
              text: Qt.locale(Commons.I18n.formatLocale).dayName(index, Locale.ShortFormat)
              selected: q.reminders.days[index]
              bordered: true
              onClicked: q.toggleReminderDay(index)
            }
          }
        }

        Dim { text: strings.t("reminder.message"); font.bold: true }
        TextField {
          width: parent.width
          text: q.reminders.message
          placeholderText: strings.t("reminder.messageHint")
          maximumLength: 200
          onEditingFinished: if (text !== q.reminders.message) q.setReminders({ message: text })
        }

        Toggle {
          width: parent.width
          label: strings.t("reminder.skipWhenDone")
          checked: q.reminders.skipWhenDone
          foreground: Commons.Color.popups.text
          onClicked: q.setReminders({ skipWhenDone: !q.reminders.skipWhenDone })
        }
        Toggle {
          width: parent.width
          label: strings.t("reminder.kahfToggle")
          description: strings.t("reminder.kahfDesc")
          checked: q.reminders.kahf
          foreground: Commons.Color.popups.text
          onClicked: q.setReminders({ kahf: !q.reminders.kahf })
        }
        Button {
          iconText: "\u{F009E}"
          text: strings.t("reminder.test")
          bordered: true
          onClicked: q.remind(true)
        }
      }

      PanelSectionHeader { text: strings.t("settings.keys"); foreground: Commons.Color.popups.text }
      Dim {
        width: parent.width
        wrapMode: Text.Wrap
        text: strings.t("settings.keysHelp")
      }
      Dim {
        width: parent.width
        wrapMode: Text.Wrap
        text: strings.t("settings.hyprland")
      }
      Rectangle {
        width: parent.width
        height: bindText.implicitHeight + Style.space(12)
        radius: Style.space(4)
        color: reader.tint(Commons.Color.popups.text, 0.06)
        TextEdit {
          id: bindText
          x: Style.space(8)
          y: Style.space(6)
          width: parent.width - Style.space(16)
          readOnly: true
          selectByMouse: true
          wrapMode: TextEdit.WrapAnywhere
          textFormat: TextEdit.PlainText
          color: Commons.Color.popups.text
          font.family: Style.font.family
          font.pixelSize: Style.font.bodySmall
          text: "-- ~/.config/hypr/bindings.lua\no.bind(\"SUPER + ALT + Q\", \"Quran\", \"omarchy-shell " + q.ipcTarget + " window\")\n-- optional: always float it\no.window({ title = \"^Quran\" }, { float = true, center = true, size = { 1100, 800 } })"
        }
      }
      Item { width: 1; height: Style.space(8) }
    }
  }
}
