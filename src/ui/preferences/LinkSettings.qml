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
import QtQuick.Dialogs  1.2
import QtQuick.Layouts  1.2

import QGroundControl               1.0
import QGroundControl.Controls      1.0
import QGroundControl.ScreenTools   1.0
import QGroundControl.Palette       1.0

Rectangle {
    id:                 _linkRoot
    color:              qgcPal.window
    anchors.fill:       parent
    anchors.margins:    ScreenTools.defaultFontPixelWidth

    property var _currentSelection:     null
    property int _firstColumnWidth:     ScreenTools.defaultFontPixelWidth * 12
    property int _secondColumnWidth:    ScreenTools.defaultFontPixelWidth * 30
    property int _rowSpacing:           ScreenTools.defaultFontPixelHeight / 2
    property int _colSpacing:           ScreenTools.defaultFontPixelWidth / 2

    QGCPalette {
        id:                 qgcPal
        colorGroupEnabled:  enabled
    }

    // Second line of a link row: type plus where it connects (port/baud, or address:port)
    function linkDetails(cfg) {
        var parts = [ QGroundControl.linkManager.linkTypeStrings[cfg.linkType] ]
        if (cfg.portDisplayName !== undefined) {
            // Serial
            parts.push(cfg.portDisplayName !== "" ? cfg.portDisplayName : cfg.portName)
            parts.push(qsTr("%1 baud").arg(cfg.baud))
        } else if (cfg.localPort !== undefined) {
            // UDP
            parts.push(qsTr("Port %1").arg(cfg.localPort))
            if (cfg.hostList.length === 1) {
                parts.push(cfg.hostList[0])
            } else if (cfg.hostList.length > 1) {
                parts.push(qsTr("%1 +%2 more").arg(cfg.hostList[0]).arg(cfg.hostList.length - 1))
            }
        } else if (cfg.host !== undefined && cfg.port !== undefined) {
            // TCP
            parts.push(cfg.host + ":" + cfg.port)
        } else if (cfg.devName !== undefined && cfg.devName !== "") {
            // Bluetooth
            parts.push(cfg.devName)
        } else if (cfg.fileName !== undefined && cfg.fileName !== "") {
            // Log replay
            parts.push(cfg.fileName)
        }
        return parts.filter(function(p) { return p !== undefined && p !== "" }).join(" · ")
    }

    function openCommSettings(originalLinkConfig) {
        settingsLoader.originalLinkConfig = originalLinkConfig
        if (originalLinkConfig) {
            // Editing existing link config
            settingsLoader.editingConfig = QGroundControl.linkManager.startConfigurationEditing(originalLinkConfig)
        } else {
            // Create new link configuration
            settingsLoader.editingConfig = QGroundControl.linkManager.createConfiguration(ScreenTools.isSerialAvailable ? LinkConfiguration.TypeSerial : LinkConfiguration.TypeUdp, "")
        }
        settingsLoader.sourceComponent = commSettings
    }

    Component.onDestruction: {
        if (settingsLoader.sourceComponent) {
            settingsLoader.sourceComponent = null
            QGroundControl.linkManager.cancelConfigurationEditing(settingsLoader.editingConfig)
        }
    }

    QGCFlickable {
        clip:               true
        anchors.top:        parent.top
        width:              parent.width
        height:             parent.height - buttonRow.height
        contentHeight:      settingsColumn.height
        contentWidth:       _linkRoot.width
        flickableDirection: Flickable.VerticalFlick

        Column {
            id:                 settingsColumn
            width:              _linkRoot.width
            spacing:            ScreenTools.defaultFontPixelHeight * 0.25

            property real _sectionWidth: Math.min(_linkRoot.width - (ScreenTools.defaultFontPixelWidth * 2), ScreenTools.defaultFontPixelWidth * 90)

            Item { width: 1; height: ScreenTools.defaultFontPixelHeight * 0.5 }

            Column {
                width:                      settingsColumn._sectionWidth
                spacing:                    ScreenTools.defaultFontPixelHeight * 0.25
                anchors.horizontalCenter:   parent.horizontalCenter
                QGCLabel {
                    text:       qsTr("Links")
                    font.bold:  true
                }
                Rectangle { width: parent.width; height: 1; color: qgcPal.text }
            }

            Rectangle {
                width:                      settingsColumn._sectionWidth
                height:                     linkList.height
                color:                      qgcPal.windowShade
                radius:                     ScreenTools.defaultFontPixelWidth / 2
                anchors.horizontalCenter:   parent.horizontalCenter

                Column {
                    id:                 linkList
                    anchors.leftMargin:     ScreenTools.defaultFontPixelWidth
                    anchors.rightMargin:    ScreenTools.defaultFontPixelWidth
                    anchors.top:        parent.top
                    anchors.left:       parent.left
                    anchors.right:      parent.right

                    Repeater {
                        model: QGroundControl.linkManager.linkConfigurations

                        delegate: Item {
                            width:      linkList.width
                            height:     linkRow.height + (ScreenTools.defaultFontPixelHeight * 0.8)
                            visible:    !object.dynamic

                            property bool _selected: _currentSelection === object

                            // Divider between rows
                            Rectangle {
                                anchors.top:    parent.top
                                width:          parent.width
                                height:         1
                                color:          Qt.rgba(qgcPal.text.r, qgcPal.text.g, qgcPal.text.b, 0.08)
                                visible:        index > 0
                            }

                            // Selected row: steel tint with a bar on the left
                            Rectangle {
                                anchors.fill:           parent
                                anchors.leftMargin:     -ScreenTools.defaultFontPixelWidth
                                anchors.rightMargin:    -ScreenTools.defaultFontPixelWidth
                                color:                  Qt.rgba(qgcPal.controlHighlight.r, qgcPal.controlHighlight.g, qgcPal.controlHighlight.b, 0.18)
                                visible:                _selected

                                Rectangle {
                                    width:  ScreenTools.defaultFontPixelWidth / 2
                                    height: parent.height
                                    color:  qgcPal.controlHighlight
                                }
                            }

                            RowLayout {
                                id:                     linkRow
                                anchors.left:           parent.left
                                anchors.right:          parent.right
                                anchors.verticalCenter: parent.verticalCenter
                                spacing:                ScreenTools.defaultFontPixelWidth

                                ColumnLayout {
                                    Layout.fillWidth: true
                                    spacing:          0

                                    QGCLabel {
                                        Layout.fillWidth: true
                                        text:   object.name
                                        elide:  Text.ElideRight
                                    }
                                    QGCLabel {
                                        Layout.fillWidth: true
                                        text:           _linkRoot.linkDetails(object)
                                        font.pointSize: ScreenTools.smallFontPointSize
                                        opacity:        0.65
                                        elide:          Text.ElideRight
                                    }
                                }

                                Rectangle {
                                    visible:        object.autoConnect
                                    width:          autoLabel.width + ScreenTools.defaultFontPixelWidth * 1.5
                                    height:         autoLabel.height + ScreenTools.defaultFontPixelHeight * 0.2
                                    radius:         height / 2
                                    color:          Qt.rgba(qgcPal.text.r, qgcPal.text.g, qgcPal.text.b, 0.12)
                                    QGCLabel {
                                        id:                 autoLabel
                                        anchors.centerIn:   parent
                                        text:               qsTr("Auto connect")
                                        font.pointSize:     ScreenTools.smallFontPointSize
                                    }
                                }

                                Rectangle {
                                    visible:        object.link ? true : false
                                    width:          connectedLabel.width + ScreenTools.defaultFontPixelWidth * 1.5
                                    height:         connectedLabel.height + ScreenTools.defaultFontPixelHeight * 0.2
                                    radius:         height / 2
                                    color:          "#2e7d4f"
                                    QGCLabel {
                                        id:                 connectedLabel
                                        anchors.centerIn:   parent
                                        text:               qsTr("Connected")
                                        color:              "white"
                                        font.pointSize:     ScreenTools.smallFontPointSize
                                    }
                                }
                            }

                            MouseArea {
                                anchors.fill:   parent
                                onClicked:      _currentSelection = object
                            }
                        }
                    }
                }
            }
        }
    }

    Row {
        id:                 buttonRow
        spacing:            ScreenTools.defaultFontPixelWidth
        anchors.bottom:     parent.bottom
        anchors.margins:    ScreenTools.defaultFontPixelWidth
        anchors.horizontalCenter: parent.horizontalCenter
        QGCButton {
            width:      ScreenTools.defaultFontPixelWidth * 10
            text:       qsTr("Delete")
            enabled:    _currentSelection && !_currentSelection.dynamic
            onClicked:  deleteDialog.visible = true

            MessageDialog {
                id:         deleteDialog
                visible:    false
                icon:       StandardIcon.Warning
                standardButtons: StandardButton.Yes | StandardButton.No
                title:      qsTr("Remove Link Configuration")
                text:       _currentSelection ? qsTr("Remove %1. Is this really what you want?").arg(_currentSelection.name) : ""

                onYes: {
                    QGroundControl.linkManager.removeConfiguration(_currentSelection)
                    _currentSelection = null
                    deleteDialog.visible = false
                }
                onNo: deleteDialog.visible = false
            }
        }
        QGCButton {
            text:       qsTr("Edit")
            enabled:    _currentSelection && !_currentSelection.link
            onClicked:  _linkRoot.openCommSettings(_currentSelection)
        }
        QGCButton {
            text:       qsTr("Add")
            onClicked:  _linkRoot.openCommSettings(null)
        }
        QGCButton {
            text:       qsTr("Connect")
            enabled:    _currentSelection && !_currentSelection.link
            onClicked:  QGroundControl.linkManager.createConnectedLink(_currentSelection)
        }
        QGCButton {
            text:       qsTr("Disconnect")
            enabled:    _currentSelection && _currentSelection.link
            onClicked:  _currentSelection.link.disconnect()
        }
        QGCButton {
            text:       qsTr("MockLink Options")
            visible:    _currentSelection && _currentSelection.link && _currentSelection.link.isMockLink
            onClicked:  mainWindow.showPopupDialogFromSource("qrc:/unittest/MockLinkOptionsDlg.qml", { link: _currentSelection.link })
        }
    }

    Loader {
        id:             settingsLoader
        anchors.fill:   parent
        visible:        sourceComponent ? true : false

        property var originalLinkConfig:    null
        property var editingConfig:      null
    }

    //---------------------------------------------
    // Comm Settings
    Component {
        id: commSettings
        Rectangle {
            id:             settingsRect
            color:          qgcPal.window
            anchors.fill:   parent
            property real   _panelWidth:    width * 0.8

            QGCFlickable {
                id:                 settingsFlick
                clip:               true
                anchors.fill:       parent
                anchors.margins:    ScreenTools.defaultFontPixelWidth
                contentHeight:      mainLayout.height
                contentWidth:       width
                flickableDirection: Flickable.VerticalFlick

                ColumnLayout {
                    id:                         mainLayout
                    width:                      Math.min(settingsFlick.width, ScreenTools.defaultFontPixelWidth * 90)
                    anchors.horizontalCenter:   parent.horizontalCenter
                    spacing:                    ScreenTools.defaultFontPixelHeight * 0.25

                    QGCLabel {
                        text:       originalLinkConfig ? qsTr("Edit Link Configuration Settings") : qsTr("Create New Link Configuration")
                        font.bold:  true
                    }
                    Rectangle { Layout.fillWidth: true; height: 1; color: qgcPal.text }

                    Rectangle {
                        Layout.fillWidth:   true
                        height:             linkFields.height + (ScreenTools.defaultFontPixelWidth * 2)
                        color:              qgcPal.windowShade
                        radius:             ScreenTools.defaultFontPixelWidth / 2

                        ColumnLayout {
                            id:                 linkFields
                            anchors.margins:    ScreenTools.defaultFontPixelWidth
                            anchors.top:        parent.top
                            anchors.left:       parent.left
                            anchors.right:      parent.right
                            spacing:            0

                            SettingsRow {
                                label:          qsTr("Name")
                                showDivider:    false

                                QGCTextField {
                                    id:                     nameField
                                    Layout.fillWidth:       true
                                    text:                   editingConfig.name
                                    placeholderText:        qsTr("Enter name")
                                }
                            }

                            SettingsRow {
                                label:  qsTr("Automatically Connect on Start")
                                toggle: autoConnectCheck

                                QGCCheckBox {
                                    id:                 autoConnectCheck
                                    checked:            editingConfig.autoConnect
                                    onCheckedChanged:   editingConfig.autoConnect = checked
                                }
                            }

                            SettingsRow {
                                label:  qsTr("High Latency")
                                toggle: highLatencyCheck

                                QGCCheckBox {
                                    id:                 highLatencyCheck
                                    checked:            editingConfig.highLatency
                                    onCheckedChanged:   editingConfig.highLatency = checked
                                }
                            }

                            SettingsRow {
                                label: qsTr("Type")

                                QGCComboBox {
                                    Layout.fillWidth:       true
                                    enabled:                originalLinkConfig == null
                                    model:                  QGroundControl.linkManager.linkTypeStrings
                                    currentIndex:           editingConfig.linkType

                                    onActivated: {
                                        if (index !== editingConfig.linkType) {
                                            // Save current name
                                            var name = nameField.text
                                            // Create new link configuration
                                            editingConfig = QGroundControl.linkManager.createConfiguration(index, name)
                                        }
                                    }
                                }
                            }

                            // Settings for the link type (Serial, UDP, TCP, ...) as more rows in this panel
                            Loader {
                                id:                 linksettingsLoader
                                Layout.fillWidth:   true
                                source:             subEditConfig.settingsURL

                                property var subEditConfig: editingConfig
                            }
                        }
                    }

                    RowLayout {
                        Layout.alignment:   Qt.AlignHCenter
                        Layout.topMargin:   ScreenTools.defaultFontPixelHeight * 0.5
                        spacing:            _colSpacing

                        QGCButton {
                            width:      ScreenTools.defaultFontPixelWidth * 10
                            text:       qsTr("OK")
                            enabled:    nameField.text !== ""

                            onClicked: {
                                // Save editing
                                linksettingsLoader.item.saveSettings()
                                editingConfig.name = nameField.text
                                settingsLoader.sourceComponent = null
                                if (originalLinkConfig) {
                                    QGroundControl.linkManager.endConfigurationEditing(originalLinkConfig, editingConfig)
                                } else {
                                    // If it was edited, it's no longer "dynamic"
                                    editingConfig.dynamic = false
                                    QGroundControl.linkManager.endCreateConfiguration(editingConfig)
                                }
                            }
                        }

                        QGCButton {
                            width:      ScreenTools.defaultFontPixelWidth * 10
                            text:       qsTr("Cancel")
                            onClicked: {
                                settingsLoader.sourceComponent = null
                                QGroundControl.linkManager.cancelConfigurationEditing(settingsLoader.editingConfig)
                            }
                        }
                    }
                }
            }
        }
    }
}
