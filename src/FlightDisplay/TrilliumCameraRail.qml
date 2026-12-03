/****************************************************************************
 *
 * (c) 2009-2020 QGROUNDCONTROL PROJECT <http://www.qgroundcontrol.org>
 *
 * QGroundControl is licensed according to the terms in the file
 * COPYING.md in the root of the source code directory.
 *
 ****************************************************************************/

import QtQuick          2.12
import QtQuick.Controls 2.4
import QtQuick.Layouts  1.12
import QtPositioning    5.3
import QtQuick.Shapes   1.12

import QGroundControl               1.0
import QGroundControl.Controls      1.0
import QGroundControl.ScreenTools   1.0

/// Trillium camera controls: one column on the right edge of the Fly view, same in video and map view.
/// Shown by FlyViewWidgetLayer only while a Trillium gimbal is present. Nothing here animates or flashes: a lost
/// link only changes the status dot color and greys out the readouts.
Rectangle {
    id:     _root
    width:  collapsed ? _tabW : _btnW + _pad * 2
    height: collapsed ? _tabH : column.implicitHeight + _pad * 2
    radius: _style.radius * 1.5
    color:  _style.overlay     // semi-transparent like the HUD (80%); buttons stay opaque

    property var    gimbal                      ///< TrilliumGimbal (QGroundControl.videoManager.trilliumGimbal)
    /// Folded into a small tab on the screen edge (tap the header to fold, the tab to unfold). Remembered for the
    /// session.
    property bool   collapsed:  false
    property real   availableHeight: parent ? parent.height : 800

    property bool   _live:          gimbal ? gimbal.linkState === 0 : false
    property int    _linkState:     gimbal ? gimbal.linkState : 2
    property bool   _ir:            gimbal ? gimbal.infraredActive : false
    property int    _activeCamera:  gimbal ? gimbal.activeCamera : -1
    property int    _controlMode:   gimbal ? gimbal.controlMode : 0x10
    property int    _reportedMode:  gimbal ? gimbal.mode : 0xFF
    // Stowed: holding position, pointed straight ahead (Stow / joystick "Trillium Point Forward").
    property bool   _stowed:        gimbal ? (_reportedMode === 0x50 && Math.abs(gimbal.pan) < 2 && Math.abs(gimbal.tilt) < 2)
                                           : false
    /// Mode shown on the Mode button and highlighted in the menu: what the gimbal reports (the selected stick mode
    /// until telemetry is heard).
    // FFC is an IR calibration: once back on EO, show the stick mode rather than a lingering FFC report.
    property bool   _ffcReported:   _reportedMode === 0x20 || _reportedMode === 0x21
    property int    _shownMode:     _stowed ? -1 : ((_reportedMode === 0xFF || (_ffcReported && !_ir)) ? _controlMode : _reportedMode)

    function _modeName(m) {
        switch (m) {
        case 0x00: return qsTr("Off")
        case 0x01: return qsTr("Fault")
        case 0x10: return qsTr("Rate")
        case 0x11: return qsTr("Geo rate")
        case 0x20: case 0x21: return qsTr("FFC")
        case 0x30: return qsTr("Scene")
        case 0x31: case 0x32: case 0x33: return qsTr("Track")
        case 0x40: case 0x41: return qsTr("Calibrate")
        case 0x50: case 0x51: return qsTr("Position")
        case 0x60: return qsTr("Geopoint")
        case 0x70: return qsTr("Path")
        case 0x71: return qsTr("Down")
        default:   return "--"
        }
    }
    property bool   recordingNow:   gimbal ? gimbal.recording : false
    property var    _vehicle:       QGroundControl.multiVehicleManager.activeVehicle
    property var    _target:        gimbal ? (gimbal.targetCoordinate.isValid ? gimbal.targetCoordinate
                                              : (_reportedMode === 0x60 ? gimbal.geopointTarget : QtPositioning.coordinate()))
                                           : QtPositioning.coordinate()

    // Bearing from the aircraft, one source only: the camera's direction = aircraft heading (autopilot) + gimbal pan.
    // Same as the map wedge. Not the direction to the geolocated target (noisy at short range, and it switched source
    // whenever the gimbal's look point came and went).
    function _bearingText() {
        if (!gimbal || !_live || !_vehicle) {
            return "--"
        }
        var b = _vehicle.heading.rawValue + gimbal.pan
        if (isNaN(b)) {
            return "--"
        }
        b = ((b % 360) + 360) % 360
        var points = [qsTr("N"), qsTr("NE"), qsTr("E"), qsTr("SE"), qsTr("S"), qsTr("SW"), qsTr("W"), qsTr("NW")]
        var r = Math.round(b) % 360
        return ("00" + r).slice(-3) + "° " + points[Math.round(b / 45) % 8]
    }
    function _distanceText() {
        if (!_target.isValid) {
            return "--"
        }
        var from = gimbal.gimbalCoordinate.isValid ? gimbal.gimbalCoordinate : (_vehicle ? _vehicle.coordinate : QtPositioning.coordinate())
        if (!from.isValid) {
            return "--"
        }
        var ground = from.distanceTo(_target)
        var dz = (from.altitude - _target.altitude) || 0
        var d = Math.sqrt(ground * ground + dz * dz)
        return d >= 1000 ? (d / 1000).toFixed(2) + " km" : Math.round(d) + " m"
    }
    property bool   _recordPending: false

    // Sizes: everything (buttons, gaps and text) is a multiple of QGC's font size, so the column looks the same on
    // every screen. If it would not fit the window height, all of it shrinks together by _fit (it never scrolls).
    property real   _size:          1.5                 ///< overall size of the camera controls (1 = QGC's text scale)
    property real   _k:             _fit * _size        ///< size actually drawn: _size, shrunk by _fit when it doesn't fit
    property real   _natBtnH:       Math.round(ScreenTools.defaultFontPixelHeight * 2.6 * _size)
    property real   _units:         _ir ? 7.9 : 6.9    ///< column height in button heights (2-3 buttons + record + header + readouts)
    property real   _fit:           Math.max(0.5, Math.min(1, (availableHeight - _style.margin * _size * (_ir ? 9 : 8)) / (_units * _natBtnH)))
    property real   _pad:           Math.round(_style.margin * _k)
    property real   _gap:           Math.round(_style.margin * _k)
    property real   _btnH:          Math.floor(_natBtnH * _fit)
    property real   _btnW:          Math.round(Math.max(_natBtnH * 1.2, ScreenTools.defaultFontPixelWidth * 11.5 * _size) * _fit)   ///< room for the HD40LVV header and lat/lon
    property real   _tabW:          Math.round(_natBtnH * 0.75)
    property real   _tabH:          Math.round(_natBtnH * 3.2)       ///< folded tab: chevron, name, link dot, record icon
    property real   _foldBtn:       Math.round(_btnH * 0.6)          ///< header fold button (square touch area)
    property color  _linkColor:     _linkState === 0 ? _style.live : (_linkState === 1 ? _style.stale : _style.lost)

    TrilliumStyle { id: _style; fit: _root._k }

    // Swallow taps, drags and wheel on the rail's background (readouts, header, gaps, padding) so they don't fall
    // through to the video underneath and start a track. Declared first so the rail's buttons stay on top of it.
    MouseArea {
        anchors.fill:       parent
        acceptedButtons:    Qt.AllButtons
        preventStealing:    true
        onWheel:            wheel.accepted = true
    }

    Timer {
        id:         _recordPendingTimeout
        interval:   6000    // covers the gimbal's confirm-and-retry
        onTriggered: _root._recordPending = false
    }
    onRecordingNowChanged: {
        _recordPending = false
        _recordStart = new Date()
        _recordElapsed = 0
    }

    // Onboard recording time, counted from when QGC saw recording start.
    property var _recordStart:      new Date()
    property int _recordElapsed:    0
    Timer {
        interval:   1000
        repeat:     true
        running:    _root.recordingNow && _root.visible
        onTriggered: _root._recordElapsed = Math.floor((new Date() - _root._recordStart) / 1000)
    }
    function _hms(s) {
        function pad(n) { return (n < 10 ? "0" : "") + n }
        return pad(Math.floor(s / 3600)) + ":" + pad(Math.floor(s / 60) % 60) + ":" + pad(s % 60)
    }

    // ---- Column ----

    ColumnLayout {
        id:                 column
        anchors.top:        parent.top
        anchors.topMargin:  _pad
        anchors.horizontalCenter: parent.horizontalCenter
        width:              _btnW
        spacing:            _gap
        visible:            !collapsed

        // Header: link status (dot color only: live / stale / lost, no blinking) and name, then a fold button.
        Item {
            Layout.preferredWidth:  _btnW
            Layout.preferredHeight: _foldBtn
            Row {
                anchors.left:           parent.left
                anchors.right:          foldButton.left
                anchors.rightMargin:    Math.round(_gap * 0.5)
                anchors.verticalCenter: parent.verticalCenter
                spacing:                Math.round(ScreenTools.defaultFontPixelWidth * 0.4 * _k)
                Rectangle {
                    anchors.verticalCenter: parent.verticalCenter
                    width:                  Math.round(ScreenTools.defaultFontPixelHeight * 0.5 * _k)
                    height:                 width
                    radius:                 width / 2
                    color:                  _linkColor
                }
                QGCLabel {
                    anchors.verticalCenter: parent.verticalCenter
                    width:                  parent.width - x
                    text:                   _linkState === 0 ? qsTr("HD40LVV") : (_linkState === 1 ? qsTr("Stale") : qsTr("Lost"))
                    color:                  _style.text
                    font.pointSize:         _style.fontPoints(0.85, _btnH * 0.3)
                    font.bold:              true
                    fontSizeMode:           Text.HorizontalFit
                    minimumPointSize:       4
                    elide:                  Text.ElideNone
                }
            }
            Rectangle {
                id:                     foldButton
                anchors.right:          parent.right
                anchors.verticalCenter: parent.verticalCenter
                width:                  _foldBtn
                height:                 _foldBtn
                radius:                 Math.min(_style.radius * _k, width * 0.3)
                color:                  foldArea.pressed ? _style.button : "transparent"
                border.width:           1
                border.color:           _style.light ? _style.buttonBorder : _style.button
                Shape {
                    id:             foldChevron
                    anchors.centerIn: parent
                    width:          Math.round(parent.width * 0.5)
                    height:         width
                    antialiasing:   true
                    ShapePath {
                        strokeColor:    _style.text
                        strokeWidth:    Math.max(2, foldChevron.width * 0.16)
                        fillColor:      "transparent"
                        capStyle:       ShapePath.RoundCap
                        joinStyle:      ShapePath.RoundJoin
                        PathMove { x: foldChevron.width * 0.35; y: foldChevron.height * 0.15 }
                        PathLine { x: foldChevron.width * 0.70; y: foldChevron.height * 0.50 }
                        PathLine { x: foldChevron.width * 0.35; y: foldChevron.height * 0.85 }
                    }
                }
                MouseArea {
                    id:                 foldArea
                    anchors.fill:       parent
                    onClicked:          _root.collapsed = true
                }
            }
        }

        // Readouts, two per row: where the camera looks (lat, lon), then bearing and distance to it from the aircraft.
        // The target is the gimbal's look point when it reports one (any mode, when it has a distance), else the
        // Geopoint while in Geopoint mode; "--" otherwise. Brg is the camera's direction (heading + pan), target or not.
        Grid {
            id:                     readouts
            Layout.preferredWidth:  _btnW
            columns:                2
            columnSpacing:          Math.round(_gap * 0.5)
            rowSpacing:             Math.round(_btnH * 0.08)

            property real _cellW:   Math.floor((_btnW - columnSpacing) / 2)

            Repeater {
                model: [
                    { label: qsTr("Lat"),  value: _target.isValid ? _target.latitude.toFixed(5) : "--" },
                    { label: qsTr("Lon"),  value: _target.isValid ? _target.longitude.toFixed(5) : "--" },
                    { label: qsTr("Brg"),  value: _bearingText() },
                    { label: qsTr("Dist"), value: _distanceText() }
                ]
                Column {
                    width:      readouts._cellW
                    spacing:    0
                    QGCLabel {
                        width:                  parent.width
                        horizontalAlignment:    Text.AlignHCenter
                        text:                   modelData.label
                        color:                  _style.mutedText
                        font.pointSize:         _style.fontPoints(0.75, _btnH * 0.2)
                    }
                    QGCLabel {
                        width:                  parent.width
                        horizontalAlignment:    Text.AlignHCenter
                        text:                   modelData.value
                        color:                  _live ? _style.text : _style.mutedText
                        font.pointSize:         _style.fontPoints(0.9, _btnH * 0.26)
                        font.bold:              true
                        fontSizeMode:           Text.HorizontalFit
                        minimumPointSize:       6
                    }
                }
            }
        }

        Rectangle {
            Layout.fillWidth:       true
            Layout.preferredHeight: 1
            color:                  _style.divider
        }

        // One sensor button: shows the camera a press switches to (IR while on EO, EO while on IR).
        TrilliumRailButton {
            style:          _style
            buttonWidth:    _btnW
            buttonHeight:   _btnH
            text:           _ir ? qsTr("EO") : qsTr("IR")
            onClicked:      gimbal.toggleInfrared()
        }

        // Thermal calibration (flat field correction), only while the IR camera is active.
        TrilliumRailButton {
            style:          _style
            buttonWidth:    _btnW
            buttonHeight:   _btnH
            visible:        _ir
            text:           qsTr("FFC")
            onClicked:      gimbal.flatFieldCorrection()
        }

        // Control mode: opens a menu beside the column. Shows the gimbal's current mode (e.g. Stow, Position after
        // pointing down, FFC while calibrating).
        TrilliumRailButton {
            id:             modeButton
            style:          _style
            buttonWidth:    _btnW
            buttonHeight:   _btnH
            checked:        modeMenu.opened
            text:           _shownMode === -1 ? qsTr("Stow") : _modeName(_shownMode)
            onClicked:      modeMenu.opened ? modeMenu.close() : modeMenu.open()

            Popup {
                id:             modeMenu
                x:              -width - _gap - _pad
                y:              -_pad           // first option (Stow) level with the Mode button
                margins:        _style.margin       // stays inside the window
                padding:        _pad
                modal:          true                // a tap outside only closes the menu
                dim:            false
                closePolicy:    Popup.CloseOnPressOutside | Popup.CloseOnEscape

                background: Rectangle {
                    color:  _style.panel
                    radius: _style.radius * 1.5
                }

                contentItem: Column {
                    spacing: _gap

                    Repeater {
                        // mode: stick mode to select; Stow (mode -1) is an action: point straight ahead, exactly as
                        // the joystick's "Trillium Point Forward" button (the sticks keep working in the selected mode).
                        model: [
                            { mode: -1,   name: qsTr("Stow") },
                            { mode: 0x10, name: qsTr("Rate") },
                            { mode: 0x11, name: qsTr("Geo rate") },
                            { mode: 0x30, name: qsTr("Scene") }
                        ]

                        Rectangle {
                            width:  Math.round(Math.max(_btnW * 1.6, ScreenTools.defaultFontPixelWidth * 12 * _size))
                            height: _btnH       // same height as the column's buttons
                            radius: _style.radius
                            color:  modelData.mode === _shownMode ? _style.selected : _style.button
                            border.width: modelData.mode === _shownMode ? 0 : _style.buttonBorderWidth
                            border.color: _style.buttonBorder

                            QGCLabel {
                                anchors.centerIn:   parent
                                text:               modelData.name
                                color:              modelData.mode === _shownMode ? _style.selectedText : _style.buttonText
                                font.bold:          true
                                font.pointSize:     _style.fontPoints(1.1, _btnH * 0.34)
                            }

                            MouseArea {
                                anchors.fill:   parent
                                onClicked: {
                                    if (modelData.mode < 0) {
                                        gimbal.aim(0, 0)    // same as TrilliumGimbal::pointAt(0, 0)
                                    } else {
                                        gimbal.setControlMode(modelData.mode)
                                    }
                                    modeMenu.close()
                                }
                            }
                        }
                    }
                }
            }
        }

        Rectangle {
            Layout.fillWidth:       true
            Layout.preferredHeight: 1
            color:                  _style.divider
        }

        // Onboard recording. "Pending" (grey ring) between the press and the gimbal confirming it.
        Item {
            Layout.fillWidth:       true
            Layout.alignment:       Qt.AlignHCenter
            Layout.preferredWidth:  _btnW
            Layout.preferredHeight: Math.round(_btnH * 1.2) + recordTime.height
            Rectangle {
                id:                         recordButton
                anchors.top:                parent.top
                x:                          Math.round((parent.width - width) / 2)
                width:                      Math.round(_btnH * 1.15)
                height:                     width
                radius:                     width / 2
                color:                      "transparent"
                border.width:               Math.max(2, Math.round(width * 0.05))
                border.color:               _recordPending ? _style.mutedText : (recordingNow ? _style.record : _style.text)
                Rectangle {
                    anchors.centerIn:   parent
                    width:              recordingNow ? parent.width * 0.34 : parent.width * 0.72
                    height:             width
                    radius:             recordingNow ? width * 0.2 : width / 2
                    color:              _style.record
                    opacity:            _recordPending ? 0.5 : 1
                }
                MouseArea {
                    anchors.fill:   parent
                    enabled:        !_root._recordPending   // one command at a time (a second tap could undo it)
                    onClicked: {
                        _root._recordPending = true
                        _recordPendingTimeout.restart()
                        gimbal.toggleOnboardRecording()
                    }
                }
            }
            QGCLabel {
                id:                         recordTime
                anchors.top:                recordButton.bottom
                width:                      parent.width
                horizontalAlignment:        Text.AlignHCenter
                text:                       recordingNow ? _hms(_recordElapsed) : (_recordPending ? qsTr("Wait") : qsTr("Record"))
                color:                      recordingNow ? _style.text : _style.mutedText
                font.pointSize:             _style.fontPoints(0.9, _btnH * 0.3)
            }
        }
    }

    // Folded: a tab on the edge, labelled so it is clear what it is: open chevron, the gimbal's name, the link dot and,
    // while recording (or waiting for the gimbal to confirm), a small copy of the record button's stop icon. Tap to
    // unfold.
    Column {
        anchors.centerIn:   parent
        spacing:            Math.round(_tabW * 0.22)
        visible:            collapsed
        Item {
            anchors.horizontalCenter: parent.horizontalCenter
            width:                  Math.round(_tabW * 0.5)
            height:                 width
            Shape {
                    id:             tabChevron
                    anchors.fill:   parent
                    antialiasing:   true
                    ShapePath {
                        strokeColor:    _style.mutedText
                        strokeWidth:    Math.max(2, tabChevron.width * 0.16)
                        fillColor:      "transparent"
                        capStyle:       ShapePath.RoundCap
                        joinStyle:      ShapePath.RoundJoin
                        PathMove { x: tabChevron.width * 0.65; y: tabChevron.height * 0.15 }
                        PathLine { x: tabChevron.width * 0.30; y: tabChevron.height * 0.50 }
                        PathLine { x: tabChevron.width * 0.65; y: tabChevron.height * 0.85 }
                    }
                }
        }
        Item {
            anchors.horizontalCenter: parent.horizontalCenter
            width:                  tabName.implicitHeight
            height:                 tabName.implicitWidth
            QGCLabel {
                id:                 tabName
                anchors.centerIn:   parent
                rotation:           -90
                text:               qsTr("HD40LVV")
                color:              _style.text
                font.pointSize:     ScreenTools.smallFontPointSize * _size
                font.bold:          true
            }
        }
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            width:                  Math.round(ScreenTools.defaultFontPixelHeight * 0.5 * _size)
            height:                 width
            radius:                 width / 2
            color:                  _linkColor
        }
        Rectangle {
            anchors.horizontalCenter: parent.horizontalCenter
            width:                  Math.round(_tabW * 0.5)
            height:                 width
            radius:                 width / 2
            color:                  "transparent"
            border.width:           Math.max(1.5, width * 0.08)
            border.color:           _recordPending ? _style.mutedText : _style.record
            visible:                recordingNow || _recordPending
            Rectangle {
                anchors.centerIn:   parent
                width:              parent.width * 0.36
                height:             width
                radius:             width * 0.2
                color:              _style.record
                opacity:            _recordPending ? 0.5 : 1
            }
        }
    }
    MouseArea {
        anchors.fill:   parent
        visible:        collapsed
        onClicked:      _root.collapsed = false
    }
}
