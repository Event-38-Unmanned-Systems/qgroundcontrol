/****************************************************************************
 *
 * (c) 2009-2020 QGROUNDCONTROL PROJECT <http://www.qgroundcontrol.org>
 *
 * QGroundControl is licensed according to the terms in the file
 * COPYING.md in the root of the source code directory.
 *
 ****************************************************************************/

import QtQuick          2.3
import QtQuick.Controls 1.2
import QtQuick.Layouts  1.2

import QGroundControl               1.0
import QGroundControl.Controls      1.0
import QGroundControl.ScreenTools   1.0
import QGroundControl.Palette       1.0

ColumnLayout {
    spacing: 0

    function saveSettings() {
        subEditConfig.host = hostField.text
        subEditConfig.port = parseInt(portField.text)
    }

    SettingsRow {
        label: qsTr("Server Address")

        QGCTextField {
            id:                 hostField
            Layout.fillWidth:   true
            text:               subEditConfig.host
        }
    }

    SettingsRow {
        label: qsTr("Port")

        QGCTextField {
            id:                 portField
            Layout.fillWidth:   true
            text:               subEditConfig.port.toString()
            inputMethodHints:   Qt.ImhFormattedNumbersOnly
        }
    }
}
