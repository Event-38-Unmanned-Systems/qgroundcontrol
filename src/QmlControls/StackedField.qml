import QtQuick          2.12
import QtQuick.Layouts  1.12

import QGroundControl.Controls      1.0
import QGroundControl.ScreenTools   1.0

// Small label above a full-width field, matching the waypoint Altitude box.
// Put the field (or other control) inside as a child and give it Layout.fillWidth: true.
ColumnLayout {
    Layout.fillWidth:   true
    spacing:            0

    property alias label:       _label.text
    property alias labelItem:   _label

    QGCLabel {
        id:                 _label
        Layout.fillWidth:   true
        font.pointSize:     ScreenTools.smallFontPointSize
        visible:            text !== ""
    }
}
