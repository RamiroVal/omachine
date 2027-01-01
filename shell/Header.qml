import QtQuick

Item {
  id: root

  property int current: 0
  property real backgroundOpacity: 1
  signal picked(int index)
  signal updateRequested()

  height: Theme.px(40)

  Rectangle { anchors.fill: parent; color: Theme.bar; opacity: root.backgroundOpacity }

  Row {
    anchors { left: parent.left; leftMargin: Theme.px(24); verticalCenter: parent.verticalCenter }
    spacing: Theme.px(12)
    Logo {
      id: logo
      cell: Math.max(1, Math.floor(root.height * 0.75 / rows.length))
      color: Theme.accent
      anchors.verticalCenter: parent.verticalCenter
    }
    Wordmark {
      anchors.verticalCenter: parent.verticalCenter
      visible: Theme.px(60) + logo.width + implicitWidth < tabs.x
      cell: Math.max(1, Theme.px(2))
      color: Theme.strong
    }
  }

  Row {
    id: tabs
    x: Math.min((root.width - width) / 2, status.x - width - Theme.px(24))
    anchors.verticalCenter: parent.verticalCenter
    spacing: Theme.px(8)
    Repeater {
      id: tabItems
      model: [I18n.t("section.home"), I18n.t("section.library")]
      Item {
        id: tab
        required property int index
        required property string modelData
        width: name.implicitWidth + Theme.px(24)
        height: Theme.px(28)
        Label {
          id: name
          anchors.centerIn: parent
          text: tab.modelData
          size: 14
          font.bold: true
          color: root.current === tab.index ? Theme.accent : Theme.text
          Behavior on color { ColorAnimation { duration: Theme.duration(200) } }
        }
        MouseArea { anchors.fill: parent; cursorShape: Qt.PointingHandCursor; onClicked: root.picked(tab.index) }
      }
    }
  }
  Rectangle {
    readonly property Item target: tabItems.count > root.current ? tabItems.itemAt(root.current) : null
    x: tabs.x + (target ? target.x : 0)
    y: tabs.y
    width: target ? target.width : 0
    height: tabs.height
    radius: Theme.rounding
    color: Qt.alpha(Theme.accent, 0.16)
    border.width: Math.max(1, Theme.px(1))
    border.color: Theme.accent
    Behavior on x { enabled: root.visible; NumberAnimation { duration: Theme.duration(240); easing.type: Easing.OutCubic } }
    Behavior on width { NumberAnimation { duration: Theme.duration(240); easing.type: Easing.OutCubic } }
  }

  Row {
    id: status
    anchors { right: parent.right; rightMargin: Theme.px(24); verticalCenter: parent.verticalCenter }
    spacing: Theme.px(24)

    Row {
      anchors.verticalCenter: parent.verticalCenter
      visible: Store.update !== null
      spacing: Theme.px(6)
      Label { anchors.verticalCenter: parent.verticalCenter; text: Icons.named("update"); size: 16; color: Theme.accent }
      Label { anchors.verticalCenter: parent.verticalCenter; text: Store.update ? I18n.t("update.short", Store.update.version) : ""; size: 13; font.bold: true; color: Theme.accent }
      TapHandler { onTapped: root.updateRequested() }
      HoverHandler { cursorShape: Qt.PointingHandCursor }
    }
    Repeater {
      model: Machine.readings
      Row {
        id: reading
        required property var modelData
        spacing: Theme.px(8)
        anchors.verticalCenter: parent.verticalCenter
        Rectangle {
          width: Theme.px(6)
          height: width
          anchors.verticalCenter: parent.verticalCenter
          color: reading.modelData.alert ? Theme.alert : Theme.accent
        }
        Column {
          Label { text: reading.modelData.name; size: 9; font.bold: true; color: Theme.text }
          Label { text: reading.modelData.value; size: 13; font.bold: true; color: reading.modelData.alert ? Theme.alert : Theme.strong }
        }
      }
    }
    Label {
      anchors.verticalCenter: parent.verticalCenter
      text: Clock.text
      size: 18
      font.bold: true
    }
  }
}
