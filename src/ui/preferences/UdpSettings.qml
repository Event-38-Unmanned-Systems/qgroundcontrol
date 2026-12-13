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
        // No need
    }

    SettingsRow {
        label:      qsTr("Port")
        helpText:   qsTr("Note: For best perfomance, please disable AutoConnect to UDP devices on the General page.")

        QGCTextField {
            id:                 portField
            Layout.fillWidth:   true
            text:               subEditConfig.localPort.toString()
            focus:              true
            inputMethodHints:   Qt.ImhFormattedNumbersOnly
            onTextChanged:      subEditConfig.localPort = parseInt(portField.text)
        }
    }

    // Server addresses (optional): one row per address with a Remove button
    Repeater {
        model: subEditConfig.hostList

        delegate: SettingsRow {
            label: modelData

            QGCButton {
                text:       qsTr("Remove")
                onClicked:  subEditConfig.removeHost(modelData)
            }
        }
    }

    SettingsRow {
        label:      qsTr("Server Addresses (optional)")

        // First child is right-most
        QGCButton {
            text:       qsTr("Add Server")
            enabled:    hostField.text !== ""
            onClicked: {
                subEditConfig.addHost(hostField.text)
                hostField.text = ""
            }
        }
        QGCTextField {
            id:                 hostField
            Layout.fillWidth:   true
            placeholderText:    qsTr("Example: 127.0.0.1:14550")
        }
    }
}
