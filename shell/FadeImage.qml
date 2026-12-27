import QtQuick

Item {
  id: root

  property string source: ""
  property int fillMode: Image.PreserveAspectCrop
  property int horizontalAlignment: Image.AlignHCenter
  property int verticalAlignment: Image.AlignVCenter
  property size sourceSize: Qt.size(0, 0)
  property int fadeTime: 260
  property bool oneAtATime: false
  readonly property int leaveTime: oneAtATime ? 110 : 0

  property bool flipped: false
  readonly property Image front: flipped ? second : first
  readonly property Image back: flipped ? first : second

  onSourceChanged: {
    release.stop()
    if (oneAtATime) leave(front)
    if (String(back.source) === source && back.status === Image.Ready) { swap(); return }
    back.source = source
    if (source === "") swap()
  }

  function settle(image) {
    if (image === back && source !== "" && (image.status === Image.Ready || image.status === Image.Error)) swap()
  }

  function leave(image) {
    if (vanish.running && vanish.target === image) return
    entrance.stop()
    vanish.stop()
    vanish.target = image
    vanish.start()
  }

  function swap() {
    var old = front
    flipped = !flipped
    old.z = 0
    front.z = 1
    front.opacity = 0
    if (oneAtATime || front.status !== Image.Ready) leave(old)
    entrance.stop()
    appear.target = front
    entrance.start()
    release.restart()
  }

  SequentialAnimation {
    id: entrance
    PauseAnimation { duration: Theme.duration(root.leaveTime) }
    NumberAnimation { id: appear; property: "opacity"; to: 1; duration: Theme.duration(root.fadeTime - root.leaveTime); easing.type: Easing.OutCubic }
  }
  NumberAnimation { id: vanish; property: "opacity"; to: 0; duration: Theme.duration(root.oneAtATime ? root.leaveTime : root.fadeTime); easing.type: Easing.OutCubic }
  Timer { id: release; interval: Theme.duration(root.fadeTime) + 40; onTriggered: root.back.source = "" }

  component Layer: Image {
    anchors.fill: parent
    asynchronous: true
    fillMode: root.fillMode
    horizontalAlignment: root.horizontalAlignment
    verticalAlignment: root.verticalAlignment
    sourceSize: root.sourceSize.width > 0 || root.sourceSize.height > 0 ? root.sourceSize : undefined
    onStatusChanged: root.settle(this)
  }
  Layer { id: first }
  Layer { id: second }
}
