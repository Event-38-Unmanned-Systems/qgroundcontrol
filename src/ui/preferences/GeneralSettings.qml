/****************************************************************************
 *
 * (c) 2009-2020 QGROUNDCONTROL PROJECT <http://www.qgroundcontrol.org>
 *
 * QGroundControl is licensed according to the terms in the file
 * COPYING.md in the root of the source code directory.
 *
 ****************************************************************************/


import QtQuick                  2.3
import QtQuick.Controls         1.2
import QtQuick.Controls.Styles  1.4
import QtQuick.Dialogs          1.2
import QtQuick.Layouts          1.2

import QGroundControl                       1.0
import QGroundControl.FactSystem            1.0
import QGroundControl.FactControls          1.0
import QGroundControl.Controls              1.0
import QGroundControl.ScreenTools           1.0
import QGroundControl.MultiVehicleManager   1.0
import QGroundControl.Palette               1.0
import QGroundControl.Controllers           1.0
import QGroundControl.SettingsManager       1.0

Rectangle {
    id:                 _root
    color:              qgcPal.window
    anchors.fill:       parent
    anchors.margins:    ScreenTools.defaultFontPixelWidth

    property Fact _savePath:                            QGroundControl.settingsManager.appSettings.savePath
    property Fact _appFontPointSize:                    QGroundControl.settingsManager.appSettings.appFontPointSize
    property Fact _userBrandImageIndoor:                QGroundControl.settingsManager.brandImageSettings.userBrandImageIndoor
    property Fact _userBrandImageOutdoor:               QGroundControl.settingsManager.brandImageSettings.userBrandImageOutdoor
    property Fact _virtualJoystick:                     QGroundControl.settingsManager.appSettings.virtualJoystick
    property Fact _virtualJoystickAutoCenterThrottle:   QGroundControl.settingsManager.appSettings.virtualJoystickAutoCenterThrottle

    property real   _labelWidth:                ScreenTools.defaultFontPixelWidth * 20
    property real   _comboFieldWidth:           ScreenTools.defaultFontPixelWidth * 30
    property real   _valueFieldWidth:           ScreenTools.defaultFontPixelWidth * 10
    property string _mapProvider:               QGroundControl.settingsManager.flightMapSettings.mapProvider.value
    property string _mapType:                   QGroundControl.settingsManager.flightMapSettings.mapType.value
    property Fact   _followTarget:              QGroundControl.settingsManager.appSettings.followTarget
    property real   _panelWidth:                _root.width * _internalWidthRatio
    property real   _margins:                   ScreenTools.defaultFontPixelWidth
    property var    _planViewSettings:          QGroundControl.settingsManager.planViewSettings
    property var    _flyViewSettings:           QGroundControl.settingsManager.flyViewSettings
    property var    _videoSettings:             QGroundControl.settingsManager.videoSettings
    property string _videoSource:               _videoSettings.videoSource.rawValue
    property bool   _isGst:                     QGroundControl.videoManager.isGStreamer
    property bool   _isUDP264:                  _isGst && _videoSource === _videoSettings.udp264VideoSource
    property bool   _isUDP265:                  _isGst && _videoSource === _videoSettings.udp265VideoSource
    property bool   _isRTSP:                    _isGst && _videoSource === _videoSettings.rtspVideoSource
    property bool   _isTCP:                     _isGst && _videoSource === _videoSettings.tcpVideoSource
    property bool   _isMPEGTS:                  _isGst && _videoSource === _videoSettings.mpegtsVideoSource
    property bool   _videoAutoStreamConfig:     QGroundControl.videoManager.autoStreamConfigured
    property bool   _showSaveVideoSettings:     _isGst || _videoAutoStreamConfig
    property bool   _disableAllDataPersistence: QGroundControl.settingsManager.appSettings.disableAllPersistence.rawValue

    property string gpsDisabled: "Disabled"
    property string gpsUdpPort:  "UDP Port"

    readonly property real _internalWidthRatio: 0.8

        QGCFlickable {
            clip:               true
            anchors.fill:       parent
            contentHeight:      outerItem.height
            contentWidth:       outerItem.width

            Item {
                id:     outerItem
                width:  Math.max(_root.width, settingsColumn.width)
                height: settingsColumn.height

                ColumnLayout {
                    id:                         settingsColumn
                    anchors.horizontalCenter:   parent.horizontalCenter
                    width:                      Math.min(_root.width - (_margins * 2), ScreenTools.defaultFontPixelWidth * 90)

                    property real _panelRadius: ScreenTools.defaultFontPixelWidth / 2

                    //-----------------------------------------------------------------
                    //-- Fly View
                    QGCLabel {
                        id:         flyViewSectionLabel
                        text:       qsTr("Fly View")
                        font.bold:  true
                        visible:    QGroundControl.settingsManager.flyViewSettings.visible
                    }
                    Rectangle { Layout.fillWidth: true; height: 1; color: qgcPal.text; visible: flyViewSectionLabel.visible }
                    Rectangle {
                        Layout.fillWidth:       true
                        Layout.preferredHeight: flyViewCol.height + (_margins * 2)
                        color:                  qgcPal.windowShade
                        radius:                 settingsColumn._panelRadius
                        visible:                flyViewSectionLabel.visible

                        ColumnLayout {
                            id:                 flyViewCol
                            anchors.margins:    _margins
                            anchors.top:        parent.top
                            anchors.left:       parent.left
                            anchors.right:      parent.right
                            spacing:            0

                            SettingsRow {
                                id:             useCheckListRow
                                label:          qsTr("Use Preflight Checklist")
                                toggle:         useCheckList
                                showDivider:    false
                                visible:        useCheckList._useChecklist.visible && QGroundControl.corePlugin.options.preFlightChecklistUrl.toString().length

                                FactCheckBox {
                                    id:     useCheckList
                                    fact:   _useChecklist

                                    property Fact _useChecklist: QGroundControl.settingsManager.appSettings.useChecklist
                                }
                            }

                            SettingsRow {
                                label:      qsTr("Enforce Preflight Checklist")
                                toggle:     enforceCheckList
                                visible:    useCheckListRow.visible && enforceCheckList._enforceChecklist.visible && QGroundControl.corePlugin.options.preFlightChecklistUrl.toString().length

                                FactCheckBox {
                                    id:         enforceCheckList
                                    fact:       _enforceChecklist
                                    enabled:    QGroundControl.settingsManager.appSettings.useChecklist.value

                                    property Fact _enforceChecklist: QGroundControl.settingsManager.appSettings.enforceChecklist
                                }
                            }

                            SettingsRow {
                                label:      qsTr("Keep Map Centered On Vehicle")
                                toggle:     keepMapCenteredCheck
                                visible:    QGroundControl.settingsManager.flyViewSettings.keepMapCenteredOnVehicle.visible

                                FactCheckBox {
                                    id:     keepMapCenteredCheck
                                    fact:   QGroundControl.settingsManager.flyViewSettings.keepMapCenteredOnVehicle
                                }
                            }

                            SettingsRow {
                                label:      qsTr("Show Telemetry Log Replay Status Bar")
                                toggle:     logReplayStatusBarCheck
                                visible:    QGroundControl.settingsManager.flyViewSettings.showLogReplayStatusBar.visible

                                FactCheckBox {
                                    id:     logReplayStatusBarCheck
                                    fact:   QGroundControl.settingsManager.flyViewSettings.showLogReplayStatusBar
                                }
                            }

                            SettingsRow {
                                label:      qsTr("Virtual Joystick")
                                toggle:     virtualJoystickCheck
                                visible:    _virtualJoystick.visible

                                FactCheckBox {
                                    id:     virtualJoystickCheck
                                    fact:   _virtualJoystick
                                }
                            }

                            SettingsRow {
                                label:      qsTr("Auto-Center Throttle")
                                toggle:     autoCenterThrottleCheck
                                visible:    _virtualJoystickAutoCenterThrottle.visible

                                FactCheckBox {
                                    id:         autoCenterThrottleCheck
                                    enabled:    _virtualJoystick.rawValue
                                    fact:       _virtualJoystickAutoCenterThrottle
                                }
                            }

                            SettingsRow {
                                label:      qsTr("Show Photo Markers")
                                toggle:     showPhotoMarkersCheck
                                visible:    _flyViewSettings.showPhotoMarkers.visible

                                FactCheckBox {
                                    id:     showPhotoMarkersCheck
                                    fact:   _flyViewSettings.showPhotoMarkers
                                }
                            }

                            SettingsRow {
                                label:          qsTr("Flight Path Trail Length")
                                helpText:       qsTr("0 keeps the whole flight")
                                visible:        _flyViewSettings.flightPathTrailMinutes.visible

                                FactTextField {
                                    Layout.fillWidth:   true
                                    fact:               _flyViewSettings.flightPathTrailMinutes
                                }
                            }
                        }
                    }

                    //-----------------------------------------------------------------
                    //-- Guided commands
                    Item { width: 1; height: _margins; visible: guidedSectionLabel.visible }
                    QGCLabel {
                        id:         guidedSectionLabel
                        text:       qsTr("Guided Commands")
                        font.bold:  true
                        visible:    flyViewSectionLabel.visible && (_flyViewSettings.guidedMinimumAltitude.visible || _flyViewSettings.guidedMaximumAltitude.visible || _flyViewSettings.maxGoToLocationDistance.visible)
                    }
                    Rectangle { Layout.fillWidth: true; height: 1; color: qgcPal.text; visible: guidedSectionLabel.visible }
                    Rectangle {
                        Layout.fillWidth:       true
                        Layout.preferredHeight: guidedCol.height + (_margins * 2)
                        color:                  qgcPal.windowShade
                        radius:                 settingsColumn._panelRadius
                        visible:                guidedSectionLabel.visible

                        ColumnLayout {
                            id:                 guidedCol
                            anchors.margins:    _margins
                            anchors.top:        parent.top
                            anchors.left:       parent.left
                            anchors.right:      parent.right
                            spacing:            0

                            SettingsRow {
                                label:          qsTr("Minimum Altitude")
                                showDivider:    false
                                visible:        guidedMinAltField.fact.visible

                                FactTextField {
                                    id:                 guidedMinAltField
                                    Layout.fillWidth:   true
                                    fact:               _flyViewSettings.guidedMinimumAltitude
                                }
                            }

                            SettingsRow {
                                label:      qsTr("Maximum Altitude")
                                visible:    guidedMaxAltField.fact.visible

                                FactTextField {
                                    id:                 guidedMaxAltField
                                    Layout.fillWidth:   true
                                    fact:               _flyViewSettings.guidedMaximumAltitude
                                }
                            }

                            SettingsRow {
                                label:      qsTr("Go To Location Max Distance")
                                visible:    maxGotoDistanceField.fact.visible

                                FactTextField {
                                    id:                 maxGotoDistanceField
                                    Layout.fillWidth:   true
                                    fact:               _flyViewSettings.maxGoToLocationDistance
                                }
                            }
                        }
                    }

                    //-----------------------------------------------------------------
                    //-- Video
                    Item { width: 1; height: _margins; visible: videoSectionLabel.visible }
                    QGCLabel {
                        id:         videoSectionLabel
                        text:       qsTr("Video")
                        font.bold:  true
                        visible:    _videoSettings.visible
                    }
                    Rectangle { Layout.fillWidth: true; height: 1; color: qgcPal.text; visible: videoSectionLabel.visible }
                    Rectangle {
                        Layout.fillWidth:       true
                        Layout.preferredHeight: videoGrid.height + (_margins * 2)
                        color:                  qgcPal.windowShade
                        radius:                 settingsColumn._panelRadius
                        visible:                videoSectionLabel.visible

                        ColumnLayout {
                            id:                 videoGrid
                            anchors.margins:    _margins
                            anchors.top:        parent.top
                            anchors.left:       parent.left
                            anchors.right:      parent.right
                            spacing:            0

                            SettingsRow {
                                label:          qsTr("Source")
                                showDivider:    false
                                visible:        !_videoAutoStreamConfig && _videoSettings.videoSource.visible

                                FactComboBox {
                                    id:                 videoSource
                                    Layout.fillWidth:   true
                                    indexModel:         false
                                    fact:               _videoSettings.videoSource
                                }
                            }

                            SettingsRow {
                                label:      qsTr("UDP Port")
                                visible:    !_videoAutoStreamConfig && (_isUDP264 || _isUDP265 || _isMPEGTS) && _videoSettings.udpPort.visible

                                FactTextField {
                                    Layout.fillWidth:   true
                                    fact:               _videoSettings.udpPort
                                }
                            }

                            SettingsRow {
                                label:      qsTr("RTSP URL")
                                visible:    !_videoAutoStreamConfig && _isRTSP && _videoSettings.rtspUrl.visible

                                FactTextField {
                                    Layout.fillWidth:   true
                                    fact:               _videoSettings.rtspUrl
                                }
                            }

                            SettingsRow {
                                label:      qsTr("TCP URL")
                                visible:    !_videoAutoStreamConfig && _isTCP && _videoSettings.tcpUrl.visible

                                FactTextField {
                                    Layout.fillWidth:   true
                                    fact:               _videoSettings.tcpUrl
                                }
                            }

                            SettingsRow {
                                label:      qsTr("Aspect Ratio")
                                visible:    !_videoAutoStreamConfig && _isGst && _videoSettings.aspectRatio.visible

                                FactTextField {
                                    Layout.fillWidth:   true
                                    fact:               _videoSettings.aspectRatio
                                }
                            }

                            SettingsRow {
                                label:      qsTr("File Format")
                                visible:    _showSaveVideoSettings && _videoSettings.recordingFormat.visible

                                FactComboBox {
                                    Layout.fillWidth:   true
                                    fact:               _videoSettings.recordingFormat
                                }
                            }

                            SettingsRow {
                                label:      qsTr("Max Storage Usage")
                                visible:    _showSaveVideoSettings && _videoSettings.maxVideoSize.visible && _videoSettings.enableStorageLimit.value

                                FactTextField {
                                    Layout.fillWidth:   true
                                    fact:               _videoSettings.maxVideoSize
                                }
                            }

                            SettingsRow {
                                label:      qsTr("Video decode priority")
                                visible:    forceVideoDecoderComboBox.fact.visible

                                FactComboBox {
                                    id:                 forceVideoDecoderComboBox
                                    Layout.fillWidth:   true
                                    fact:               _videoSettings.forceVideoDecoder
                                    indexModel:         false
                                }
                            }

                            SettingsRow {
                                label:      qsTr("Disable When Disarmed")
                                toggle:     disableWhenDisarmedCheck
                                visible:    !_videoAutoStreamConfig && _isGst && _videoSettings.disableWhenDisarmed.visible

                                FactCheckBox {
                                    id:     disableWhenDisarmedCheck
                                    fact:   _videoSettings.disableWhenDisarmed
                                }
                            }

                            SettingsRow {
                                label:      qsTr("Low Latency Mode")
                                toggle:     lowLatencyCheck
                                visible:    !_videoAutoStreamConfig && _isGst && _videoSettings.lowLatencyMode.visible

                                FactCheckBox {
                                    id:     lowLatencyCheck
                                    fact:   _videoSettings.lowLatencyMode
                                }
                            }

                            SettingsRow {
                                id:         trilliumAutoStartRow
                                label:      qsTr("Auto-start Trillium Gimbal Video")
                                toggle:     trilliumAutoStartCheck
                                visible:    _videoSettings.trilliumAutoStart.visible

                                FactCheckBox {
                                    id:     trilliumAutoStartCheck
                                    fact:   _videoSettings.trilliumAutoStart
                                }
                            }

                            SettingsRow {
                                id:         trilliumGimbalIpRow
                                label:      qsTr("Trillium Gimbal IP")
                                visible:    trilliumAutoStartRow.visible && _videoSettings.trilliumAutoStart.rawValue && _videoSettings.trilliumGimbalIp.visible

                                FactTextField {
                                    Layout.fillWidth:   true
                                    fact:               _videoSettings.trilliumGimbalIp
                                    placeholderText:    qsTr("Blank = find automatically")
                                }
                            }

                            SettingsRow {
                                label:      qsTr("Trillium Joystick Max Rate")
                                visible:    trilliumGimbalIpRow.visible

                                FactTextField {
                                    Layout.fillWidth:   true
                                    fact:               _videoSettings.trilliumMaxRate
                                }
                            }

                            SettingsRow {
                                label:      qsTr("Trillium Max Zoom")
                                visible:    trilliumGimbalIpRow.visible

                                FactTextField {
                                    Layout.fillWidth:   true
                                    fact:               _videoSettings.trilliumMaxZoom
                                }
                            }

                            SettingsRow {
                                label:      qsTr("Invert Trillium Stick Pan")
                                toggle:     trilliumInvertPanCheck
                                visible:    trilliumGimbalIpRow.visible

                                FactCheckBox {
                                    id:     trilliumInvertPanCheck
                                    fact:   _videoSettings.trilliumInvertStickPan
                                }
                            }

                            SettingsRow {
                                label:      qsTr("Invert Trillium Stick Tilt")
                                toggle:     trilliumInvertTiltCheck
                                visible:    trilliumGimbalIpRow.visible

                                FactCheckBox {
                                    id:     trilliumInvertTiltCheck
                                    fact:   _videoSettings.trilliumInvertStickTilt
                                }
                            }

                            SettingsRow {
                                label:      qsTr("Auto-Delete Saved Recordings")
                                toggle:     autoDeleteRecordingsCheck
                                visible:    _showSaveVideoSettings && _videoSettings.enableStorageLimit.visible

                                FactCheckBox {
                                    id:     autoDeleteRecordingsCheck
                                    fact:   _videoSettings.enableStorageLimit
                                }
                            }
                        }
                    }

                    //-----------------------------------------------------------------
                    //-- Plan View
                    Item { width: 1; height: _margins; visible: planViewSectionLabel.visible }
                    QGCLabel {
                        id:         planViewSectionLabel
                        text:       qsTr("Plan View")
                        font.bold:  true
                        visible:    _planViewSettings.visible
                    }
                    Rectangle { Layout.fillWidth: true; height: 1; color: qgcPal.text; visible: planViewSectionLabel.visible }
                    Rectangle {
                        Layout.fillWidth:       true
                        Layout.preferredHeight: planViewCol.height + (_margins * 2)
                        color:                  qgcPal.windowShade
                        radius:                 settingsColumn._panelRadius
                        visible:                planViewSectionLabel.visible

                        ColumnLayout {
                            id:                 planViewCol
                            anchors.margins:    _margins
                            anchors.top:        parent.top
                            anchors.left:       parent.left
                            anchors.right:      parent.right
                            spacing:            0

                            SettingsRow {
                                label:          qsTr("Default Mission Altitude")
                                showDivider:    false
                                visible:        QGroundControl.settingsManager.appSettings.defaultMissionItemAltitude.visible

                                FactTextField {
                                    Layout.fillWidth:   true
                                    fact:               QGroundControl.settingsManager.appSettings.defaultMissionItemAltitude
                                }
                            }

                            SettingsRow {
                                label:      qsTr("Rebuild landing patterns from downloaded missions")
                                toggle:     rebuildLandingCheck

                                FactCheckBox {
                                    id:     rebuildLandingCheck
                                    fact:   _planViewSettings.rebuildLandingFromVehicle
                                }
                            }
                        }
                    }

                    //-----------------------------------------------------------------
                    //-- Units
                    Item { width: 1; height: _margins; visible: unitsSectionLabel.visible }
                    QGCLabel {
                        id:         unitsSectionLabel
                        text:       qsTr("Units")
                        font.bold:  true
                        visible:    QGroundControl.settingsManager.unitsSettings.visible
                    }
                    Rectangle { Layout.fillWidth: true; height: 1; color: qgcPal.text; visible: unitsSectionLabel.visible }
                    Rectangle {
                        Layout.fillWidth:       true
                        Layout.preferredHeight: unitsGrid.height + (_margins * 2)
                        color:                  qgcPal.windowShade
                        radius:                 settingsColumn._panelRadius
                        visible:                unitsSectionLabel.visible

                        ColumnLayout {
                            id:                 unitsGrid
                            anchors.margins:    _margins
                            anchors.top:        parent.top
                            anchors.left:       parent.left
                            anchors.right:      parent.right
                            spacing:            0

                            Repeater {
                                model: [
                                    { label: qsTr("Horizontal Distance"),   fact: QGroundControl.settingsManager.unitsSettings.horizontalDistanceUnits },
                                    { label: qsTr("Vertical Distance"),     fact: QGroundControl.settingsManager.unitsSettings.verticalDistanceUnits },
                                    { label: qsTr("Area"),                  fact: QGroundControl.settingsManager.unitsSettings.areaUnits },
                                    { label: qsTr("Speed"),                 fact: QGroundControl.settingsManager.unitsSettings.speedUnits },
                                    { label: qsTr("Temperature"),           fact: QGroundControl.settingsManager.unitsSettings.temperatureUnits }
                                ]

                                SettingsRow {
                                    label:          modelData.label
                                    showDivider:    index > 0

                                    FactComboBox {
                                        Layout.fillWidth:   true
                                        fact:               modelData.fact
                                        indexModel:         false
                                    }
                                }
                            }
                        }
                    }

                    //-----------------------------------------------------------------
                    //-- Miscellaneous
                    Item { width: 1; height: _margins; visible: miscSectionLabel.visible }
                    QGCLabel {
                        id:         miscSectionLabel
                        text:       qsTr("Miscellaneous")
                        font.bold:  true
                        visible:    QGroundControl.settingsManager.appSettings.visible
                    }
                    Rectangle { Layout.fillWidth: true; height: 1; color: qgcPal.text; visible: miscSectionLabel.visible }
                    Rectangle {
                        Layout.fillWidth:       true
                        Layout.preferredHeight: miscCol.height + (_margins * 2)
                        color:                  qgcPal.windowShade
                        radius:                 settingsColumn._panelRadius
                        visible:                miscSectionLabel.visible

                        ColumnLayout {
                            id:                 miscCol
                            anchors.margins:    _margins
                            anchors.top:        parent.top
                            anchors.left:       parent.left
                            anchors.right:      parent.right
                            spacing:            0

                            SettingsRow {
                                label:          qsTr("Language")
                                showDivider:    false
                                visible:        QGroundControl.settingsManager.appSettings.qLocaleLanguage.visible

                                FactComboBox {
                                    Layout.fillWidth:   true
                                    fact:               QGroundControl.settingsManager.appSettings.qLocaleLanguage
                                    indexModel:         false
                                }
                            }

                            SettingsRow {
                                label:      qsTr("Color Scheme")
                                visible:    QGroundControl.settingsManager.appSettings.indoorPalette.visible

                                FactComboBox {
                                    Layout.fillWidth:   true
                                    fact:               QGroundControl.settingsManager.appSettings.indoorPalette
                                    indexModel:         false
                                }
                            }

                            SettingsRow {
                                label:      qsTr("Map Provider")

                                QGCComboBox {
                                    id:                 mapCombo
                                    Layout.fillWidth:   true
                                    model:              QGroundControl.mapEngineManager.mapProviderList
                                    onActivated: {
                                        _mapProvider = textAt(index)
                                        QGroundControl.settingsManager.flightMapSettings.mapProvider.value=textAt(index)
                                        QGroundControl.settingsManager.flightMapSettings.mapType.value=QGroundControl.mapEngineManager.mapTypeList(textAt(index))[0]
                                    }
                                    Component.onCompleted: {
                                        var index = mapCombo.find(_mapProvider)
                                        if(index < 0) index = 0
                                        mapCombo.currentIndex = index
                                    }
                                }
                            }

                            SettingsRow {
                                label:      qsTr("Map Type")

                                QGCComboBox {
                                    id:                 mapTypeCombo
                                    Layout.fillWidth:   true
                                    model:              QGroundControl.mapEngineManager.mapTypeList(_mapProvider)
                                    onActivated: {
                                        _mapType = textAt(index)
                                        QGroundControl.settingsManager.flightMapSettings.mapType.value=textAt(index)
                                    }
                                    Component.onCompleted: {
                                        var index = mapTypeCombo.find(_mapType)
                                        if(index < 0) index = 0
                                        mapTypeCombo.currentIndex = index
                                    }
                                }
                            }

                            SettingsRow {
                                label:      qsTr("Stream GCS Position")
                                visible:    false

                                FactComboBox {
                                    Layout.fillWidth:   true
                                    fact:               _followTarget
                                    indexModel:         false
                                }
                            }

                            SettingsRow {
                                label:      qsTr("UI Scaling")
                                visible:    _appFontPointSize.visible

                                QGCButton {
                                    Layout.preferredWidth:  height
                                    Layout.preferredHeight: baseFontEdit.height * 1.5
                                    text:                   "+"
                                    onClicked: {
                                        if (_appFontPointSize.value < _appFontPointSize.max) {
                                            _appFontPointSize.value = _appFontPointSize.value + 1
                                        }
                                    }
                                }
                                QGCLabel {
                                    id:                     baseFontEdit
                                    Layout.preferredWidth:  ScreenTools.defaultFontPixelWidth * 6
                                    text:                   (QGroundControl.settingsManager.appSettings.appFontPointSize.value / ScreenTools.platformFontPointSize * 100).toFixed(0) + "%"
                                    horizontalAlignment:    Text.AlignHCenter
                                }
                                QGCButton {
                                    Layout.preferredWidth:  height
                                    Layout.preferredHeight: baseFontEdit.height * 1.5
                                    text:                   "-"
                                    onClicked: {
                                        if (_appFontPointSize.value > _appFontPointSize.min) {
                                            _appFontPointSize.value = _appFontPointSize.value - 1
                                        }
                                    }
                                }
                            }

                            SettingsRow {
                                label:      qsTr("Use Vehicle Pairing")
                                toggle:     usePairingCheck
                                visible:    usePairingCheck._usePairing.visible && QGroundControl.supportsPairing

                                FactCheckBox {
                                    id:     usePairingCheck
                                    fact:   _usePairing
                                    property Fact _usePairing: QGroundControl.settingsManager.appSettings.usePairing
                                }
                            }

                            SettingsRow {
                                label:      qsTr("Mute all audio output")
                                toggle:     audioMutedCheck
                                visible:    QGroundControl.settingsManager.appSettings.audioMuted.visible

                                FactCheckBox {
                                    id:     audioMutedCheck
                                    fact:   QGroundControl.settingsManager.appSettings.audioMuted
                                }
                            }

                            SettingsRow {
                                label:      qsTr("Check for Internet connection")
                                toggle:     checkInternetCheck
                                visible:    checkInternetCheck._checkInternet && checkInternetCheck._checkInternet.visible

                                FactCheckBox {
                                    id:     checkInternetCheck
                                    fact:   _checkInternet
                                    property Fact _checkInternet: QGroundControl.settingsManager.appSettings.checkInternet
                                }
                            }

                            SettingsRow {
                                label:      qsTr("Clear all settings on next start")
                                toggle:     clearCheck

                                QGCCheckBox {
                                    id:         clearCheck
                                    checked:    false
                                    onClicked: {
                                        checked ? clearDialog.visible = true : QGroundControl.clearDeleteAllSettingsNextBoot()
                                    }
                                    MessageDialog {
                                        id:                 clearDialog
                                        visible:            false
                                        icon:               StandardIcon.Warning
                                        standardButtons:    StandardButton.Yes | StandardButton.No
                                        title:              qsTr("Clear Settings")
                                        text:               qsTr("All saved settings will be reset the next time you start %1. Is this really what you want?").arg(QGroundControl.appName)
                                        onYes: {
                                            QGroundControl.deleteAllSettingsNextBoot()
                                            clearDialog.visible = false
                                        }
                                        onNo: {
                                            clearCheck.checked  = false
                                            clearDialog.visible = false
                                        }
                                    }
                                }
                            }

                            //-- Save path
                            SettingsRow {
                                id:         pathRow
                                label:      qsTr("Application Load/Save Path")
                                helpText:   _savePath.rawValue === "" ? qsTr("<not set>") : _savePath.value
                                visible:    _savePath.visible && !ScreenTools.isMobile

                                QGCButton {
                                    text:       qsTr("Browse")
                                    onClicked:  savePathBrowseDialog.openForLoad()
                                    QGCFileDialog {
                                        id:             savePathBrowseDialog
                                        title:          qsTr("Choose the location to save/load files")
                                        folder:         _savePath.rawValue
                                        selectExisting: true
                                        selectFolder:   true
                                        onAcceptedForLoad: _savePath.rawValue = file
                                    }
                                }
                            }
                        }
                    }

                    //-----------------------------------------------------------------
                    //-- Telemetry logs
                    Item { width: 1; height: _margins; visible: telemetryLogSectionLabel.visible }
                    QGCLabel {
                        id:         telemetryLogSectionLabel
                        text:       qsTr("Telemetry Logs from Vehicle")
                        font.bold:  true
                        visible:    telemetryRect.visible
                    }
                    Rectangle { Layout.fillWidth: true; height: 1; color: qgcPal.text; visible: telemetryLogSectionLabel.visible }
                    Rectangle {
                        id:                     telemetryRect
                        Layout.fillWidth:       true
                        Layout.preferredHeight: loggingCol.height + (_margins * 2)
                        color:                  qgcPal.windowShade
                        radius:                 settingsColumn._panelRadius
                        visible:                promptSaveLog._telemetrySave.visible || logIfNotArmed._telemetrySaveNotArmed.visible || promptSaveCsv._saveCsvTelemetry.visible

                        ColumnLayout {
                            id:                 loggingCol
                            anchors.margins:    _margins
                            anchors.top:        parent.top
                            anchors.left:       parent.left
                            anchors.right:      parent.right
                            spacing:            0

                            SettingsRow {
                                label:          qsTr("Save log after each flight")
                                toggle:         promptSaveLog
                                showDivider:    false
                                visible:        promptSaveLog._telemetrySave.visible

                                FactCheckBox {
                                    id:         promptSaveLog
                                    fact:       _telemetrySave
                                    enabled:    !_disableAllDataPersistence
                                    property Fact _telemetrySave: QGroundControl.settingsManager.appSettings.telemetrySave
                                }
                            }

                            SettingsRow {
                                label:      qsTr("Save logs even if vehicle was not armed")
                                toggle:     logIfNotArmed
                                visible:    logIfNotArmed._telemetrySaveNotArmed.visible

                                FactCheckBox {
                                    id:         logIfNotArmed
                                    fact:       _telemetrySaveNotArmed
                                    enabled:    promptSaveLog.checked && !_disableAllDataPersistence
                                    property Fact _telemetrySaveNotArmed: QGroundControl.settingsManager.appSettings.telemetrySaveNotArmed
                                }
                            }

                            SettingsRow {
                                label:      qsTr("Save CSV log of telemetry data")
                                toggle:     promptSaveCsv
                                visible:    promptSaveCsv._saveCsvTelemetry.visible

                                FactCheckBox {
                                    id:         promptSaveCsv
                                    fact:       _saveCsvTelemetry
                                    enabled:    !_disableAllDataPersistence
                                    property Fact _saveCsvTelemetry: QGroundControl.settingsManager.appSettings.saveCsvTelemetry
                                }
                            }
                        }
                    }

                    //-----------------------------------------------------------------
                    //-- AutoConnect
                    Item { width: 1; height: _margins; visible: autoConnectSectionLabel.visible }
                    QGCLabel {
                        id:         autoConnectSectionLabel
                        text:       qsTr("AutoConnect to aircraft")
                        font.bold:  true
                        visible:    QGroundControl.settingsManager.autoConnectSettings.visible
                    }
                    Rectangle { Layout.fillWidth: true; height: 1; color: qgcPal.text; visible: autoConnectSectionLabel.visible }
                    Rectangle {
                        Layout.fillWidth:       true
                        Layout.preferredHeight: autoConnectCol.height + (_margins * 2)
                        color:                  qgcPal.windowShade
                        radius:                 settingsColumn._panelRadius
                        visible:                autoConnectSectionLabel.visible

                        ColumnLayout {
                            id:                 autoConnectCol
                            anchors.margins:    _margins
                            anchors.top:        parent.top
                            anchors.left:       parent.left
                            anchors.right:      parent.right
                            spacing:            0

                            Repeater {
                                id:     autoConnectRepeater
                                model:  [QGroundControl.settingsManager.autoConnectSettings.autoConnectSiKRadio]

                                property var names: [ qsTr("AutoConnect") ]

                                SettingsRow {
                                    label:          autoConnectRepeater.names[index]
                                    toggle:         autoConnectCheck
                                    showDivider:    index > 0
                                    visible:        modelData.visible

                                    FactCheckBox {
                                        id:     autoConnectCheck
                                        fact:   modelData
                                    }
                                }
                            }

                            ColumnLayout {
                                Layout.fillWidth:   true
                                spacing:            0
                                visible:            !ScreenTools.isMobile
                                                    && QGroundControl.settingsManager.autoConnectSettings.autoConnectNmeaPort.visible
                                                    && QGroundControl.settingsManager.autoConnectSettings.autoConnectNmeaBaud.visible

                                SettingsRow {
                                    label: qsTr("NMEA GPS Device")

                                    QGCComboBox {
                                        id:                 nmeaPortCombo
                                        Layout.fillWidth:   true

                                        model:  ListModel {
                                        }

                                        onActivated: {
                                            if (index != -1) {
                                                QGroundControl.settingsManager.autoConnectSettings.autoConnectNmeaPort.value = textAt(index);
                                            }
                                        }
                                        Component.onCompleted: {
                                            model.append({text: gpsDisabled})
                                            model.append({text: gpsUdpPort})

                                            for (var i in QGroundControl.linkManager.serialPorts) {
                                                nmeaPortCombo.model.append({text:QGroundControl.linkManager.serialPorts[i]})
                                            }
                                            var index = nmeaPortCombo.find(QGroundControl.settingsManager.autoConnectSettings.autoConnectNmeaPort.valueString);
                                            nmeaPortCombo.currentIndex = index;
                                            if (QGroundControl.linkManager.serialPorts.length === 0) {
                                                nmeaPortCombo.model.append({text: "Serial <none available>"})
                                            }
                                        }
                                    }
                                }

                                SettingsRow {
                                    label:      qsTr("NMEA GPS Baudrate")
                                    visible:    nmeaPortCombo.currentText !== gpsUdpPort && nmeaPortCombo.currentText !== gpsDisabled

                                    QGCComboBox {
                                        id:                 nmeaBaudCombo
                                        Layout.fillWidth:   true
                                        model:              [4800, 9600, 19200, 38400, 57600, 115200]

                                        onActivated: {
                                            if (index != -1) {
                                                QGroundControl.settingsManager.autoConnectSettings.autoConnectNmeaBaud.value = textAt(index);
                                            }
                                        }
                                        Component.onCompleted: {
                                            var index = nmeaBaudCombo.find(QGroundControl.settingsManager.autoConnectSettings.autoConnectNmeaBaud.valueString);
                                            nmeaBaudCombo.currentIndex = index;
                                        }
                                    }
                                }

                                SettingsRow {
                                    label:      qsTr("NMEA stream UDP port")
                                    visible:    nmeaPortCombo.currentText === gpsUdpPort

                                    FactTextField {
                                        Layout.fillWidth:   true
                                        fact:               QGroundControl.settingsManager.autoConnectSettings.nmeaUdpPort
                                    }
                                }
                            }
                        }
                    }
                    Item { width: 1; height: _margins; visible: rtkSectionLabel.visible }
                    QGCLabel {
                        id:         rtkSectionLabel
                        text:       qsTr("RTK GPS")
                        visible:    false
                    }
                    Rectangle {
                        Layout.preferredHeight: rtkGrid.height + (_margins * 2)
                        Layout.preferredWidth:  rtkGrid.width + (_margins * 2)
                        color:                  qgcPal.windowShade
                        visible:                rtkSectionLabel.visible
                        Layout.fillWidth:       true

                        GridLayout {
                            id:                         rtkGrid
                            anchors.topMargin:          _margins
                            anchors.top:                parent.top
                            Layout.fillWidth:           true
                            anchors.horizontalCenter:   parent.horizontalCenter
                            columns:                    3

                            property var  rtkSettings:      QGroundControl.settingsManager.rtkSettings
                            property bool useFixedPosition: rtkSettings.useFixedBasePosition.rawValue
                            property real firstColWidth:    ScreenTools.defaultFontPixelWidth * 3

                            QGCRadioButton {
                                text:               qsTr("Perform Survey-In")
                                visible:            rtkGrid.rtkSettings.useFixedBasePosition.visible
                                checked:            rtkGrid.rtkSettings.useFixedBasePosition.value === false
                                Layout.columnSpan:  3
                                onClicked:          rtkGrid.rtkSettings.useFixedBasePosition.value = false
                            }

                            Item { width: rtkGrid.firstColWidth; height: 1 }
                            QGCLabel {
                                text:               rtkGrid.rtkSettings.surveyInAccuracyLimit.shortDescription
                                visible:            rtkGrid.rtkSettings.surveyInAccuracyLimit.visible
                                enabled:            !rtkGrid.useFixedPosition
                            }
                            FactTextField {
                                fact:               rtkGrid.rtkSettings.surveyInAccuracyLimit
                                visible:            rtkGrid.rtkSettings.surveyInAccuracyLimit.visible
                                enabled:            !rtkGrid.useFixedPosition
                                Layout.preferredWidth:  _valueFieldWidth
                            }

                            Item { width: rtkGrid.firstColWidth; height: 1 }
                            QGCLabel {
                                text:               rtkGrid.rtkSettings.surveyInMinObservationDuration.shortDescription
                                visible:            rtkGrid.rtkSettings.surveyInMinObservationDuration.visible
                                enabled:            !rtkGrid.useFixedPosition
                            }
                            FactTextField {
                                fact:               rtkGrid.rtkSettings.surveyInMinObservationDuration
                                visible:            rtkGrid.rtkSettings.surveyInMinObservationDuration.visible
                                enabled:            !rtkGrid.useFixedPosition
                                Layout.preferredWidth:  _valueFieldWidth
                            }

                            QGCRadioButton {
                                text:               qsTr("Use Specified Base Position")
                                visible:            rtkGrid.rtkSettings.useFixedBasePosition.visible
                                checked:            rtkGrid.rtkSettings.useFixedBasePosition.value === true
                                onClicked:          rtkGrid.rtkSettings.useFixedBasePosition.value = true
                                Layout.columnSpan:  3
                            }

                            Item { width: rtkGrid.firstColWidth; height: 1 }
                            QGCLabel {
                                text:               rtkGrid.rtkSettings.fixedBasePositionLatitude.shortDescription
                                visible:            rtkGrid.rtkSettings.fixedBasePositionLatitude.visible
                                enabled:            rtkGrid.useFixedPosition
                            }
                            FactTextField {
                                fact:               rtkGrid.rtkSettings.fixedBasePositionLatitude
                                visible:            rtkGrid.rtkSettings.fixedBasePositionLatitude.visible
                                enabled:            rtkGrid.useFixedPosition
                                Layout.fillWidth:   true
                            }

                            Item { width: rtkGrid.firstColWidth; height: 1 }
                            QGCLabel {
                                text:               rtkGrid.rtkSettings.fixedBasePositionLongitude.shortDescription
                                visible:            rtkGrid.rtkSettings.fixedBasePositionLongitude.visible
                                enabled:            rtkGrid.useFixedPosition
                            }
                            FactTextField {
                                fact:               rtkGrid.rtkSettings.fixedBasePositionLongitude
                                visible:            rtkGrid.rtkSettings.fixedBasePositionLongitude.visible
                                enabled:            rtkGrid.useFixedPosition
                                Layout.fillWidth:   true
                            }

                            Item { width: rtkGrid.firstColWidth; height: 1 }
                            QGCLabel {
                                text:           rtkGrid.rtkSettings.fixedBasePositionAltitude.shortDescription
                                visible:        rtkGrid.rtkSettings.fixedBasePositionAltitude.visible
                                enabled:        rtkGrid.useFixedPosition
                            }
                            FactTextField {
                                fact:               rtkGrid.rtkSettings.fixedBasePositionAltitude
                                visible:            rtkGrid.rtkSettings.fixedBasePositionAltitude.visible
                                enabled:            rtkGrid.useFixedPosition
                                Layout.fillWidth:   true
                            }

                            Item { width: rtkGrid.firstColWidth; height: 1 }
                            QGCLabel {
                                text:           rtkGrid.rtkSettings.fixedBasePositionAccuracy.shortDescription
                                visible:        rtkGrid.rtkSettings.fixedBasePositionAccuracy.visible
                                enabled:        rtkGrid.useFixedPosition
                            }
                            FactTextField {
                                fact:               rtkGrid.rtkSettings.fixedBasePositionAccuracy
                                visible:            rtkGrid.rtkSettings.fixedBasePositionAccuracy.visible
                                enabled:            rtkGrid.useFixedPosition
                                Layout.fillWidth:   true
                            }

                            Item { width: rtkGrid.firstColWidth; height: 1 }
                            QGCButton {
                                text:               qsTr("Save Current Base Position")
                                enabled:            QGroundControl.gpsRtk && QGroundControl.gpsRtk.valid.value
                                Layout.columnSpan:  2
                                onClicked: {
                                    rtkGrid.rtkSettings.fixedBasePositionLatitude.rawValue =    QGroundControl.gpsRtk.currentLatitude.rawValue
                                    rtkGrid.rtkSettings.fixedBasePositionLongitude.rawValue =   QGroundControl.gpsRtk.currentLongitude.rawValue
                                    rtkGrid.rtkSettings.fixedBasePositionAltitude.rawValue =    QGroundControl.gpsRtk.currentAltitude.rawValue
                                    rtkGrid.rtkSettings.fixedBasePositionAccuracy.rawValue =    QGroundControl.gpsRtk.currentAccuracy.rawValue
                                }
                            }
                        }
                    }

                    //-----------------------------------------------------------------
                    //-- ADSB server
                    Item { width: 1; height: _margins; visible: adsbSectionLabel.visible }
                    QGCLabel {
                        id:         adsbSectionLabel
                        text:       qsTr("ADSB Server")
                        font.bold:  true
                        visible:    QGroundControl.settingsManager.adsbVehicleManagerSettings.visible
                    }
                    Rectangle { Layout.fillWidth: true; height: 1; color: qgcPal.text; visible: adsbSectionLabel.visible }
                    Rectangle {
                        Layout.fillWidth:       true
                        Layout.preferredHeight: adsbGrid.height + (_margins * 2)
                        color:                  qgcPal.windowShade
                        radius:                 settingsColumn._panelRadius
                        visible:                adsbSectionLabel.visible

                        ColumnLayout {
                            id:                 adsbGrid
                            anchors.margins:    _margins
                            anchors.top:        parent.top
                            anchors.left:       parent.left
                            anchors.right:      parent.right
                            spacing:            0

                            property var adsbSettings: QGroundControl.settingsManager.adsbVehicleManagerSettings

                            QGCLabel {
                                id:                     warningLabel
                                Layout.fillWidth:       true
                                Layout.leftMargin:      _margins
                                Layout.rightMargin:     _margins
                                Layout.bottomMargin:    _margins / 2
                                font.pointSize:         ScreenTools.smallFontPointSize
                                wrapMode:               Text.WordWrap
                                text:                   qsTr("Note: These setting are not meant for use with an ADSB transponder which is situated on the vehicle.")
                            }

                            SettingsRow {
                                label:      adsbGrid.adsbSettings.adsbServerConnectEnabled.shortDescription
                                toggle:     adsbConnectCheck
                                visible:    adsbGrid.adsbSettings.adsbServerConnectEnabled.visible

                                FactCheckBox {
                                    id:     adsbConnectCheck
                                    fact:   adsbGrid.adsbSettings.adsbServerConnectEnabled
                                }
                            }

                            SettingsRow {
                                label:      adsbGrid.adsbSettings.adsbServerHostAddress.shortDescription
                                visible:    adsbGrid.adsbSettings.adsbServerHostAddress.visible

                                FactTextField {
                                    Layout.fillWidth:   true
                                    fact:               adsbGrid.adsbSettings.adsbServerHostAddress
                                }
                            }

                            SettingsRow {
                                label:      adsbGrid.adsbSettings.adsbServerPort.shortDescription
                                visible:    adsbGrid.adsbSettings.adsbServerPort.visible

                                FactTextField {
                                    Layout.fillWidth:   true
                                    fact:               adsbGrid.adsbSettings.adsbServerPort
                                }
                            }
                        }
                    }

                    Item { width: 1; height: _margins; visible: brandImageSectionLabel.visible }
                    QGCLabel {
                        id:         brandImageSectionLabel
                        text:       qsTr("Brand Image")
                        visible:    QGroundControl.settingsManager.brandImageSettings.visible && !ScreenTools.isMobile
                    }
                    Rectangle {
                        Layout.preferredWidth:  brandImageGrid.width + (_margins * 2)
                        Layout.preferredHeight: brandImageGrid.height + (_margins * 2)
                        Layout.fillWidth:       true
                        color:                  qgcPal.windowShade
                        visible:                brandImageSectionLabel.visible

                        GridLayout {
                            id:                 brandImageGrid
                            anchors.margins:    _margins
                            anchors.top:        parent.top
                            anchors.left:       parent.left
                            anchors.right:      parent.right
                            columns:            3

                            QGCLabel {
                                text:           qsTr("Indoor Image")
                                visible:        _userBrandImageIndoor.visible
                            }
                            QGCTextField {
                                readOnly:           true
                                Layout.fillWidth:   true
                                text:               _userBrandImageIndoor.valueString.replace("file:///","")
                            }
                            QGCButton {
                                text:       qsTr("Browse")
                                onClicked:  userBrandImageIndoorBrowseDialog.openForLoad()
                                QGCFileDialog {
                                    id:                 userBrandImageIndoorBrowseDialog
                                    title:              qsTr("Choose custom brand image file")
                                    folder:             _userBrandImageIndoor.rawValue.replace("file:///","")
                                    selectExisting:     true
                                    selectFolder:       false
                                    onAcceptedForLoad:  _userBrandImageIndoor.rawValue = "file:///" + file
                                }
                            }

                            QGCLabel {
                                text:       qsTr("Outdoor Image")
                                visible:    _userBrandImageOutdoor.visible
                            }
                            QGCTextField {
                                readOnly:           true
                                Layout.fillWidth:   true
                                text:                _userBrandImageOutdoor.valueString.replace("file:///","")
                            }
                            QGCButton {
                                text:       qsTr("Browse")
                                onClicked:  userBrandImageOutdoorBrowseDialog.openForLoad()
                                QGCFileDialog {
                                    id:                 userBrandImageOutdoorBrowseDialog
                                    title:              qsTr("Choose custom brand image file")
                                    folder:             _userBrandImageOutdoor.rawValue.replace("file:///","")
                                    selectExisting:     true
                                    selectFolder:       false
                                    onAcceptedForLoad:  _userBrandImageOutdoor.rawValue = "file:///" + file
                                }
                            }
                            QGCButton {
                                text:               qsTr("Reset Default Brand Image")
                                Layout.columnSpan:  3
                                Layout.alignment:   Qt.AlignHCenter
                                onClicked:  {
                                    _userBrandImageIndoor.rawValue = ""
                                    _userBrandImageOutdoor.rawValue = ""
                                }
                            }
                        }
                    }

                    Item { width: 1; height: _margins }
                    QGCLabel {
                        text:               qsTr("%1 Version").arg(QGroundControl.appName)
                        Layout.alignment:   Qt.AlignHCenter
                    }
                    QGCLabel {
                        text:               QGroundControl.qgcVersion
                        Layout.alignment:   Qt.AlignHCenter
                    }
                } // settingsColumn
            }
    }
}
