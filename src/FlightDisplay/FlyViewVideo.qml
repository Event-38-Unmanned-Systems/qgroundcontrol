/****************************************************************************
 *
 * (c) 2009-2020 QGROUNDCONTROL PROJECT <http://www.qgroundcontrol.org>
 *
 * QGroundControl is licensed according to the terms in the file
 * COPYING.md in the root of the source code directory.
 *
 ****************************************************************************/

import QtQuick 2.12

import QGroundControl               1.0
import QGroundControl.Controls      1.0
import QGroundControl.Controllers   1.0
import QGroundControl.ScreenTools   1.0

Item {
    id:         _root
    visible:    QGroundControl.videoManager.hasVideo

    property Item pipState: videoPipState
    QGCPipState {
        id:         videoPipState
        pipOverlay: _pipOverlay
        isDark:     true

        onWindowAboutToOpen: {
            QGroundControl.videoManager.stopVideo()
            videoStartDelay.start()
        }

        onWindowAboutToClose: {
            QGroundControl.videoManager.stopVideo()
            videoStartDelay.start()
        }

        onStateChanged: {
            if (pipState.state !== pipState.fullState) {
                QGroundControl.videoManager.fullScreen = false
            }
        }
    }

    Timer {
        id:           videoStartDelay
        interval:     2000;
        running:      false
        repeat:       false
        onTriggered:  QGroundControl.videoManager.startVideo()
    }

    //-- Video Streaming
    FlightDisplayViewVideo {
        id:             videoStreaming
        anchors.fill:   parent
        useSmallFont:   _root.pipState.state !== _root.pipState.fullState
        visible:        QGroundControl.videoManager.streaming
    }
    //-- UVC Video (USB Camera or Video Device)
    Loader {
        id:             cameraLoader
        anchors.fill:   parent
        visible:        !QGroundControl.videoManager.isGStreamer
        source:         QGroundControl.videoManager.uvcEnabled ? "qrc:/qml/FlightDisplayViewUVC.qml" : "qrc:/qml/FlightDisplayViewDummy.qml"
    }

    QGCLabel {
        text: qsTr("Double-click to exit full screen")
        font.pointSize: ScreenTools.largeFontPointSize
        visible: QGroundControl.videoManager.fullScreen && flyViewVideoMouseArea.containsMouse
        anchors.centerIn: parent
    }

    MouseArea {
        id: flyViewVideoMouseArea
        anchors.fill:       parent
        enabled:            pipState.state === pipState.fullState || pipState.state === pipState.windowState
        hoverEnabled: true
        onDoubleClicked:    {QGroundControl.videoManager.fullScreen = !QGroundControl.videoManager.fullScreen}

        onClicked: {
                    /* Calculating the position to track on */
                    var videoWidth
                    var videoHeight
                    var videoMargin
                    var xPos = mouseX
                    videoHeight = height
                    videoWidth = (videoHeight * 16.0 ) / 9.0
                    videoMargin = (width - videoWidth) / 2.0
                    if(mouseX < (videoMargin + 16))
                        xPos = videoMargin + 16
                    else if(mouseX > (videoMargin + videoWidth - 16) )
                        xPos = (videoMargin + videoWidth - 16)
                    xPos -= videoMargin
                    var trillium = QGroundControl.videoManager.trilliumGimbal
                    if (trillium && trillium.present) {
                        /* Trillium: track box position as a fraction from the picture centre (-0.5 .. 0.5) */
                        trillium.trackAt(xPos / videoWidth - 0.5, mouseY / videoHeight - 0.5)
                        return
                    }
                    var xScaled = (1280.0 * xPos) / videoWidth
                    var yScaled = (720.0 * mouseY) / videoHeight
                    /* Sending the Track On Position command to the TRIP */
                    if (_activeVehicle) {
                        _activeVehicle.nextVisionTrackOnPosition(xScaled,yScaled,0);
                    }
                }
    }

    ProximityRadarVideoView{
        anchors.fill:   parent
        vehicle:        QGroundControl.multiVehicleManager.activeVehicle
    }

    ObstacleDistanceOverlayVideo {
        id: obstacleDistance
        showText: pipState.state === pipState.fullState
    }
}
