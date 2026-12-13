/****************************************************************************
 *
 * (c) 2009-2020 QGROUNDCONTROL PROJECT <http://www.qgroundcontrol.org>
 *
 * QGroundControl is licensed according to the terms in the file
 * COPYING.md in the root of the source code directory.
 *
 ****************************************************************************/

import QtQuick                      2.11
import QtQuick.Controls             2.4
import QtLocation                   5.3
import QtPositioning                5.3
import QtQuick.Dialogs              1.2

import QGroundControl               1.0
import QGroundControl.Airspace      1.0
import QGroundControl.Controllers   1.0
import QGroundControl.Controls      1.0
import QGroundControl.FactSystem    1.0
import QGroundControl.FlightDisplay 1.0
import QGroundControl.FlightMap     1.0
import QGroundControl.Palette       1.0
import QGroundControl.ScreenTools   1.0
import QGroundControl.Vehicle       1.0

FlightMap {
    id:                         _root
    allowGCSLocationCenter:     true
    allowVehicleLocationCenter: !_keepVehicleCentered
    planView:                   false
    zoomLevel:                  QGroundControl.flightMapZoom
    center:                     QGroundControl.flightMapPosition

    property Item pipState: _pipState
    QGCPipState {
        id:         _pipState
        pipOverlay: _pipOverlay
        isDark:     _isFullWindowItemDark
    }

    property var    rightPanelWidth
    property var    planMasterController
    property bool   pipMode:                    false   // true: map is shown in a small pip mode
    property var    toolInsets                          // Insets for the center viewport area

    property var    _activeVehicle:             QGroundControl.multiVehicleManager.activeVehicle
    property var    _planMasterController:      planMasterController
    property var    _geoFenceController:        planMasterController.geoFenceController
    property var    _rallyPointController:      planMasterController.rallyPointController
    property var    _activeVehicleCoordinate:   _activeVehicle ? _activeVehicle.coordinate : QtPositioning.coordinate()
    property real   _toolButtonTopMargin:       parent.height - mainWindow.height + (ScreenTools.defaultFontPixelHeight / 2)
    property real   _toolsMargin:               ScreenTools.defaultFontPixelWidth * 0.75
    property bool   _airspaceEnabled:           QGroundControl.airmapSupported ? (QGroundControl.settingsManager.airMapSettings.enableAirMap.rawValue && QGroundControl.airspaceManager.connected): false
    property var    _flyViewSettings:           QGroundControl.settingsManager.flyViewSettings
    property bool   _keepMapCenteredOnVehicle:  _flyViewSettings.keepMapCenteredOnVehicle.rawValue

    property bool   _disableVehicleTracking:    false
    property bool   _keepVehicleCentered:       pipMode ? true : false
    property bool   _saveZoomLevelSetting:      true

    function updateAirspace(reset) {
        if(_airspaceEnabled) {
            var coordinateNW = _root.toCoordinate(Qt.point(0,0), false /* clipToViewPort */)
            var coordinateSE = _root.toCoordinate(Qt.point(width,height), false /* clipToViewPort */)
            if(coordinateNW.isValid && coordinateSE.isValid) {
                QGroundControl.airspaceManager.setROI(coordinateNW, coordinateSE, false /*planView*/, reset)
            }
        }
    }

    function _adjustMapZoomForPipMode() {
        _saveZoomLevelSetting = false
        if (pipMode) {
            if (QGroundControl.flightMapZoom > 3) {
                zoomLevel = QGroundControl.flightMapZoom - 3
            }
        } else {
            zoomLevel = QGroundControl.flightMapZoom
        }
        _saveZoomLevelSetting = true
    }

    onPipModeChanged: _adjustMapZoomForPipMode()

    onVisibleChanged: {
        if (visible) {
            // Synchronize center position with Plan View
            center = QGroundControl.flightMapPosition
        }
    }

    onZoomLevelChanged: {
        if (_saveZoomLevelSetting) {
            QGroundControl.flightMapZoom = zoomLevel
            updateAirspace(false)
        }
    }
    onCenterChanged: {
        QGroundControl.flightMapPosition = center
        updateAirspace(false)
    }

    on_AirspaceEnabledChanged: {
        updateAirspace(true)
    }

    // We track whether the user has panned or not to correctly handle automatic map positioning
    Connections {
        target: gesture

        function onPanStarted() {       _disableVehicleTracking = true }
        function onFlickStarted() {     _disableVehicleTracking = true }
        function onPanFinished() {      panRecenterTimer.restart() }
        function onFlickFinished() {    panRecenterTimer.restart() }
    }

    function pointInRect(point, rect) {
        return point.x > rect.x &&
                point.x < rect.x + rect.width &&
                point.y > rect.y &&
                point.y < rect.y + rect.height;
    }

    property real _animatedLatitudeStart
    property real _animatedLatitudeStop
    property real _animatedLongitudeStart
    property real _animatedLongitudeStop
    property real animatedLatitude
    property real animatedLongitude

    onAnimatedLatitudeChanged: _root.center = QtPositioning.coordinate(animatedLatitude, animatedLongitude)
    onAnimatedLongitudeChanged: _root.center = QtPositioning.coordinate(animatedLatitude, animatedLongitude)

    NumberAnimation on animatedLatitude { id: animateLat; from: _animatedLatitudeStart; to: _animatedLatitudeStop; duration: 1000 }
    NumberAnimation on animatedLongitude { id: animateLong; from: _animatedLongitudeStart; to: _animatedLongitudeStop; duration: 1000 }

    function animatedMapRecenter(fromCoord, toCoord) {
        _animatedLatitudeStart = fromCoord.latitude
        _animatedLongitudeStart = fromCoord.longitude
        _animatedLatitudeStop = toCoord.latitude
        _animatedLongitudeStop = toCoord.longitude
        animateLat.start()
        animateLong.start()
    }

    function _insetRect() {
        return Qt.rect(toolInsets.leftEdgeCenterInset,
                       toolInsets.topEdgeCenterInset,
                       _root.width - toolInsets.leftEdgeCenterInset - toolInsets.rightEdgeCenterInset,
                       _root.height - toolInsets.topEdgeCenterInset - toolInsets.bottomEdgeCenterInset)
    }

    function recenterNeeded() {
        var vehiclePoint = _root.fromCoordinate(_activeVehicleCoordinate, false /* clipToViewport */)
        var insetRect = _insetRect()
        return !pointInRect(vehiclePoint, insetRect)
    }

    function updateMapToVehiclePosition() {
        if (animateLat.running || animateLong.running) {
            return
        }
        // We let FlightMap handle first vehicle position
        if (!_keepMapCenteredOnVehicle && firstVehiclePositionReceived && _activeVehicleCoordinate.isValid && !_disableVehicleTracking) {
            if (_keepVehicleCentered) {
              animatedMapRecenter(_root.center, _activeVehicleCoordinate)
            } else {
                if (firstVehiclePositionReceived && recenterNeeded()) {
                    // Move the map such that the vehicle is centered within the inset area
                    var vehiclePoint = _root.fromCoordinate(_activeVehicleCoordinate, false /* clipToViewport */)
                    var insetRect = _insetRect()
                    var centerInsetPoint = Qt.point(insetRect.x + insetRect.width / 2, insetRect.y + insetRect.height / 2)
                    var centerOffset = Qt.point((_root.width / 2) - centerInsetPoint.x, (_root.height / 2) - centerInsetPoint.y)
                    var vehicleOffsetPoint = Qt.point(vehiclePoint.x + centerOffset.x, vehiclePoint.y + centerOffset.y)
                    var vehicleOffsetCoord = _root.toCoordinate(vehicleOffsetPoint, false /* clipToViewport */)
                    animatedMapRecenter(_root.center, _activeVehicleCoordinate)
                }
            }
        }
    }

    on_ActiveVehicleCoordinateChanged: {
        if (_keepMapCenteredOnVehicle && _activeVehicleCoordinate.isValid && !_disableVehicleTracking) {
            _root.center = _activeVehicleCoordinate
        }
    }

    Timer {
        id:         panRecenterTimer
        interval:   10000
        running:    false
        onTriggered: {
            _disableVehicleTracking = false
            updateMapToVehiclePosition()
        }
    }

    Timer {
        interval:       500
        running:        true
        repeat:         true
        onTriggered:    updateMapToVehiclePosition()
    }

    QGCMapPalette { id: mapPal; lightColors: isSatelliteMap }

    Connections {
        target:                 _missionController
        ignoreUnknownSignals:   true
        function onNewItemsFromVehicle() {
            var visualItems = _missionController.visualItems
            if (visualItems && visualItems.count !== 1) {
                mapFitFunctions.fitMapViewportToMissionItems()
                firstVehiclePositionReceived = true
            }
        }
    }

    MapFitFunctions {
        id:                         mapFitFunctions // The name for this id cannot be changed without breaking references outside of this code. Beware!
        map:                        _root
        usePlannedHomePosition:     false
        planMasterController:       _planMasterController
    }

    ObstacleDistanceOverlayMap {
        id: obstacleDistance
        showText: !pipMode
    }

    // Add trajectory lines to the map
    MapPolyline {
        id:         trajectoryPolyline
        line.width: 1.5
        line.color: "red"
        z:          QGroundControl.zOrderTrajectoryLines
        visible:    !pipMode

        Connections {
            target:                 QGroundControl.multiVehicleManager
            function onActiveVehicleChanged(activeVehicle) {
                trajectoryPolyline.path = _activeVehicle ? _activeVehicle.trajectoryPoints.list() : []
            }
        }

        Connections {
            target:                 _activeVehicle ? _activeVehicle.trajectoryPoints : null
            onPointAdded:           trajectoryPolyline.addCoordinate(coordinate)
            onUpdateLastPoint:      trajectoryPolyline.replaceCoordinate(trajectoryPolyline.pathLength() - 1, coordinate)
            onPointsCleared:        trajectoryPolyline.path = []
            onPointsRemovedFromStart: {
                for (var i = 0; i < count; i++) {
                    trajectoryPolyline.removeCoordinate(0)
                }
            }
            onUpdateFirstPoint:     trajectoryPolyline.replaceCoordinate(0, coordinate)
        }
    }

    // Add the vehicles to the map
    MapItemView {
        model: QGroundControl.multiVehicleManager.vehicles
        delegate: VehicleMapItem {
            vehicle:        object
            coordinate:     object.coordinate
            map:            _root
            size:           pipMode ? ScreenTools.defaultFontPixelHeight : ScreenTools.defaultFontPixelHeight * 3
            z:              QGroundControl.zOrderVehicles
        }
    }
    // Add ADSB vehicles to the map
    MapItemView {
        model: QGroundControl.adsbVehicleManager.adsbVehicles
        delegate: VehicleMapItem {
            coordinate:     object.coordinate
            altitude:       object.altitude
            callsign:       object.callsign
            heading:        object.heading
            alert:          object.alert
            map:            _root
            z:              QGroundControl.zOrderVehicles
        }
    }

    // Add the items associated with each vehicles flight plan to the map
    Repeater {
        model: QGroundControl.multiVehicleManager.vehicles

        PlanMapItems {
            map:                    _root
            largeMapView:           !pipMode
            planMasterController:   masterController
            vehicle:                _vehicle

            property var _vehicle: object

            PlanMasterController {
                id: masterController
                Component.onCompleted: startStaticActiveVehicle(object)
            }
        }
    }

    MapItemView {
        model: pipMode ? undefined : _missionController.directionArrows

        delegate: MapLineArrow {
            fromCoord:      object ? object.coordinate1 : undefined
            toCoord:        object ? object.coordinate2 : undefined
            arrowPosition:  2
            z:              QGroundControl.zOrderWaypointLines
        }
    }

    // Allow custom builds to add map items
    CustomMapItems {
        map:            _root
        largeMapView:   !pipMode
    }

    GeoFenceMapVisuals {
        map:                    _root
        myGeoFenceController:   _geoFenceController
        interactive:            false
        planView:               false
        homePosition:           _activeVehicle && _activeVehicle.homePosition.isValid ? _activeVehicle.homePosition :  QtPositioning.coordinate()
    }

    // Rally points on map
    MapItemView {
        model: _rallyPointController.points

        delegate: MapQuickItem {
            id:             itemIndicator
            anchorPoint.x:  sourceItem.anchorPointX
            anchorPoint.y:  sourceItem.anchorPointY
            coordinate:     object.coordinate
            z:              QGroundControl.zOrderMapItems

            sourceItem: MissionItemIndexLabel {
                id:         itemIndexLabel
                label:      qsTr("R", "rally point map item label")
            }
        }
    }

    // Camera trigger points: small dots above the flight path trail, below the vehicle and mission items
    MapItemView {
        model:      _activeVehicle ? _activeVehicle.cameraTriggerPoints : 0
        visible:    QGroundControl.settingsManager.flyViewSettings.showPhotoMarkers.rawValue

        delegate: CameraTriggerIndicator {
            coordinate:     object.coordinate
            z:              QGroundControl.zOrderTrajectoryLines + 0.5
        }
    }
    // Trillium: direction indicator on the vehicle. A fixed-size wedge (on screen) pointing where the camera looks
    // relative to the aircraft (heading + gimbal pan), as wide as the camera's horizontal field of view. Rotated like
    // the vehicle icon (heading only, no map bearing), so the two always agree.
    property var    _trillium:          QGroundControl.videoManager.trilliumGimbal
    property bool   _trilliumIndicator: _trillium && _activeVehicle ? (_trillium.present && _trillium.telemetryValid && _activeVehicleCoordinate.isValid) : false

    MapQuickItem {
        visible:        _trilliumIndicator
        z:              QGroundControl.zOrderMapItems
        coordinate:     _activeVehicleCoordinate
        anchorPoint.x:  trilliumWedgeItem.width / 2
        anchorPoint.y:  trilliumWedgeItem.height / 2

        // Same pattern as the vehicle icon (VehicleMapItem): a fixed container placed on the vehicle, the drawing
        // rotated inside it about its centre (rotating the source item itself moves it off the vehicle).
        sourceItem: Item {
            id:         trilliumWedgeItem
            width:      Math.round(ScreenTools.defaultFontPixelHeight * 14)
            height:     width

            Canvas {
                id:         trilliumWedge
                anchors.fill: parent
                transform: Rotation {
                    origin.x:   trilliumWedge.width / 2
                    origin.y:   trilliumWedge.height / 2
                    angle:      _trilliumIndicator ? (_activeVehicle.heading.rawValue + _trillium.pan) : 0
                }

                property real _halfFov: _trillium ? Math.min(80, Math.max(1, _trillium.hfov / 2)) : 10
                on_HalfFovChanged:      requestPaint()

                onPaint: {
                    var ctx = getContext("2d")
                    var c = width / 2
                    var r = width / 2 - 2
                    var a0 = (-90 - _halfFov) * Math.PI / 180
                    var a1 = (-90 + _halfFov) * Math.PI / 180
                    ctx.reset()
                    // Fill fading out with distance from the vehicle
                    var g = ctx.createRadialGradient(c, c, 0, c, c, r)
                    g.addColorStop(0, Qt.rgba(0.53, 0.81, 0.98, 0.55))   // light blue
                    g.addColorStop(1, Qt.rgba(0.53, 0.81, 0.98, 0.08))
                    ctx.beginPath()
                    ctx.moveTo(c, c)
                    ctx.arc(c, c, r, a0, a1, false)
                    ctx.closePath()
                    ctx.fillStyle = g
                    ctx.fill()
                    ctx.lineWidth = 2
                    ctx.strokeStyle = Qt.rgba(0.53, 0.81, 0.98, 0.9)
                    ctx.stroke()
                }
            }
        }
    }

    property bool inGotoFlightMode: _activeVehicle ? _activeVehicle.flightMode === _activeVehicle.gotoFlightMode : false
    MapQuickItem {
        id:             activeGoToLocation
        visible:        inGotoFlightMode
        z:              QGroundControl.zOrderMapItems
        anchorPoint.x:  sourceItem.anchorPointX
        anchorPoint.y:  sourceItem.anchorPointY
        sourceItem: MissionItemIndexLabel {
            checked:    true
            index:      -1
            label:      qsTr("T", "Target location")
        }

        Connections {
            target: globals.activeVehicle
            function onTargetPositionChanged(){
                if (inGotoFlightMode){
                    activeGoToLocation.coordinate = _activeVehicle.targetPosition;
                    activeGoToLocation.visible = true
                }
                else{activeGoToLocation.coordinate = _activeVehicle.targetPosition;
                    activeGoToLocation.visible = false}
        }
        }
        Connections {
            target: QGroundControl.multiVehicleManager
            function onActiveVehicleChanged(activeVehicle) {
                if (!activeVehicle) {
                    activeGoToLocation.visible = false
                }
            }
        }
    }
    MapQuickItem {
        id:             gotoCoordinateItem
        visible:        false
        z:              QGroundControl.zOrderMapItems
    }

    // GoTo Location visuals
    MapQuickItem {
        id:             gotoLocationItem
        visible:        false
        z:              QGroundControl.zOrderMapItems
        anchorPoint.x:  sourceItem.anchorPointX
        anchorPoint.y:  sourceItem.anchorPointY
        sourceItem: MissionItemIndexLabel {
            checked:    true
            index:      -1
            label:      qsTr("fly here", "fly to location waypoint")
        }

        Connections {
            target: QGroundControl.multiVehicleManager
            function onActiveVehicleChanged(activeVehicle) {
                if (!activeVehicle) {
                    gotoLocationItem.visible = false
                }
            }
        }

        function show(coord) {
            gotoLocationItem.coordinate = coord
            gotoLocationItem.visible = true
        }

        function hide() {
            gotoLocationItem.visible = false
        }

        function actionConfirmed() {
            hide()
        }

        function actionCancelled() {
            hide()
        }
    }

    Component {
        id: specifyFlyToCoordinateDialog
        EditPositionDialog {
            coordinate:    gotoCoordinateItem.coordinate
            onCoordinateChanged:    { gotoCoordinateItem.coordinate = coordinate
                gotoLocationItem.show(gotoCoordinateItem.coordinate)
                globals.guidedControllerFlyView.confirmAction(globals.guidedControllerFlyView.actionGoto, gotoCoordinateItem.coordinate, gotoLocationItem)
            }
        }
    }

    Component {
        id: specifyGimbalPositionDialog
        EditPositionDialog {
            coordinate:    roiItem.coordinate
            onCoordinateChanged:    { roiItem.coordinate = coordinate
                roiItem.show(roiItem.coordinate)
                globals.guidedControllerFlyView.confirmAction(globals.guidedControllerFlyView.actionGimbalROI, roiItem.coordinate, roiItem)
                roiItem.show(roiItem.coordinate)
            }
        }
    }


    MapQuickItem {
        id:             roiItem
        visible:        true
        z:              QGroundControl.zOrderMapItems
        anchorPoint.x:  sourceItem.anchorPointX
        anchorPoint.y:  sourceItem.anchorPointY
        sourceItem: MissionItemIndexLabel {
            checked:    true
            index:      -1
            label:      qsTr("ROI", "point camera here")
        }

        function show(coord) {
            roiItem.coordinate = coord
            roiItem.visible = true
        }

        function hide() {
            roiItem.visible = false
        }

        function actionConfirmed() {
            // We leave the indicator visible. The handling for onInGuidedModeChanged will hide it.
        }

        function actionCancelled() {
            hide()
        }
    }

    // WP_LOITER_RAD of the active vehicle (negative = counter-clockwise), so the Change Radius editor starts from what
    // the aircraft is actually flying. FactPanelController binds to the active vehicle when created, so the Loader
    // recreates it per vehicle once its parameters are ready.
    property var _loiterRadFact: null

    Loader {
        active: false

        property var  _vehicle:     _activeVehicle
        property bool _paramsReady: _vehicle ? _vehicle.parameterManager.parametersReady : false

        function _reload() {
            _root._loiterRadFact = null
            active = false
            active = _vehicle && _paramsReady
        }
        on_VehicleChanged:      _reload()
        on_ParamsReadyChanged:  _reload()
        Component.onCompleted:  _reload()

        sourceComponent: Item {
            FactPanelController { id: loiterRadController }
            Component.onCompleted: {
                _root._loiterRadFact = loiterRadController.parameterExists(-1, "WP_LOITER_RAD") ?
                            loiterRadController.getParameterFact(-1, "WP_LOITER_RAD", false) : null
            }
        }
    }

    // Orbit editing visuals
    QGCMapCircleVisuals {
        id:             orbitMapCircle
        mapControl:     parent
        mapCircle:      _mapCircle
        visible:        false
        centerDragHandleVisible: false
        showRadiusLabel:         true
        property alias center:              _mapCircle.center
        property alias clockwiseRotation:   _mapCircle.clockwiseRotation
        readonly property real defaultRadius: 100
        property alias radius:            _mapCircle.radius

        Connections {
            target: QGroundControl.multiVehicleManager
            function onActiveVehicleChanged(activeVehicle) {
                if (!activeVehicle) {
                    //orbitMapCircle.visible = false
                }
            }
        }

        // Start from the aircraft's current loiter radius and direction (WP_LOITER_RAD, negative = CCW), or the
        // default if it isn't available
        function _loadCurrentRadius() {
            var loiterRad = _loiterRadFact ? _loiterRadFact.rawValue : 0
            if (isNaN(loiterRad) || loiterRad === 0) {
                _mapCircle.radius.rawValue = defaultRadius
                _mapCircle.clockwiseRotation = true
            } else {
                _mapCircle.radius.rawValue = Math.abs(loiterRad)
                _mapCircle.clockwiseRotation = loiterRad > 0
            }
        }

        function show(coord) {
            _loadCurrentRadius()
            orbitMapCircle.center = activeGoToLocation.coordinate
            orbitMapCircle.visible = true
        }

        function showCurrent(){
            _loadCurrentRadius()
            orbitMapCircle.center = activeGoToLocation.coordinate
            orbitMapCircle.visible = true
        }

        function hide() {
            orbitMapCircle.visible = false
        }

        function actionConfirmed() {
           orbitMapCircle.visible = false
        }

        function actionCancelled() {
            hide()
        }

        function radius2() {
            return _mapCircle.radius.rawValue
        }

        Component.onCompleted: globals.guidedControllerFlyView.orbitMapCircle = orbitMapCircle

        QGCMapCircle {
            id:                 _mapCircle
            interactive:        true
            radius.rawValue:    100
            showRotation:       true
            clockwiseRotation:  true
        }
    }

    // ROI Location visuals
    MapQuickItem {
        id:             roiLocationItem
        visible:        _activeVehicle && _activeVehicle.isROIEnabled
        z:              QGroundControl.zOrderMapItems
        anchorPoint.x:  sourceItem.anchorPointX
        anchorPoint.y:  sourceItem.anchorPointY
        sourceItem: MissionItemIndexLabel {
            checked:    true
            index:      -1
            label:      qsTr("ROI here", "Make this a Region Of Interest")
        }

        //-- Visibilty controlled by actual state
        function show(coord) {
            roiLocationItem.coordinate = coord
        }

        function hide() {
        }

        function actionConfirmed() {
        }

        function actionCancelled() {
        }
    }

    // Orbit telemetry visuals
    QGCMapCircleVisuals {
        id:             orbitTelemetryCircle
        mapControl:     parent
        mapCircle:      _activeVehicle ? _activeVehicle.orbitMapCircle : null
        visible:        _activeVehicle ? _activeVehicle.orbitActive : false
    }

    MapQuickItem {
        id:             orbitCenterIndicator
        anchorPoint.x:  sourceItem.anchorPointX
        anchorPoint.y:  sourceItem.anchorPointY
        coordinate:     _activeVehicle ? _activeVehicle.orbitMapCircle.center : QtPositioning.coordinate()
        visible:        orbitTelemetryCircle.visible

        sourceItem: MissionItemIndexLabel {
            checked:    true
            index:      -1
            label:      qsTr("Orbit", "Orbit waypoint")
        }
    }

    // Handle guided mode clicks
    MouseArea {
        anchors.fill: parent

        QGCMenu {
            id: clickMenu
            property var coord
            QGCMenuItem {
                text:           qsTr("fly to location")
                visible:        globals.guidedControllerFlyView.showGotoLocation

                onTriggered: {
                    gotoLocationItem.show(clickMenu.coord)
                    globals.guidedControllerFlyView.confirmAction(globals.guidedControllerFlyView.actionGoto, clickMenu.coord, gotoLocationItem)
                }
            }
            //fly to coordinate update
            QGCMenuItem {
                text:           qsTr("fly to coordinate")
                visible:        globals.guidedControllerFlyView.showGotoLocation

                onTriggered: {
                    gotoCoordinateItem.coordinate = QtPositioning.coordinate(0,0)
                    mainWindow.showComponentDialog(specifyFlyToCoordinateDialog, qsTr("Specify Fly To Coordinate"), mainWindow.showDialogDefaultWidth, StandardButton.Close)
                }
            }
            QGCMenuItem {
                text:           qsTr("Point camera here")
                visible:        globals.guidedControllerFlyView.showGimbalROI

                onTriggered: {
                    roiItem.show(clickMenu.coord)
                    globals.guidedControllerFlyView.confirmAction(globals.guidedControllerFlyView.actionGimbalROI, clickMenu.coord, roiItem)
                    roiItem.show(clickMenu.coord)
                }

            }
            QGCMenuItem {
                text:           qsTr("Point camera at coordinate")
                visible:        globals.guidedControllerFlyView.showGimbalROI

                onTriggered: {
                    mainWindow.showComponentDialog(specifyGimbalPositionDialog, qsTr("Specify Point To Coordinate"), mainWindow.showDialogDefaultWidth, StandardButton.Close)
                }


            }

            QGCMenuItem {
                text:           qsTr("Orbit at location")
                visible:        globals.guidedControllerFlyView.showOrbit

                onTriggered: {
                    globals.guidedControllerFlyView.confirmAction(globals.guidedControllerFlyView.actionOrbit, clickMenu.coord, orbitMapCircle)
                }
            }
            QGCMenuItem {
                text:           qsTr("ROI at location")
                visible:        globals.guidedControllerFlyView.showROI

                onTriggered: {
                    roiLocationItem.show(clickMenu.coord)
                    globals.guidedControllerFlyView.confirmAction(globals.guidedControllerFlyView.actionROI, clickMenu.coord, roiLocationItem)
                    roiLocationItem.show(clickMenu.coord)
                }
            }
        }

        onClicked: {
            if ((globals.guidedControllerFlyView.showGotoLocation || globals.guidedControllerFlyView.showOrbit || globals.guidedControllerFlyView.showROI)) {

                //gotoLocationItem.hide()
                var clickCoord = _root.toCoordinate(Qt.point(mouse.x, mouse.y), false /* clipToViewPort */)
                clickMenu.coord = clickCoord
                clickMenu.popup()
            }
        }
    }

    // Airspace overlap support
    MapItemView {
        model:              _airspaceEnabled && QGroundControl.settingsManager.airMapSettings.enableAirspace && QGroundControl.airspaceManager.airspaceVisible ? QGroundControl.airspaceManager.airspaces.circles : []
        delegate: MapCircle {
            center:         object.center
            radius:         object.radius
            color:          object.color
            border.color:   object.lineColor
            border.width:   object.lineWidth
        }
    }

    MapItemView {
        model:              _airspaceEnabled && QGroundControl.settingsManager.airMapSettings.enableAirspace && QGroundControl.airspaceManager.airspaceVisible ? QGroundControl.airspaceManager.airspaces.polygons : []
        delegate: MapPolygon {
            path:           object.polygon
            color:          object.color
            border.color:   object.lineColor
            border.width:   object.lineWidth
        }
    }

    MapScale {
        id:                 mapScale
        anchors.margins:    _toolsMargin
        anchors.left:       parent.left
        anchors.top:        parent.top
        mapControl:         _root
        buttonsOnLeft:      false
        visible:            !ScreenTools.isTinyScreen && QGroundControl.corePlugin.options.flyView.showMapScale && mapControl.pipState.state === mapControl.pipState.windowState

        property real centerInset: visible ? parent.height - y : 0
    }

}
