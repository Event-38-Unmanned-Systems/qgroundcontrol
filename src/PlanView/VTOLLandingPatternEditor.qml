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
import QGroundControl.ScreenTools   1.0
import QGroundControl.Vehicle       1.0
import QGroundControl.Controls      1.0
import QGroundControl.FactSystem    1.0
import QGroundControl.FactControls  1.0
import QGroundControl.Palette       1.0

// Editor for Fixed Wing Landing Pattern complex mission item
Rectangle {
    id:         _root
    height:     visible ? ((editorColumn.visible ? editorColumn.height : editorColumnNeedLandingPoint.height) + (_margin * 2)) : 0
    width:      availableWidth
    color:      qgcPal.windowShadeDark
    radius:     _radius

    // The following properties must be available up the hierarchy chain
    //property real   availableWidth    ///< Width for control
    //property var    missionItem       ///< Mission Item for editor

    property var    _masterControler:           masterController
    property var    _missionController:         _masterControler.missionController
    property var    _missionVehicle:            _masterControler.controllerVehicle
    property real   _margin:                    ScreenTools.defaultFontPixelWidth / 2
    property real   _spacer:                    ScreenTools.defaultFontPixelWidth / 2
    property string _setToVehicleHeadingStr:    qsTr("Set to vehicle heading")
    property string _setToVehicleLocationStr:   qsTr("Set to vehicle location")
    property bool   _showCameraSection:         !_missionVehicle.apmFirmware
    property int    _altitudeMode:              missionItem.altitudesAreRelative

    Column {
        id:                 editorColumn
        anchors.margins:    _margin
        anchors.left:       parent.left
        anchors.right:      parent.right
        spacing:            _margin
        visible:            !editorColumnNeedLandingPoint.visible

        Component { id: altModeDialogComponent; AltModeDialog { } }

    SectionHeader {
        anchors.left:   parent.left
        anchors.right:  parent.right
        id: terrainApproachSection
        text:           qsTr("Return Altitude frame")
    }
        Item { width: 1; height: _spacer }

Column {
    anchors.left:    parent.left
    anchors.right:   parent.right
    spacing:         _margin
    visible:         terrainApproachSection.checked
        MouseArea {
            width:  availableWidth
            height: childrenRect.height
            onClicked: {
                var removeModes = []
                var updateFunction = function(altMode){ missionItem.landingAltitudeMode = altMode }
                removeModes.push(QGroundControl.AltitudeModeCalcAboveTerrain)   // The landing pattern only supports relative and terrain frame
                if (!_missionVehicle.supportsTerrainFrame) {
                    removeModes.push(QGroundControl.AltitudeModeTerrainFrame)
                }
                mainWindow.showPopupDialogFromComponent(altModeDialogComponent, { rgRemoveModes: removeModes, updateAltModeFn: updateFunction })
            }

            RowLayout {
                spacing: ScreenTools.defaultFontPixelWidth
                QGCLabel {
                    id:     altModeLabel
                    text:   QGroundControl.altitudeModeShortDescription(missionItem.landingAltitudeMode)
                }
                QGCColoredImage {
                    height:     ScreenTools.defaultFontPixelHeight / 2
                    width:      height
                    source:     "/res/DropArrow.svg"
                    color:      altModeLabel.color
                }
            }
        }

            StackedField {
                anchors.left:    parent.left
                anchors.right:   parent.right
                visible:         missionItem.landingAltitudeMode === QGroundControl.AltitudeModeTerrainFrame
                label:           qsTr("Return Altitude")
                AltitudeFactTextField {
                    Layout.fillWidth:   true
                    fact:               missionItem.terrainApproach
                    altitudeMode:       missionItem.landingAltitudeMode
                }
            }
}

        SectionHeader {
            id:             finalApproachSection
            anchors.left:   parent.left
            anchors.right:  parent.right
            text:           qsTr("Final approach")
        }

        Column {
            anchors.left:       parent.left
            anchors.right:      parent.right
            spacing:            _margin
            visible:            finalApproachSection.checked

            Item { width: 1; height: _spacer }

            ColumnLayout {
                anchors.left:    parent.left
                anchors.right:   parent.right
                spacing:         _margin

                StackedField {
                    label: qsTr("Altitude")
                    AltitudeFactTextField {
                        Layout.fillWidth:   true
                        fact:               missionItem.finalApproachAltitude
                        altitudeMode:       _altitudeMode
                    }
                }

                StackedField {
                    label:      qsTr("Radius")
                    visible:    false
                    FactTextField {
                        Layout.fillWidth:   true
                        fact:               missionItem.loiterRadius
                    }
                }
            }

            Item { width: 1; height: _spacer }
            FactCheckBox {
                text:       qsTr("Use loiter to altitude")
                fact:       missionItem.useLoiterToAlt
            }

            Item { width: 1; height: _spacer }
            FactCheckBox {
                text:       qsTr("Loiter clockwise")
                fact:       missionItem.loiterClockwise
                visible:    missionItem.useLoiterToAlt.rawValue
            }

            QGCButton {
                text:       _setToVehicleHeadingStr
                visible:    globals.activeVehicle
                onClicked:  missionItem.landingHeading.rawValue = globals.activeVehicle.heading.rawValue
            }
        }

        SectionHeader {
            id:             transitionPointSection
            anchors.left:   parent.left
            anchors.right:  parent.right
            text:           qsTr("DeTransition point")
        }
        Column {
            anchors.left:       parent.left
            anchors.right:      parent.right
            spacing:            _margin
            visible:            transitionPointSection.checked

            Item { width: 1; height: _spacer }

            ColumnLayout {
                anchors.left:    parent.left
                anchors.right:   parent.right
                spacing:         _margin

                StackedField {
                    label: qsTr("Altitude")
                    AltitudeFactTextField {
                        Layout.fillWidth:   true
                        fact:               missionItem.transitionAlt
                        altitudeMode:       _altitudeMode
                    }
                }

                StackedField {
                    label:      qsTr("Distance")
                    visible:    false
                    FactTextField {
                        Layout.fillWidth:   true
                        fact:               missionItem.transitionDistance
                    }
                }
            }
        }

        SectionHeader {
            id:             landingPointSection
            anchors.left:   parent.left
            anchors.right:  parent.right
            text:           qsTr("Landing point")
        }


        Column {
            anchors.left:       parent.left
            anchors.right:      parent.right
            spacing:            _margin
            visible:            landingPointSection.checked

            Item { width: 1; height: _spacer }

            ColumnLayout {
                anchors.left:    parent.left
                anchors.right:   parent.right
                spacing:         _margin

                StackedField {
                    label:      qsTr("Heading")
                    visible:    false
                    FactTextField {
                        Layout.fillWidth:   true
                        fact:               missionItem.landingHeading
                    }
                }

                StackedField {
                    label: qsTr("Altitude")
                    AltitudeFactTextField {
                        Layout.fillWidth:   true
                        fact:               missionItem.landingAltitude
                        altitudeMode:       _altitudeMode
                    }
                }

                StackedField {
                    label: qsTr("Landing Dist")
                    FactTextField {
                        fact:               missionItem.landingDistance
                        Layout.fillWidth:   true
                    }
                }

                QGCButton {
                    text:               _setToVehicleLocationStr
                    visible:            globals.activeVehicle
                    onClicked:          missionItem.landingCoordinate = globals.activeVehicle.coordinate
                }
            }
        }

        Item { width: 1; height: _spacer }

        QGCCheckBox {
            anchors.right:  parent.right
            text:           qsTr("Altitudes relative to launch")
            checked:        true
            visible:        false
            onClicked:      missionItem.altitudesAreRelative = checked
        }

        SectionHeader {
            id:             cameraSection
            anchors.left:   parent.left
            anchors.right:  parent.right
            text:           qsTr("Camera")
            visible:        _showCameraSection
        }

        Column {
            anchors.left:       parent.left
            anchors.right:      parent.right
            spacing:            _margin
            visible:            _showCameraSection && cameraSection.checked

            Item { width: 1; height: _spacer }

            FactCheckBox {
                text:       _stopTakingPhotos.shortDescription
                fact:       _stopTakingPhotos

                property Fact _stopTakingPhotos: missionItem.stopTakingPhotos
            }

            FactCheckBox {
                text:       _stopTakingVideo.shortDescription
                fact:       _stopTakingVideo

                property Fact _stopTakingVideo: missionItem.stopTakingVideo
            }
        }

        Column {
            anchors.left:       parent.left
            anchors.right:      parent.right
            spacing:            0

            QGCLabel {
                anchors.left:           parent.left
                anchors.right:          parent.right
                wrapMode:               Text.WordWrap
                color:                  qgcPal.warningText
                font.pointSize:         ScreenTools.smallFontPointSize
                text:                   qsTr("* Actual flight path will vary.")
            }

            QGCLabel {
                anchors.left:           parent.left
                anchors.right:          parent.right
                wrapMode:               Text.WordWrap
                color:                  qgcPal.warningText
                font.pointSize:         ScreenTools.smallFontPointSize
                text:                   qsTr("* Avoid tailwind on approach to land.")
            }
        }
    }

    Column {
        id:                 editorColumnNeedLandingPoint
        anchors.margins:    _margin
        anchors.top:        parent.top
        anchors.left:       parent.left
        anchors.right:      parent.right
        visible:            !missionItem.landingCoordSet || missionItem.wizardMode
        spacing:            ScreenTools.defaultFontPixelHeight

        Column {
            id:             landingCoordColumn
            anchors.left:   parent.left
            anchors.right:  parent.right
            spacing:        ScreenTools.defaultFontPixelHeight
            visible:        !missionItem.landingCoordSet

            QGCLabel {
                anchors.left:           parent.left
                anchors.right:          parent.right
                wrapMode:               Text.WordWrap
                horizontalAlignment:    Text.AlignHCenter
                text:                   qsTr("Click in map to set landing point.")
            }

            QGCLabel {
                anchors.left:           parent.left
                anchors.right:          parent.right
                horizontalAlignment:    Text.AlignHCenter
                text:                   qsTr("- or -")
                visible:                globals.activeVehicle
            }

            QGCButton {
                anchors.horizontalCenter:   parent.horizontalCenter
                text:                       _setToVehicleLocationStr
                visible:                    globals.activeVehicle

                onClicked: {
                    missionItem.landingCoordinate = globals.activeVehicle.coordinate
                    missionItem.landingHeading.rawValue = globals.activeVehicle.heading.rawValue
                    missionItem.setLandingHeadingToTakeoffHeading()
                }
            }
        }

        ColumnLayout {
            anchors.left:   parent.left
            anchors.right:  parent.right
            spacing:        ScreenTools.defaultFontPixelHeight
            visible:        !landingCoordColumn.visible

            QGCLabel {
                Layout.fillWidth:   true
                wrapMode:           Text.WordWrap
                text:               qsTr("Drag the loiter point to adjust landing direction for wind and obstacles as well as distance to land point.")
            }

            QGCButton {
                text:               qsTr("Done")
                Layout.fillWidth:   true
                onClicked: {
                    missionItem.wizardMode = false
                    missionItem.landingDragAngleOnly = false
                }
            }
        }
    }
}
