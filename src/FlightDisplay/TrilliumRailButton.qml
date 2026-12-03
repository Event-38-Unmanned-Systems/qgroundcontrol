/****************************************************************************
 *
 * (c) 2009-2020 QGROUNDCONTROL PROJECT <http://www.qgroundcontrol.org>
 *
 * QGroundControl is licensed according to the terms in the file
 * COPYING.md in the root of the source code directory.
 *
 ****************************************************************************/

import QtQuick          2.12
import QtQuick.Layouts  1.12

import QGroundControl.Controls      1.0
import QGroundControl.ScreenTools   1.0

/// A button in TrilliumCameraRail: label (+ optional sub label and icon), selected state, click and hold.
Rectangle {
    id:                     _root
    Layout.preferredWidth:  buttonWidth
    Layout.preferredHeight: buttonHeight
    radius:                 style.radius
    color:                  checked ? style.selected : style.button
    border.width:           checked ? 0 : style.buttonBorderWidth
    border.color:           style.buttonBorder

    property var    style                   ///< TrilliumStyle
    property real   buttonWidth
    property real   buttonHeight
    property bool   checked:    false
    property string text:       ""
    property string subText:    ""
    property alias  icon:       _iconHolder.data
    property color  contentColor: checked ? style.selectedText : style.buttonText

    signal clicked()
    signal held(bool down)  ///< pressed (true) / released or cancelled (false)

    Column {
        anchors.centerIn:   parent
        spacing:            Math.round(buttonHeight * 0.04)

        Item {
            id:                         _iconHolder
            width:                      Math.round(buttonHeight * 0.36)
            height:                     width
            anchors.horizontalCenter:   parent.horizontalCenter
            visible:                    children.length > 0
        }
        // Text sizes follow the button size (it shrinks when the column must fit a short screen), and shrink further
        // if a label is wider than the button.
        QGCLabel {
            anchors.horizontalCenter:   parent.horizontalCenter
            width:                      Math.round(buttonWidth * 0.9)
            horizontalAlignment:        Text.AlignHCenter
            fontSizeMode:               Text.HorizontalFit
            minimumPointSize:           ScreenTools.defaultFontPointSize * 0.7
            text:                       _root.text
            color:                      _root.contentColor
            font.pointSize:             _root.subText !== "" || _root.text.length <= 1
                                            ? style.fontPoints(1.5, buttonHeight * 0.46)
                                            : style.fontPoints(1.1, buttonHeight * 0.34)
            font.bold:                  _root.subText !== "" || _root.text.length > 1
            visible:                    text !== ""
        }
        QGCLabel {
            anchors.horizontalCenter:   parent.horizontalCenter
            width:                      Math.round(buttonWidth * 0.9)
            horizontalAlignment:        Text.AlignHCenter
            fontSizeMode:               Text.HorizontalFit
            minimumPointSize:           ScreenTools.defaultFontPointSize * 0.7
            text:                       _root.subText
            color:                      _root.contentColor
            font.pointSize:             style.fontPoints(0.9, buttonHeight * 0.3)
            visible:                    text !== ""
        }
    }

    MouseArea {
        anchors.fill:       parent
        onClicked:          _root.clicked()
        onPressed:          _root.held(true)
        onReleased:         _root.held(false)
        onCanceled:         _root.held(false)
    }
}
