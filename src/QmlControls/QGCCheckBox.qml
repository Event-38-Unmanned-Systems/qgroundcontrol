import QtQuick                  2.3
import QtQuick.Controls         1.2
import QtQuick.Controls.Styles  1.4

import QGroundControl.Palette       1.0
import QGroundControl.ScreenTools   1.0

CheckBox {
    property color  textColor:          _qgcPal.text
    property bool   textBold:           false
    property real   textFontPointSize:  ScreenTools.defaultFontPointSize
    property bool   switchStyle:        true    ///< true: on/off switch, false: checkbox (used for bitmask options where several can be picked)

    property var    _qgcPal: QGCPalette { colorGroupEnabled: enabled }
    property bool   _noText: text === ""

    activeFocusOnPress: true

    style: CheckBoxStyle {
        spacing: _noText ? 0 : ScreenTools.defaultFontPixelWidth * 0.25

        label: Item {
            implicitWidth:  _noText ? 0 : text.implicitWidth + ScreenTools.defaultFontPixelWidth * 0.25
            implicitHeight: _noText ? 0 : Math.max(text.implicitHeight, ScreenTools.checkBoxIndicatorSize)
            baselineOffset: text.baselineOffset

            Text {
                id:                 text
                text:               control.text
                font.pointSize:     textFontPointSize
                font.bold:          control.textBold
                font.family:        ScreenTools.normalFontFamily
                color:              control.textColor
                anchors.centerIn:   parent
            }
        }

        // Same height as the original checkbox so layouts keep their heights. The switch is wider.
        indicator:  Item {
            implicitWidth:  control.switchStyle ? Math.round(ScreenTools.checkBoxIndicatorSize * 1.8) : ScreenTools.checkBoxIndicatorSize
            implicitHeight: ScreenTools.checkBoxIndicatorSize
            opacity:        control.enabled ? 1 : 0.4

            // Switch
            Rectangle {
                anchors.fill:   parent
                visible:        control.switchStyle
                radius:         height / 2
                color:          control.checked ? _qgcPal.controlHighlight : Qt.rgba(_qgcPal.text.r, _qgcPal.text.g, _qgcPal.text.b, 0.3)

                Rectangle {
                    width:                  parent.height - 4
                    height:                 width
                    radius:                 width / 2
                    x:                      control.checked ? parent.width - width - 2 : 2
                    anchors.verticalCenter: parent.verticalCenter
                    color:                  "white"
                    border.color:           Qt.rgba(0, 0, 0, 0.15)
                    border.width:           1

                    Behavior on x { NumberAnimation { duration: 120 } }
                }
            }

            // Checkbox
            Rectangle {
                anchors.fill:   parent
                visible:        !control.switchStyle
                radius:         Math.round(height / 5)
                color:          control.checkedState === Qt.Unchecked ? "transparent" : _qgcPal.controlHighlight
                border.color:   control.checkedState === Qt.Unchecked ? Qt.rgba(_qgcPal.text.r, _qgcPal.text.g, _qgcPal.text.b, 0.6) : _qgcPal.controlHighlight
                border.width:   1.5
                opacity:        control.checkedState === Qt.PartiallyChecked ? 0.5 : 1

                QGCColoredImage {
                    source:             "/qmlimages/checkbox-check.svg"
                    color:              "white"
                    visible:            control.checkedState !== Qt.Unchecked
                    mipmap:             true
                    fillMode:           Image.PreserveAspectFit
                    width:              parent.width * 0.7
                    height:             width
                    sourceSize.height:  height
                    anchors.centerIn:   parent
                }
            }
        }
    }
}
