import QtQuick

Item {
  id: root

  signal playRequested(var game)
  signal optionsRequested(var game)

  property int index: 0
  property real shift: 0
  readonly property int count: Math.max(4, Math.min(12, Math.floor((width - Theme.px(48)) / Theme.px(126))))
  readonly property var shown: Store.recentGames.slice(0, count)
  readonly property var game: shown[Math.min(index, shown.length - 1)] || null
  readonly property string gameId: game ? game.id : ""
  readonly property var hints: [
    [["A"], I18n.t("game.play")], [["X"], I18n.t("game.options")], [["LB", "RB"], I18n.t("hint.section")], [["≡"], I18n.t("menu.title")], [["⧉", "≡"], I18n.t("menu.tools")], [["B"], I18n.t("common.exit")]
  ]

  function input(action) {
    if (action === "left") index = Math.max(0, index - 1)
    else if (action === "right") index = Math.min(shown.length - 1, index + 1)
    else return false
    return true
  }

  Connections { target: Store; function onReadyChanged() { root.index = Store.returnIndex(root.shown) } }

  property string kept: ""
  Connections {
    target: Store
    function onLaunchingChanged() { if (Store.launching) root.kept = Store.launching.id }
    function onGamesChanged() {
      if (root.kept === "") return
      var at = root.shown.findIndex(function(game) { return game.id === root.kept })
      if (at >= 0) root.index = at
      root.kept = ""
    }
  }

  property var heroGame: null
  onGameChanged: heroGame === null ? heroGame = game : heroDelay.restart()
  Timer { id: heroDelay; interval: 90; onTriggered: root.heroGame = root.game }
  function art(name) { return heroGame && heroGame[name] ? "file://" + heroGame[name] : "" }

  Item {
    id: stage
    width: parent.width
    height: root.height - Theme.px(236)
    clip: true

    Placeholder { anchors.fill: parent; game: root.heroGame; visible: root.art("hero") === "" }
    FadeImage {
      anchors.fill: parent
      source: root.art("hero")
      verticalAlignment: Image.AlignTop
      fadeTime: 280
    }
    Rectangle {
      width: parent.width * 0.62
      height: parent.height
      gradient: Gradient {
        orientation: Gradient.Horizontal
        GradientStop { position: 0; color: Qt.alpha(Theme.background, 0.94) }
        GradientStop { position: 0.45; color: Qt.alpha(Theme.background, 0.66) }
        GradientStop { position: 1; color: Qt.alpha(Theme.background, 0) }
      }
    }
    Rectangle {
      anchors { left: parent.left; right: parent.right; bottom: parent.bottom }
      height: Theme.px(250)
      gradient: Gradient {
        GradientStop { position: 0; color: Qt.alpha(Theme.background, 0) }
        GradientStop { position: 0.6; color: Qt.alpha(Theme.background, 0.62) }
        GradientStop { position: 1; color: Theme.background }
      }
    }
    FadeImage {
      anchors { right: parent.right; bottom: parent.bottom; rightMargin: Theme.px(40) - root.shift; bottomMargin: Theme.px(20) }
      width: Theme.px(256)
      height: Theme.px(144)
      source: root.art("logo")
      layer.enabled: Theme.light
      layer.effect: LogoShadow {}
      fillMode: Image.PreserveAspectFit
      oneAtATime: true
      horizontalAlignment: Image.AlignRight
      verticalAlignment: Image.AlignBottom
      sourceSize: Qt.size(width, height)
      fadeTime: 280
    }

    Column {
      id: info
      x: Theme.px(24) + root.shift
      anchors { bottom: parent.bottom; bottomMargin: Theme.px(24) }
      width: Math.min(Theme.px(880), parent.width - Theme.px(340))
      spacing: Theme.px(10)
      visible: root.game !== null

      transform: Translate { id: slide }
      Connections {
        target: root
        function onGameIdChanged() { enter.restart() }
      }
      ParallelAnimation {
        id: enter
        NumberAnimation { target: slide; property: "x"; from: -Theme.px(18); to: 0; duration: Theme.duration(240); easing.type: Easing.OutCubic }
        NumberAnimation { target: info; property: "opacity"; from: 0; to: 1; duration: Theme.duration(240); easing.type: Easing.OutCubic }
      }

      Rectangle {
        width: badge.implicitWidth + Theme.px(16)
        height: Theme.px(22)
        radius: Theme.rounding
        color: Theme.strong
        Label {
          id: badge
          anchors.centerIn: parent
          text: root.game ? Store.storeNames[root.game.source].toUpperCase() : ""
          size: 12
          font.bold: true
          font.letterSpacing: Theme.px(0.5)
          color: Theme.inkOn(Theme.strong)
        }
      }
      Label {
        width: parent.width
        text: root.game ? root.game.title : ""
        size: 38
        font.bold: true
        wrapMode: Text.Wrap
        maximumLineCount: 2
        elide: Text.ElideRight
        lineHeight: 1.05
      }
      Row {
        spacing: Theme.px(14)
        Label {
          text: root.game && (root.game.lastPlayed || root.game.playtimeMinutes) ? I18n.t("game.continue") : I18n.t("game.start")
          size: 15
          font.bold: true
          font.letterSpacing: Theme.px(1)
          color: Theme.accent
        }
        Label {
          size: 15
          text: root.game ? [Store.playtimeText(root.game), Store.lastPlayedText(root.game), Store.sizeText(root.game)]
            .filter(function(part) { return part !== "" }).map(function(part) { return "·  " + part }).join("  ") : ""
        }
      }
    }
  }

  Row {
    x: Theme.px(24) + root.shift
    y: root.height - Theme.px(220)
    spacing: Theme.px(14)
    Repeater {
      model: root.shown
      Cover {
        required property int index
        required property var modelData
        game: modelData
        width: Theme.px(108)
        height: Theme.px(162)
        selected: root.index === index
        onPressed: selected ? root.playRequested(game) : (root.index = index, Sounds.play("move"))
        onOptionsPressed: { root.index = index; root.optionsRequested(game) }
      }
    }
  }
}
