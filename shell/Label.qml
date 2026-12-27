import QtQuick

Text {
  property real size: 18
  textFormat: Text.PlainText
  color: Theme.strong
  font.family: Theme.font
  font.pixelSize: Theme.px(size)
}
