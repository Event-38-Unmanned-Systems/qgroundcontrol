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
import QtQuick.Layouts  1.11
import QtQuick.Dialogs  1.3

import QGroundControl                       1.0
import QGroundControl.Controls              1.0
import QGroundControl.Palette               1.0
import QGroundControl.MultiVehicleManager   1.0
import QGroundControl.ScreenTools           1.0
import QGroundControl.Controllers           1.0

Rectangle {
    id:     _root
    color:  qgcPal.toolbarBackground

    property int currentToolbar: flyViewToolbar

    readonly property int flyViewToolbar:   0
    readonly property int planViewToolbar:  1
    readonly property int simpleToolbar:    2

    property var    _activeVehicle:     QGroundControl.multiVehicleManager.activeVehicle
    property bool   _communicationLost: _activeVehicle ? _activeVehicle.vehicleLinkManager.communicationLost : false
    property color  _mainStatusBGColor: qgcPal.brandingPurple

    // Fly / Plan view tabs
    property real   _viewTabWidth:              ScreenTools.defaultFontPixelWidth * 9
    property real   _viewTabIconSize:           viewButtonRow.height * 0.45
    property real   _viewTabUnderlineHeight:    Math.max(3, ScreenTools.defaultFontPixelHeight * 0.18)
    property color  _viewTabDimColor:           Qt.rgba(qgcPal.text.r, qgcPal.text.g, qgcPal.text.b, 0.55)

    QGCPalette { id: qgcPal }

    /// Bottom single pixel divider
    Rectangle {
        anchors.left:   parent.left
        anchors.right:  parent.right
        anchors.bottom: parent.bottom
        height:         1
        color:          "black"
        visible:        qgcPal.globalTheme === QGCPalette.Light
    }

    Rectangle {
        anchors.fill:   viewButtonRow

        gradient: Gradient {
            orientation: Gradient.Horizontal
            GradientStop { position: 0;                                     color: _mainStatusBGColor }
            GradientStop { position: currentButton.x + currentButton.width; color: _mainStatusBGColor }
            GradientStop { position: 1;                                     color: _root.color }
        }
    }

    RowLayout {
        id:                     viewButtonRow
        anchors.bottomMargin:   1
        anchors.top:            parent.top
        anchors.bottom:         parent.bottom
        spacing:                ScreenTools.defaultFontPixelWidth / 2

        QGCToolBarButton {
            id:                     currentButton
            Layout.preferredHeight: viewButtonRow.height
            icon.source:            "/custom/img/CustomAppIcon.png"
            logo:                   true
            onClicked:              mainWindow.showToolSelectDialog()
        }


        // Fly / Plan view tabs: icon with its label underneath, the current view underlined in the text colour
        // and the other dimmed, so they read as buttons and show which screen you're on.
        Item {
            id:                     flyTab
            Layout.fillHeight:      true
            Layout.preferredWidth:  _viewTabWidth

            property bool _current: currentToolbar === flyViewToolbar
            property color _color:  _current || flyTabMouse.pressed ? qgcPal.text : _viewTabDimColor

            Column {
                anchors.centerIn:   parent
                anchors.verticalCenterOffset: -_viewTabUnderlineHeight / 2
                spacing:            ScreenTools.defaultFontPixelHeight * 0.1

                QGCColoredImage {
                    id:                         flyIcon
                    anchors.horizontalCenter:   parent.horizontalCenter
                    width:                      _viewTabIconSize
                    height:                     width
                    sourceSize.height:          height
                    fillMode:                   Image.PreserveAspectFit
                    mipmap:                     true
                    color:                      qgcPal.text
                    source:                     "/qmlimages/PaperPlane.svg"
                }
                QGCLabel {
                    anchors.horizontalCenter:   parent.horizontalCenter
                    text:                       qsTr("Fly")
                    font.pointSize:             ScreenTools.smallFontPointSize
                    color:                      flyTab._color
                }
            }

            Rectangle {
                anchors.left:   parent.left
                anchors.right:  parent.right
                anchors.bottom: parent.bottom
                height:         _viewTabUnderlineHeight
                color:          qgcPal.text
                visible:        flyTab._current
            }

            QGCMouseArea {
                id:             flyTabMouse
                anchors.fill:   parent
                onClicked:      mainWindow.showFlyView()
            }
        }

        Item {
            id:                     planTab
            Layout.fillHeight:      true
            Layout.preferredWidth:  _viewTabWidth

            property bool _current: currentToolbar === planViewToolbar
            property color _color:  _current || planTabMouse.pressed ? qgcPal.text : _viewTabDimColor

            Column {
                anchors.centerIn:   parent
                anchors.verticalCenterOffset: -_viewTabUnderlineHeight / 2
                spacing:            ScreenTools.defaultFontPixelHeight * 0.1

                // The Plan icon fills more of its frame than the Fly icon, so it's drawn a little smaller and padded
                // to the same height to keep the labels level
                Item {
                    anchors.horizontalCenter:   parent.horizontalCenter
                    width:                      _viewTabIconSize
                    height:                     _viewTabIconSize

                    QGCColoredImage {
                        id:                 planIcon
                        anchors.centerIn:   parent
                        width:              _viewTabIconSize * 0.8
                        height:             width
                        sourceSize.height:  height
                        fillMode:           Image.PreserveAspectFit
                        mipmap:             true
                        color:              qgcPal.text
                        source:             "/qmlimages/Plan.svg"
                    }
                }
                QGCLabel {
                    anchors.horizontalCenter:   parent.horizontalCenter
                    text:                       qsTr("Plan")
                    font.pointSize:             ScreenTools.smallFontPointSize
                    color:                      planTab._color
                }
            }

            Rectangle {
                anchors.left:   parent.left
                anchors.right:  parent.right
                anchors.bottom: parent.bottom
                height:         _viewTabUnderlineHeight
                color:          qgcPal.text
                visible:        planTab._current
            }

            QGCMouseArea {
                id:             planTabMouse
                anchors.fill:   parent
                onClicked:      mainWindow.showPlanView()
            }
        }

        MainStatusIndicator {
            Layout.preferredHeight: viewButtonRow.height
            visible:                currentToolbar === flyViewToolbar
        }

        QGCButton {
            id:                 disconnectButton
            text:               qsTr("Disconnect")
            onClicked:          _activeVehicle.closeVehicle()
            visible:            _activeVehicle && _communicationLost && currentToolbar === flyViewToolbar
        }
    }

    QGCFlickable {
        id:                     toolsFlickable
        // On Android, Plan's toolbar starts closer to the tabs so its Upload button fits on the small screens
        anchors.leftMargin:     currentToolbar === planViewToolbar && ScreenTools.isAndroid ?
                                    ScreenTools.defaultFontPixelWidth :
                                    ScreenTools.defaultFontPixelWidth * ScreenTools.largeFontPointRatio * 1.5
        anchors.left:           viewButtonRow.right
        anchors.bottomMargin:   1
        anchors.top:            parent.top
        anchors.bottom:         parent.bottom
        anchors.right:          parent.right
        contentWidth:           currentToolbar === flyViewToolbar ?
                                    flyIndicatorLoader.x + flyIndicatorLoader.width :
                                    planIndicatorLoader.x + planIndicatorLoader.width
        flickableDirection:     Flickable.HorizontalFlick

        // Fly indicators stay loaded and are only hidden in Plan, so the battery indicator keeps its charge estimate
        // instead of starting a new one each time you come back to Fly
        Loader {
            id:                 flyIndicatorLoader
            anchors.left:       parent.left
            anchors.top:        parent.top
            anchors.bottom:     parent.bottom
            visible:            currentToolbar === flyViewToolbar
            source:             "qrc:/toolbar/MainToolBarIndicators.qml"
        }

        Loader {
            id:                 planIndicatorLoader
            anchors.left:       parent.left
            anchors.top:        parent.top
            anchors.bottom:     parent.bottom
            source:             currentToolbar === planViewToolbar ? "qrc:/qml/PlanToolBarIndicators.qml" : ""
        }
    }

    //-------------------------------------------------------------------------
    //-- Branding Logo
    Image {
        anchors.right:          parent.right
        anchors.top:            parent.top
        anchors.bottom:         parent.bottom
        anchors.margins:        ScreenTools.defaultFontPixelHeight * 0.66
        visible:                false
        fillMode:               Image.PreserveAspectFit
        source:                 _outdoorPalette ? _brandImageOutdoor : _brandImageIndoor
        mipmap:                 true

        property bool   _outdoorPalette:        qgcPal.globalTheme === QGCPalette.Light
        property bool   _corePluginBranding:    QGroundControl.corePlugin.brandImageIndoor.length != 0
        property string _userBrandImageIndoor:  QGroundControl.settingsManager.brandImageSettings.userBrandImageIndoor.value
        property string _userBrandImageOutdoor: QGroundControl.settingsManager.brandImageSettings.userBrandImageOutdoor.value
        property bool   _userBrandingIndoor:    _userBrandImageIndoor.length != 0
        property bool   _userBrandingOutdoor:   _userBrandImageOutdoor.length != 0
        property string _brandImageIndoor:      brandImageIndoor()
        property string _brandImageOutdoor:     brandImageOutdoor()

        function brandImageIndoor() {
            if (_userBrandingIndoor) {
                return _userBrandImageIndoor
            } else {
                if (_userBrandingOutdoor) {
                    return _userBrandingOutdoor
                } else {
                    if (_corePluginBranding) {
                        return QGroundControl.corePlugin.brandImageIndoor
                    } else {
                        return _activeVehicle ? _activeVehicle.brandImageIndoor : ""
                    }
                }
            }
        }

        function brandImageOutdoor() {
            if (_userBrandingOutdoor) {
                return _userBrandingOutdoor
            } else {
                if (_userBrandingIndoor) {
                    return _userBrandingIndoor
                } else {
                    if (_corePluginBranding) {
                        return QGroundControl.corePlugin.brandImageOutdoor
                    } else {
                        return _activeVehicle ? _activeVehicle.brandImageOutdoor : ""
                    }
                }
            }
        }
    }

    // Small parameter download progress bar
    Rectangle {
        anchors.bottom: parent.bottom
        height:         _root.height * 0.05
        width:          _activeVehicle ? _activeVehicle.loadProgress * parent.width : 0
        color:          qgcPal.colorGreen
        visible:        !largeProgressBar.visible
    }

    // Large parameter download progress bar
    Rectangle {
        id:             largeProgressBar
        anchors.bottom: parent.bottom
        anchors.left:   parent.left
        anchors.right:  parent.right
        height:         parent.height
        color:          qgcPal.window
        visible:        _showLargeProgress

        property bool _initialDownloadComplete: _activeVehicle ? _activeVehicle.initialConnectComplete : true
        property bool _userHide:                false
        property bool _showLargeProgress:       !_initialDownloadComplete && !_userHide && qgcPal.globalTheme === QGCPalette.Light

        Connections {
            target:                 QGroundControl.multiVehicleManager
            function onActiveVehicleChanged(activeVehicle) { largeProgressBar._userHide = false }
        }

        Rectangle {
            anchors.top:    parent.top
            anchors.bottom: parent.bottom
            width:          _activeVehicle ? _activeVehicle.loadProgress * parent.width : 0
            color:          qgcPal.colorGreen
        }

        QGCLabel {
            anchors.centerIn:   parent
            text:               qsTr("Downloading")
            font.pointSize:     ScreenTools.largeFontPointSize
        }

        QGCLabel {
            anchors.margins:    _margin
            anchors.right:      parent.right
            anchors.bottom:     parent.bottom
            text:               qsTr("Click anywhere to hide")

            property real _margin: ScreenTools.defaultFontPixelWidth / 2
        }

        MouseArea {
            anchors.fill:   parent
            onClicked:      largeProgressBar._userHide = true
        }
    }
}
