import QtQuick
import QtQuick.Controls
import qs.Commons
import qs.Commons as Commons
import qs.Ui
import "Model.js" as Model
import "Surahs.js" as Data

// The tafseer card for one ayah: badges (revelation, juz, page, hizb, sajda),
// a word-by-word breakdown as the illustration, then each part in Arabic
// with its English beside it: al-Muyassar with the Saheeh International
// translation, Ibn Kathir's Arabic original with its English abridgment.
// All of it comes from the bar widget (`q.tafsir`) and is drawn as plain text.
Rectangle {
  id: card
  required property var q
  property int ayah: 0
  property bool pinned: false
  property bool expanded: false
  property bool expandedAr: false
  readonly property bool hovered: hover.hovered
  signal closeRequested()
  signal pinRequested()

  readonly property var info: q.tafsir && q.tafsir.surah === q.surah && q.tafsir.ayah === ayah ? q.tafsir : null
  readonly property var meta: Data.SURAHS[q.surah - 1]
  readonly property var kathirShown: info ? (expanded ? info.kathir : Model.previewBlocks(info.kathir, 900)) : []
  readonly property bool kathirCut: info !== null && kathirShown.length < info.kathir.length
  readonly property var kathirArShown: info ? (expandedAr ? info.kathirAr : Model.previewBlocks(info.kathirAr, 700)) : []
  readonly property bool kathirArCut: info !== null && kathirArShown.length < info.kathirAr.length

  readonly property real pad: Style.space(12)
  readonly property real gap: Style.space(10)
  readonly property color accent: Commons.Color.accent
  readonly property color textColor: Commons.Color.popups.text
  function tint(c, a) { return Qt.rgba(c.r, c.g, c.b, a) }

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  onAyahChanged: { expanded = false; expandedAr = false; flick.contentY = 0 }
  // A new ayah's tafseer starts at the top.
  onInfoChanged: flick.contentY = 0

  implicitHeight: pad + header.height + gap + (info ? body.implicitHeight : status.implicitHeight + gap) + pad
  radius: Style.space(8)
  color: Commons.Color.popups.background
  border.width: 1
  border.color: tint(accent, 0.5)

  // Text the plugin draws itself, never markup.
  component Label: Text {
    textFormat: Text.PlainText
    color: card.textColor
    font.family: Style.font.family
    font.pixelSize: Style.font.body
  }
  component Dim: Label {
    color: Qt.darker(card.textColor, 1.45)
    font.pixelSize: Style.font.bodySmall
  }
  // Left-to-right English, whatever the interface language.
  component English: Label {
    LayoutMirroring.enabled: false
    horizontalAlignment: Text.AlignLeft
    wrapMode: Text.Wrap
    lineHeight: 1.15
  }
  // Right-to-left Arabic, in the Quran font.
  component Arabic: Label {
    LayoutMirroring.enabled: false
    horizontalAlignment: Text.AlignRight
    wrapMode: Text.Wrap
    font.family: card.q.quranFont
    font.pixelSize: Math.round(Style.font.body * 1.3)
    lineHeight: 1.2
  }
  // Right-to-left Arabic prose, in the interface font.
  component ArabicProse: Label {
    LayoutMirroring.enabled: false
    horizontalAlignment: Text.AlignRight
    wrapMode: Text.Wrap
    font.pixelSize: Math.round(Style.font.body * 1.1)
    lineHeight: 1.25
  }
  component Section: Label {
    // Full width, so the heading follows the layout's direction.
    width: parent ? parent.width : implicitWidth
    font.pixelSize: Style.font.caption
    font.bold: true
    color: card.accent
  }
  component Badge: Rectangle {
    id: badge
    property alias text: badgeText.text
    property bool strong: false
    width: badgeText.implicitWidth + Style.space(14)
    height: badgeText.implicitHeight + Style.space(6)
    radius: height / 2
    color: card.tint(card.accent, strong ? 0.22 : 0.1)
    border.width: 1
    border.color: card.tint(card.accent, strong ? 0.6 : 0.3)
    Label {
      id: badgeText
      anchors.centerIn: parent
      font.pixelSize: Style.font.caption
      color: badge.strong ? card.accent : card.textColor
    }
  }

  // Swallows clicks and hover so the ayat underneath don't react through the card.
  MouseArea { anchors.fill: parent; hoverEnabled: true; acceptedButtons: Qt.AllButtons }
  HoverHandler { id: hover }

  // ---------- Header ----------
  Item {
    id: header
    x: card.pad
    y: card.pad
    width: card.width - card.pad * 2
    height: Math.max(headCol.implicitHeight, headTools.implicitHeight)

    Column {
      id: headCol
      anchors.left: parent.left
      anchors.top: parent.top
      width: parent.width - headTools.width - Style.space(8)
      spacing: Style.space(2)
      Section { text: strings.t("tafsir.title") }
      Label {
        width: parent.width
        elide: Text.ElideRight
        font.bold: true
        text: strings.t("tafsir.ayah")
          .arg(card.q.arabicUi ? card.q.surahName(card.q.surah)
               : Model.stripMarks(card.meta[1]) + " · " + card.meta[2])
          .arg(Commons.I18n.formatNumber(card.q.surah) + ":" + Commons.I18n.formatNumber(card.ayah))
      }
    }

    Row {
      id: headTools
      anchors.right: parent.right
      anchors.top: parent.top
      spacing: Style.space(2)
      PanelActionButton {
        iconText: card.pinned ? "\u{F0404}" : "\u{F0403}"
        foreground: card.pinned ? card.accent : card.textColor
        tooltipText: strings.t(card.pinned ? "tafsir.unpin" : "tafsir.pin")
        onClicked: card.pinRequested()
      }
      PanelActionButton {
        iconText: "\u{F0156}"
        foreground: card.textColor
        tooltipText: strings.t("tafsir.close")
        onClicked: card.closeRequested()
      }
    }
  }

  // ---------- Loading / error ----------
  Column {
    id: status
    visible: !card.info
    anchors.top: header.bottom
    anchors.topMargin: card.gap
    x: card.pad
    width: card.width - card.pad * 2
    spacing: Style.space(8)
    Label {
      width: parent.width
      horizontalAlignment: Text.AlignHCenter
      wrapMode: Text.Wrap
      color: card.q.tafsirError !== "" ? Commons.Color.urgent : Qt.darker(card.textColor, 1.3)
      text: card.q.tafsirError !== "" ? "\u{F05D6}  " + strings.t("tafsir.error." + card.q.tafsirError)
                                      : strings.t("tafsir.loading")
    }
    Button {
      visible: card.q.tafsirError !== ""
      anchors.horizontalCenter: parent.horizontalCenter
      iconText: "\u{F0450}"
      text: strings.t("retry")
      bordered: true
      onClicked: card.q.loadTafsir(card.q.surah, card.ayah)
    }
  }

  // ---------- Body ----------
  Flickable {
    id: flick
    visible: card.info !== null
    anchors.top: header.bottom
    anchors.topMargin: card.gap
    anchors.bottom: parent.bottom
    anchors.bottomMargin: card.pad
    x: card.pad
    width: card.width - card.pad * 2
    contentWidth: width
    contentHeight: body.implicitHeight
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    ScrollBar.vertical: ScrollBar { policy: ScrollBar.AsNeeded }
    WheelScroll { flickable: flick; acceptedModifiers: Qt.NoModifier }

    Column {
      id: body
      width: flick.width - (flick.contentHeight > flick.height ? Style.space(10) : 0)
      spacing: card.gap

      // Where the ayah sits.
      Flow {
        width: parent.width
        spacing: Style.space(6)
        Badge { text: strings.t(card.meta[5] === "Meccan" ? "tafsir.meccan" : "tafsir.medinan") }
        Badge { visible: !!card.info && card.info.juz > 0; text: strings.t("tafsir.juz").arg(Commons.I18n.formatNumber(card.info ? card.info.juz : 0)) }
        Badge { visible: !!card.info && card.info.hizb > 0; text: strings.t("tafsir.hizb").arg(Commons.I18n.formatNumber(card.info ? card.info.hizb : 0)) }
        Badge { visible: !!card.info && card.info.page > 0; text: strings.t("tafsir.page").arg(Commons.I18n.formatNumber(card.info ? card.info.page : 0)) }
        Badge { visible: !!card.info && card.info.sajda; strong: true; text: "۩ " + strings.t("tafsir.sajda") }
      }

      // The illustration: the ayah word by word, right to left as it is read,
      // each word with its meaning and how it sounds.
      Section { visible: wordsFlow.visible; text: strings.t("tafsir.words") }
      Flow {
        id: wordsFlow
        visible: !!card.info && card.info.words.length > 0
        width: parent.width
        spacing: Style.space(6)
        LayoutMirroring.enabled: false
        layoutDirection: Qt.RightToLeft
        Repeater {
          model: card.info ? card.info.words : []
          delegate: Rectangle {
            id: tile
            required property var modelData
            readonly property real inner: Math.max(wAr.implicitWidth, wEn.implicitWidth, wTr.implicitWidth)
            width: Math.min(wordsFlow.width, inner + Style.space(16))
            height: wCol.implicitHeight + Style.space(10)
            radius: Style.space(6)
            color: tileHover.hovered ? card.tint(card.accent, 0.16) : card.tint(card.textColor, 0.05)
            border.width: 1
            border.color: card.tint(card.accent, tileHover.hovered ? 0.55 : 0.18)
            HoverHandler { id: tileHover }
            Column {
              id: wCol
              anchors.centerIn: parent
              width: parent.width - Style.space(12)
              spacing: Style.space(1)
              Label {
                id: wAr
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
                text: tile.modelData.ar
                font.family: card.q.quranFont
                font.pixelSize: Math.round(Style.font.body * 1.45)
              }
              Label {
                id: wEn
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
                visible: text !== ""
                text: tile.modelData.en
                font.pixelSize: Style.font.caption
                color: card.accent
              }
              Dim {
                id: wTr
                width: parent.width
                horizontalAlignment: Text.AlignHCenter
                elide: Text.ElideRight
                visible: text !== ""
                text: tile.modelData.tr
                font.pixelSize: Style.font.caption
                font.italic: true
              }
            }
          }
        }
      }

      // Arabic: Tafsir al-Muyassar.
      Section { visible: muyassar.visible; text: strings.t("tafsir.muyassar") }
      Arabic {
        id: muyassar
        visible: text !== ""
        width: parent.width
        text: card.info ? card.info.muyassar : ""
      }

      // English: the meaning.
      Section { visible: translation.visible; text: strings.t("tafsir.translation") }
      English {
        id: translation
        visible: text !== ""
        width: parent.width
        text: card.info ? card.info.translation : ""
      }

      // Ibn Kathir in his own Arabic, then the English abridgment.
      Section { visible: kathirArCol.visible; text: strings.t("tafsir.kathirAr") }
      Column {
        id: kathirArCol
        visible: card.kathirArShown.length > 0
        width: parent.width
        spacing: Style.space(6)
        Repeater {
          model: card.kathirArShown
          delegate: ArabicProse {
            required property var modelData
            width: kathirArCol.width
            text: modelData.text
          }
        }
      }
      Button {
        anchors.left: parent.left
        visible: card.kathirArCut || card.expandedAr
        iconText: card.expandedAr ? "\u{F0143}" : "\u{F0140}"
        text: strings.t(card.expandedAr ? "tafsir.less" : "tafsir.moreAr")
        bordered: true
        onClicked: card.expandedAr = !card.expandedAr
      }

      Section { visible: kathirCol.visible; text: strings.t("tafsir.kathir") }
      Dim {
        visible: kathirCol.visible && !!card.info && card.info.kathirFrom !== card.info.kathirTo
        width: parent.width
        wrapMode: Text.Wrap
        text: card.info ? strings.t("tafsir.covers")
          .arg(Commons.I18n.formatNumber(card.info.kathirFrom))
          .arg(Commons.I18n.formatNumber(card.info.kathirTo)) : ""
      }
      Column {
        id: kathirCol
        visible: card.kathirShown.length > 0
        width: parent.width
        spacing: Style.space(6)
        Repeater {
          model: card.kathirShown
          delegate: Loader {
            required property var modelData
            width: kathirCol.width
            sourceComponent: modelData.arabic ? quoteBlock : modelData.heading ? headingBlock : paraBlock
            property var block: modelData
          }
        }
      }
      Button {
        anchors.left: parent.left
        visible: card.kathirCut || card.expanded
        iconText: card.expanded ? "\u{F0143}" : "\u{F0140}"
        text: strings.t(card.expanded ? "tafsir.less" : "tafsir.more")
        bordered: true
        onClicked: card.expanded = !card.expanded
      }

      Dim {
        width: parent.width
        wrapMode: Text.Wrap
        font.pixelSize: Style.font.caption
        text: strings.t("tafsir.sources")
      }
      // The sources in Arabic too, on their own line so neither language
      // reorders the other. Empty where the interface is Arabic already.
      Dim {
        visible: text !== ""
        width: parent.width
        LayoutMirroring.enabled: false
        horizontalAlignment: Text.AlignRight
        wrapMode: Text.Wrap
        font.pixelSize: Style.font.caption
        text: strings.t("tafsir.sourcesAr")
      }
    }
  }

  Component {
    id: headingBlock
    English {
      text: parent ? parent.block.text : ""
      font.bold: true
      color: card.accent
    }
  }
  Component {
    id: paraBlock
    English { text: parent ? parent.block.text : "" }
  }
  Component {
    id: quoteBlock
    Rectangle {
      implicitHeight: quote.implicitHeight + Style.space(10)
      radius: Style.space(4)
      color: card.tint(card.accent, 0.07)
      Arabic {
        id: quote
        x: Style.space(8)
        y: Style.space(5)
        width: parent.width - Style.space(16)
        text: parent.parent ? parent.parent.block.text : ""
        color: card.accent
      }
    }
  }
}
