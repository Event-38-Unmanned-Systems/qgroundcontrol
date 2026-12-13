import QtQuick          2.3
import QtQuick.Controls 1.2
import QtQuick.Layouts  1.2

import QGroundControl                   1.0
import QGroundControl.ScreenTools       1.0
import QGroundControl.Controls          1.0
import QGroundControl.FactControls      1.0
import QGroundControl.Palette           1.0

// Camera calculator "Grid" section for mission item editors
Column {
    spacing: _margin

    property var    cameraCalc
    property bool   vehicleFlightIsFrontal:         true
    property string distanceToSurfaceLabel
    property string frontalDistanceLabel
    property string sideDistanceLabel

    property real   _margin:            ScreenTools.defaultFontPixelWidth / 2
    property real   _fieldWidth:        ScreenTools.defaultFontPixelWidth * 10.5
    property var    _cameraList:        [ ]
    property var    _vehicle:           QGroundControl.multiVehicleManager.activeVehicle ? QGroundControl.multiVehicleManager.activeVehicle : QGroundControl.multiVehicleManager.offlineEditingVehicle
    property var    _vehicleCameraList: _vehicle ? _vehicle.staticCameraList : []
    property bool   _cameraComboFilled: false

    readonly property int _gridTypeManual:          0
    readonly property int _gridTypeCustomCamera:    1
    readonly property int _gridTypeCamera:          2

    QGCPalette { id: qgcPal; colorGroupEnabled: true }

    Column {
        anchors.left:   parent.left
        anchors.right:  parent.right
        spacing:        _margin
        visible:        !cameraCalc.isManualCamera

        StackedField {
            anchors.left:   parent.left
            anchors.right:  parent.right
            label:          qsTr("Overlap")
            FactTextField {
                Layout.fillWidth:       true
                fact:                   cameraCalc.frontalOverlap
            }
        }
        StackedField {
            anchors.left:   parent.left
            anchors.right:  parent.right
            label:          qsTr("Sidelap")
            FactTextField {
                Layout.fillWidth:       true
                fact:                   cameraCalc.sideOverlap
            }
        }
        StackedField {
            anchors.left:   parent.left
            anchors.right:  parent.right
            label:          qsTr("Altitude")
            AltitudeFactTextField {
                Layout.fillWidth:           true
                fact:                       cameraCalc.distanceToSurface
                altitudeMode:               cameraCalc.distanceMode
            }
        }
    } // Column - Camera spec based ui

    // No camera spec ui
    ColumnLayout {
        anchors.left:   parent.left
        anchors.right:  parent.right
        spacing:        _margin
        visible:        cameraCalc.isManualCamera

        StackedField {
            label: distanceToSurfaceLabel
            AltitudeFactTextField {
                fact:                       cameraCalc.distanceToSurface
                altitudeMode:               cameraCalc.distanceMode
                Layout.fillWidth:           true
            }
        }

        StackedField {
            label: frontalDistanceLabel
            FactTextField {
                Layout.fillWidth:   true
                fact:               cameraCalc.adjustedFootprintFrontal
            }
        }

        StackedField {
            label: sideDistanceLabel
            FactTextField {
                Layout.fillWidth:   true
                fact:               cameraCalc.adjustedFootprintSide
            }
        }
    } // ColumnLayout
} // Column
