/****************************************************************************
 *
 * (c) 2009-2020 QGROUNDCONTROL PROJECT <http://www.qgroundcontrol.org>
 *
 * QGroundControl is licensed according to the terms in the file
 * COPYING.md in the root of the source code directory.
 *
 ****************************************************************************/

import QtQuick          2.3
import QtQuick.Layouts  1.2

import QGroundControl.Controls      1.0
import QGroundControl.Palette       1.0
import QGroundControl.ScreenTools   1.0

/// One row on a settings page: the setting's name (and an optional help line) on the left, its control(s)
/// right-aligned in a fixed-width column so every row lines up. Controls go inside as children; give fields and
/// drop-downs Layout.fillWidth: true to fill the column. For a switch row, set toggle to the checkbox so clicking
/// the name toggles it too.
Item {
    id:             _root
    implicitWidth:  Math.max(labelText.implicitWidth, helpLabel.visible ? helpLabel.implicitWidth : 0) + controlWidth + (_spacing * 3)
    implicitHeight: Math.max(labelColumn.height, controlRow.implicitHeight) + (_verticalPadding * 2)

    Layout.fillWidth: true

    default property alias contentData: controlRow.data

    property string label
    property string helpText
    property real   controlWidth:   ScreenTools.defaultFontPixelWidth * 30
    property bool   showDivider:    true
    property var    toggle:         null    ///< Checkbox toggled by clicking the label

    property real _spacing:         ScreenTools.defaultFontPixelWidth
    property real _verticalPadding: ScreenTools.defaultFontPixelHeight * 0.25

    QGCPalette { id: qgcPal; colorGroupEnabled: enabled }

    Rectangle {
        anchors.left:   parent.left
        anchors.right:  parent.right
        anchors.top:    parent.top
        height:         1
        color:          Qt.rgba(qgcPal.text.r, qgcPal.text.g, qgcPal.text.b, 0.08)
        visible:        _root.showDivider
    }

    Column {
        id:                     labelColumn
        anchors.left:           parent.left
        anchors.leftMargin:     _spacing
        anchors.right:          controlRow.left
        anchors.rightMargin:    _spacing
        anchors.verticalCenter: parent.verticalCenter
        spacing:                2

        QGCLabel {
            id:         labelText
            width:      parent.width
            text:       _root.label
            wrapMode:   Text.WordWrap
        }

        QGCLabel {
            id:             helpLabel
            width:          parent.width
            text:           _root.helpText
            visible:        text !== ""
            wrapMode:       Text.WordWrap
            font.pointSize: ScreenTools.smallFontPointSize
            color:          Qt.rgba(qgcPal.text.r, qgcPal.text.g, qgcPal.text.b, 0.7)
        }
    }

    // Clicking the name of a switch row toggles the switch, as clicking a checkbox's own text does
    MouseArea {
        anchors.fill:   labelColumn
        enabled:        _root.toggle !== null && _root.toggle.enabled
        onClicked: {
            _root.toggle.checked = !_root.toggle.checked
            _root.toggle.clicked()
        }
    }

    // First child is right-most
    RowLayout {
        id:                     controlRow
        anchors.right:          parent.right
        anchors.rightMargin:    _spacing
        anchors.verticalCenter: parent.verticalCenter
        width:                  _root.controlWidth
        layoutDirection:        Qt.RightToLeft
        spacing:                _spacing
    }
}
