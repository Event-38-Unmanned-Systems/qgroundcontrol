/****************************************************************************
 *
 * (c) 2009-2019 QGROUNDCONTROL PROJECT <http://www.qgroundcontrol.org>
 *
 * QGroundControl is licensed according to the terms in the file
 * COPYING.md in the root of the source code directory.
 *
 * @file
 *   @author Gus Grubba <gus@auterion.com>
 */

import QtQuick                      2.11
import QtQuick.Controls             2.4
import QtQuick.Layouts              1.11

import QGroundControl.Controls      1.0
import QGroundControl.Palette       1.0
import QGroundControl.ScreenTools   1.0

ComboBox {
    id:         control
    padding:    ScreenTools.comboBoxPadding

    property string labelText:  qsTr("Options")

    signal itemClicked(int index)

    property var    _controlQGCPal: QGCPalette { colorGroupEnabled: enabled }
    property bool   _flashChecked
    property string _flashText
    property bool   _showFlash:     false
    property color  _borderColor:   Qt.rgba(_controlQGCPal.text.r, _controlQGCPal.text.g, _controlQGCPal.text.b, 0.35)

    // Styled to match QGCComboBox
    indicator: QGCColoredImage {
        x:                      control.width - width - control.padding
        anchors.verticalCenter: parent.verticalCenter
        height:                 ScreenTools.defaultFontPixelWidth
        width:                  height
        source:                 "/qmlimages/arrow-down.png"
        color:                  Qt.rgba(_controlQGCPal.text.r, _controlQGCPal.text.g, _controlQGCPal.text.b, 0.7)
        rotation:               control.popup.visible ? 180 : 0
    }

    background: Rectangle {
        implicitWidth:                  ScreenTools.implicitComboBoxWidth
        implicitHeight:                 ScreenTools.implicitComboBoxHeight
        radius:                         ScreenTools.defaultFontPixelWidth
        color:                          _controlQGCPal.window
        border.width:                   enabled ? 1 : 0
        border.color:                   control.popup.visible || control.activeFocus ? _controlQGCPal.controlHighlight : _borderColor
    }

    popup: Popup {
        y:              control.height + 2
        width:          control.width
        implicitHeight: contentItem.implicitHeight
        padding:        1

        contentItem: ListView {
            clip:                   true
            implicitHeight:         contentHeight
            model:                  control.popup.visible ? control.delegateModel : null
            currentIndex:           control.highlightedIndex
            highlightMoveDuration:  0

            ScrollIndicator.vertical: ScrollIndicator { }
        }

        background: Rectangle {
            radius:         ScreenTools.defaultFontPixelWidth
            color:          _controlQGCPal.window
            border.color:   _borderColor
        }
    }

    /*! Adding the Combobox list item to the theme.  */

    delegate: ItemDelegate {
        implicitHeight: modelData.visible ?
                            (Math.max(background ? background.implicitHeight : 0, Math.max(contentItem.implicitHeight, indicator ? indicator.implicitHeight : 0) + topPadding + bottomPadding)) :
                            0
        width:      control.width
        checkable:  true
        enabled:    modelData.enabled
        text:       modelData.text

        property var _checkedValue:     1
        property var _uncheckedValue:   0
        property var _itemQGCPal:       QGCPalette { colorGroupEnabled: enabled }
        property var _control:          control

        Binding on checked { value: modelData.fact ?
                                         (modelData.fact.typeIsBool ? (modelData.fact.value === false ? Qt.Unchecked : Qt.Checked) : (modelData.fact.value === 0 ? Qt.Unchecked : Qt.Checked)) :
                                         modelData.checked }

        contentItem: RowLayout {
            spacing: ScreenTools.defaultFontPixelWidth

            // Tick box drawn like QGCCheckBox's checkbox style
            Rectangle {
                height:         ScreenTools.defaultFontPixelHeight
                width:          height
                radius:         Math.round(height / 5)
                border.color:   checked ? _itemQGCPal.controlHighlight : Qt.rgba(_itemQGCPal.text.r, _itemQGCPal.text.g, _itemQGCPal.text.b, 0.6)
                border.width:   1.5
                color:          checked ? _itemQGCPal.controlHighlight : "transparent"

                QGCColoredImage {
                    anchors.centerIn:   parent
                    width:              parent.width * 0.7
                    height:             width
                    source:             "/qmlimages/checkbox-check.svg"
                    color:              "white"
                    mipmap:             true
                    fillMode:           Image.PreserveAspectFit
                    sourceSize.height:  height
                    visible:            checked
                }
            }

            Text {
                text:   modelData.text
                color:  _itemQGCPal.text
            }

        }

        background: Rectangle {
            color: highlighted ? Qt.rgba(_itemQGCPal.text.r, _itemQGCPal.text.g, _itemQGCPal.text.b, 0.08) : "transparent"
        }

        onClicked: {
            if (modelData.fact) {
                modelData.fact.value = (checked ? _checkedValue : _uncheckedValue)
            } else {
                itemClicked(index)
            }
            _control._flashChecked = checked
            _control._flashText = text
            _control._showFlash = true
            _control.popup.close()
        }
    }

    /*! This defines the label of the button.  */
    contentItem: Item {
        implicitWidth:                  _showFlash ? flash.implicitWidth : text.implicitWidth
        implicitHeight:                 _showFlash ? flash.implicitHeight : text.implicitHeight

        QGCLabel {
            id:                         text
            anchors.verticalCenter:     parent.verticalCenter
            text:                       labelText
            color:                      _controlQGCPal.text
            visible:                    !_showFlash
        }

        RowLayout {
            id:                     flash
            anchors.verticalCenter: parent.verticalCenter
            spacing:                ScreenTools.defaultFontPixelWidth
            visible:                _showFlash

            onVisibleChanged: {
                if (visible) {
                    flashTimer.restart()
                }
            }

            Timer {
                id:             flashTimer
                interval:       1500
                repeat:         false
                running:        false
                onTriggered:    _showFlash = false
            }

            Rectangle {
                height:         ScreenTools.defaultFontPixelHeight
                width:          height
                radius:         Math.round(height / 5)
                border.color:   _flashChecked ? _controlQGCPal.controlHighlight : Qt.rgba(_controlQGCPal.text.r, _controlQGCPal.text.g, _controlQGCPal.text.b, 0.6)
                border.width:   1.5
                color:          _flashChecked ? _controlQGCPal.controlHighlight : "transparent"

                QGCColoredImage {
                    anchors.centerIn:   parent
                    width:              parent.width * 0.7
                    height:             width
                    source:             "/qmlimages/checkbox-check.svg"
                    color:              "white"
                    mipmap:             true
                    fillMode:           Image.PreserveAspectFit
                    sourceSize.height:  height
                    visible:            _flashChecked
                }
            }

            Text {
                text:   _flashText
                color:  _controlQGCPal.text
            }

        }
    }
}
