import QtQuick

Item {
  id: root

  signal playRequested(var game)
  signal optionsRequested(var game)
  signal allRequested()

  property int index: 0
  property real shift: 0
  // Enough to fill the row, which on a wide screen or with a small interface takes more.
  function roomIn(width) { return Math.max(12, Math.floor((width - Theme.px(34)) / Theme.px(122))) }
  readonly property int room: roomIn(width)
  readonly property var shown: Store.recentGames.slice(0, room)
  readonly property int hiddenGames: Store.recentGames.length - shown.length
  readonly property int last: shown.length - (hiddenGames > 0 ? 0 : 1)
  readonly property int position: Math.min(index, last)
  readonly property bool onAll: hiddenGames > 0 && position === last
  readonly property var game: shown[position] || null
  readonly property bool isOpen: game !== null && Store.openId(game) !== ""
  readonly property string gameId: game ? game.id : ""
  readonly property var hints: (onAll ? [
    [["A"], I18n.t("home.all")], [["LB", "RB"], I18n.t("hint.section")], [["Menu"], I18n.t("menu.title")], [["Tools"], I18n.t("menu.tools")]
  ] : [
    [["A"], I18n.t(isOpen ? "game.return" : "game.play")], [["X"], I18n.t("game.options")], [["LB", "RB"], I18n.t("hint.section")], [["Menu"], I18n.t("menu.title")], [["Tools"], I18n.t("menu.tools")]
  ]).concat(Gamepad.connected ? [] : [[["B"], I18n.t("menu.desktop")]])

  function input(action) {
    if (action === "left") index = Math.max(0, position - 1)
    else if (action === "right") index = Math.max(0, Math.min(last, position + 1))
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
      var at = root.shown.findIndex(function(game) { return Store.isAny(game, root.kept) })
      if (at >= 0) root.index = at
      root.kept = ""
    }
  }

  property var heroGame: null
  onGameChanged: if (game) heroGame === null ? heroGame = game : heroDelay.restart()
  Timer { id: heroDelay; interval: 90; onTriggered: if (root.game) root.heroGame = root.game }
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
      opacity: root.onAll ? 0 : 1
      Behavior on opacity { NumberAnimation { duration: Theme.duration(200); easing.type: Easing.OutCubic } }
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
      visible: root.game !== null || root.onAll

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

      Chip {
        visible: root.game !== null
        text: root.game ? Store.storeText(root.game) : ""
        size: 13
      }
      Label {
        width: parent.width
        text: root.game ? root.game.title : I18n.t(Store.hasAvailable ? "section.installed" : "section.library")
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
          visible: root.game !== null
          text: root.isOpen ? I18n.t("game.running") : root.game && (root.game.lastPlayed || root.game.playtimeMinutes) ? I18n.t("game.continue") : I18n.t("game.start")
          size: 15
          font.bold: true
          font.letterSpacing: Theme.px(1)
          color: Theme.accent
        }
        Label {
          size: 15
          text: root.game ? [Store.playtimeText(root.game), Store.lastPlayedText(root.game), Store.sizeText(root.game)]
            .filter(function(part) { return part !== "" }).map(function(part) { return "·  " + part }).join("  ") : I18n.tn("library.count", Store.recentGames.length)
        }
      }
    }
  }

  // Leaves part of the next cover in sight, so that it shows there is more.
  property real goal: 0
  property real scrolled: goal
  Behavior on scrolled { NumberAnimation { duration: Theme.duration(220); easing.type: Easing.OutCubic } }
  function follow() {
    var step = Theme.px(108) + covers.spacing, view = width - Theme.px(48), peek = Theme.px(54)
    var left = position * step - (position > 0 ? peek : 0)
    var right = position * step + Theme.px(108) + (position < last ? peek : 0)
    var most = Math.max(0, (last + 1) * step - covers.spacing - view)
    goal = Math.max(0, Math.min(most, Math.max(right - view, Math.min(left, goal))))
  }
  onPositionChanged: follow()
  onLastChanged: follow()
  onWidthChanged: follow()

  Row {
    id: covers
    x: Theme.px(24) + root.shift - root.scrolled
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
        selected: root.position === index
        onPressed: {
          if (selected) return root.playRequested(game)
          root.index = index
          Sounds.play("move")
        }
        onOptionsPressed: { root.index = index; root.optionsRequested(game) }
      }
    }
    Rectangle {
      id: all
      visible: root.hiddenGames > 0
      width: Theme.px(108)
      height: Theme.px(162)
      color: Theme.raised
      radius: Theme.rounding
      border.width: Theme.px(2)
      border.color: root.onAll ? Theme.accent : Theme.line
      scale: root.onAll ? 1.1 : 1
      Behavior on scale { NumberAnimation { duration: Theme.duration(200); easing.type: Easing.OutCubic } }
      Column {
        anchors.centerIn: parent
        spacing: Theme.px(6)
        Label { anchors.horizontalCenter: parent.horizontalCenter; text: "+" + root.hiddenGames; size: 28; font.bold: true; color: Theme.accent }
        Label {
          width: all.width - Theme.px(12)
          horizontalAlignment: Text.AlignHCenter
          wrapMode: Text.Wrap
          text: I18n.t("home.all")
          size: 14
        }
      }
      MouseArea {
        anchors.fill: parent
        cursorShape: Qt.PointingHandCursor
        onClicked: {
          if (root.onAll) return root.allRequested()
          root.index = root.last
          Sounds.play("move")
        }
      }
    }
  }
}
