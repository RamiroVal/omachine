import QtQuick

Item {
  id: root

  signal playRequested(var game)
  signal optionsRequested(var game)
  signal sortRequested()

  readonly property var games: Store.sorted(Store.shownGames)
  readonly property bool byLetter: Store.order === "name"
  readonly property var game: games[grid.currentIndex] || null
  readonly property bool isOpen: game !== null && Store.openId(game) !== ""
  readonly property string gameId: game ? game.id : ""
  function letterOf(game) { return Store.isFavorite(game) ? Icons.named("favorite") : game.letter }
  readonly property var letters: games.map(letterOf)
    .filter(function(letter, i, all) { return all.indexOf(letter) === i })
  readonly property var hints: (game ? [
    [["A"], I18n.t(isOpen ? "game.return" : "game.play")], [["X"], I18n.t("game.options")], [["LT", "RT"], I18n.t(byLetter ? "hint.letter" : "hint.page")]
  ] : []).concat([
    [["Y"], I18n.t("hint.sort")], [["LB", "RB"], I18n.t("hint.section")], [["Menu"], I18n.t("menu.title")], [["Tools"], I18n.t("menu.tools")], [["B"], I18n.t("common.back")]
  ])

  // The list changes after a game, or when it is sorted in another way.
  property string held: Store.returned ? Store.returned[2] : ""
  property int place: 0
  function hold(index) {
    grid.currentIndex = index
    place = index
    held = gameId
  }
  function restore() {
    const found = games.findIndex(game => Store.isAny(game, held))
    grid.currentIndex = found >= 0 ? found : Math.max(0, Math.min(place, games.length - 1))
  }
  onGamesChanged: Qt.callLater(restore)
  Component.onCompleted: restore()

  function turnPage(direction) {
    const page = grid.columns * Math.max(1, Math.floor(grid.height / grid.cellHeight))
    if (grid.count > 0) hold(Math.max(0, Math.min(grid.count - 1, grid.currentIndex + direction * page)))
  }

  function toLetter(letter) {
    for (let i = 0; i < games.length; i++) {
      if (letterOf(games[i]) === letter) { hold(i); return }
    }
  }

  function input(action) {
    var at = game ? letters.indexOf(letterOf(game)) : 0
    if (action === "left") { if (grid.currentIndex % grid.columns > 0) hold(grid.currentIndex - 1) }
    else if (action === "right") {
      if (grid.currentIndex % grid.columns < grid.columns - 1 && grid.currentIndex < grid.count - 1) hold(grid.currentIndex + 1)
    }
    else if (action === "up") { if (grid.currentIndex >= grid.columns) hold(grid.currentIndex - grid.columns) }
    else if (action === "down") {
      const lastRow = Math.floor((grid.count - 1) / grid.columns)
      if (Math.floor(grid.currentIndex / grid.columns) < lastRow)
        hold(Math.min(grid.count - 1, grid.currentIndex + grid.columns))
    }
    else if (!byLetter && (action === "prevLetter" || action === "nextLetter")) turnPage(action === "nextLetter" ? 1 : -1)
    else if (action === "prevLetter") { if (at > 0) toLetter(letters[at - 1]) }
    else if (action === "nextLetter") { if (at < letters.length - 1) toLetter(letters[at + 1]) }
    else return false
    return true
  }

  Item {
    id: toolbar
    x: Theme.px(24)
    y: Theme.px(58)
    width: detail.x - Theme.px(56)
    height: Theme.px(44)

    Label {
      id: total
      anchors.verticalCenter: parent.verticalCenter
      text: I18n.tn("library.count", root.games.length)
      size: 24
      font.bold: true
      transformOrigin: Item.Left
      scale: root.byLetter ? 1 : Math.min(1, (toolbar.width - sorting.width - Theme.px(20)) / Math.max(1, width))
    }
    Label {
      id: sorting
      anchors { right: parent.right; verticalCenter: parent.verticalCenter }
      visible: !root.byLetter
      text: I18n.t(Store.orders[Store.order].label) + "  ↓"
      size: 16
      color: Theme.text
      MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.sortRequested() }
    }
    Row {
      anchors { right: parent.right; verticalCenter: parent.verticalCenter }
      visible: root.byLetter && root.letters.length > 1
      spacing: Theme.px(8)
      KeyCap { id: lt; key: "LT"; anchors.verticalCenter: parent.verticalCenter }
      ListView {
        id: strip
        orientation: ListView.Horizontal
        width: Math.min(contentWidth, toolbar.width - total.width - lt.width - rt.width - Theme.px(66))
        height: toolbar.height
        clip: true
        interactive: false
        model: root.letters
        currentIndex: root.game ? root.letters.indexOf(root.letterOf(root.game)) : -1
        highlightMoveDuration: Theme.duration(150)
        preferredHighlightBegin: width / 2 - Theme.px(22)
        preferredHighlightEnd: width / 2 + Theme.px(22)
        highlightRangeMode: ListView.ApplyRange
        delegate: Rectangle {
          id: letterItem
          required property string modelData
          readonly property bool active: ListView.isCurrentItem
          width: Theme.px(44)
          height: Theme.px(44)
          radius: Theme.rounding
          color: active ? Theme.selection : Qt.alpha(Theme.selection, 0)
          Behavior on color { ColorAnimation { duration: Theme.duration(150) } }
          Label {
            anchors.centerIn: parent
            text: letterItem.modelData
            font.bold: true
            color: letterItem.active ? Theme.accent : Theme.text
          }
          MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.toLetter(letterItem.modelData) }
        }
      }
      KeyCap { id: rt; key: "RT"; anchors.verticalCenter: parent.verticalCenter }
    }
  }

  GridView {
    id: grid
    readonly property real gap: Theme.px(20)
    readonly property int columns: Math.max(2, Math.ceil((toolbar.width + gap) / Theme.px(178)))

    x: toolbar.x - gap / 2
    y: Theme.px(110)
    width: toolbar.width + gap
    height: root.height - y - Theme.px(40)
    clip: true
    cellWidth: Math.floor(width / columns)
    cellHeight: Math.round((cellWidth - gap) * 1.5 + gap)
    cacheBuffer: cellHeight
    boundsBehavior: Flickable.StopAtBounds
    highlightMoveDuration: Theme.duration(150)
    highlightFollowsCurrentItem: true
    model: root.games
    delegate: Item {
      id: cell
      required property int index
      required property var modelData
      z: cover.z
      width: grid.cellWidth
      height: grid.cellHeight
      Cover {
        id: cover
        anchors { fill: parent; margins: grid.gap / 2 }
        game: cell.modelData
        growth: 1.06
        selected: grid.currentIndex === cell.index
        onOptionsPressed: { root.hold(cell.index); root.optionsRequested(game) }
        onPressed: {
          if (selected) return root.playRequested(game)
          root.hold(cell.index)
          Sounds.play("move")
        }
      }
    }
  }

  Rectangle {
    id: detail
    x: root.width - width - Theme.px(24)
    y: Theme.px(58)
    width: Theme.px(400)
    height: root.height - y - Theme.px(60)
    visible: root.game !== null
    color: Theme.bar
    radius: Theme.rounding
    border.width: Theme.px(2)
    border.color: Theme.line

    Placeholder { anchors.fill: banner; game: root.game }
    FadeImage {
      id: banner
      anchors { left: parent.left; right: parent.right; top: parent.top; margins: Theme.px(2) }
      height: Math.min(Theme.px(210), detail.height - Theme.px(350))
      sourceSize: Qt.size(0, height)
      source: root.game && root.game.hero ? "file://" + root.game.hero : ""
    }
    Column {
      id: facts
      anchors { left: parent.left; right: parent.right; top: banner.bottom; margins: Theme.px(24) }
      Connections {
        target: root
        function onGameIdChanged() { appear.restart() }
      }
      NumberAnimation { id: appear; target: facts; property: "opacity"; from: 0; to: 1; duration: Theme.duration(220); easing.type: Easing.OutCubic }
      spacing: Theme.px(20)
      Label {
        width: parent.width
        text: root.game ? root.game.title : ""
        size: 24
        font.bold: true
        wrapMode: Text.Wrap
        maximumLineCount: 3
        elide: Text.ElideRight
      }
      Column {
        width: parent.width
        spacing: Theme.px(10)
        Repeater {
          model: root.game ? [
            [I18n.t("game.activity"), Store.lastPlayedText(root.game)],
            [I18n.t("game.time"), Store.playtimeText(root.game)],
            [I18n.t("game.disk"), Store.sizeText(root.game)],
            [I18n.t("game.store"), Store.severalStores ? (root.game.versions || [root.game]).map(game => Store.storeNames[game.source]).join(", ") : ""]
          ].filter(function(row) { return row[1] !== "" }) : []
          Row {
            id: fact
            required property var modelData
            Label { width: Theme.px(120); text: fact.modelData[0]; size: 16; color: Theme.text }
            Label { text: fact.modelData[1]; size: 16 }
          }
        }
      }
    }
    Row {
      id: buttons
      anchors { left: parent.left; right: parent.right; bottom: parent.bottom; margins: Theme.px(24) }
      spacing: Theme.px(12)
      ActionButton {
        width: (buttons.width - buttons.spacing) / 2
        key: "A"; text: I18n.t(root.isOpen ? "game.return" : "game.play"); primary: true
        onClicked: root.playRequested(root.game)
      }
      ActionButton {
        width: (buttons.width - buttons.spacing) / 2
        key: "X"; text: I18n.t("game.options")
        onClicked: root.optionsRequested(root.game)
      }
    }
  }
}
