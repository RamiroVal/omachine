import QtQuick
import Quickshell

// Detached, so that a shell restart doesn't cut the build short.
Item {
  visible: false
  Component.onCompleted: Quickshell.execDetached([decodeURIComponent(String(Qt.resolvedUrl("../install.sh")).replace("file://", "")), "--plugin"])
}
