/****************************************************************************
 *
 * (c) 2009-2020 QGROUNDCONTROL PROJECT <http://www.qgroundcontrol.org>
 *
 * QGroundControl is licensed according to the terms in the file
 * COPYING.md in the root of the source code directory.
 *
 ****************************************************************************/

import QtQuick          2.11
import QtQuick.Layouts  1.11

import QGroundControl                       1.0
import QGroundControl.Controls              1.0
import QGroundControl.MultiVehicleManager   1.0
import QGroundControl.ScreenTools           1.0
import QGroundControl.Palette               1.0
import MAVLink                              1.0

//-------------------------------------------------------------------------
//-- Battery Indicator
Item {
    id:             _root
    anchors.top:    parent.top
    anchors.bottom: parent.bottom
    width:          batteryIndicatorRow.width
    property bool showIndicator: true
    property bool reCalc: false

    property var _activeVehicle: QGroundControl.multiVehicleManager.activeVehicle


    Row {
        id:             batteryIndicatorRow
        anchors.top:    parent.top
        anchors.bottom: parent.bottom

        Repeater {
            model: _activeVehicle ? _activeVehicle.batteries : 0

            Loader {
                anchors.top:        parent.top
                anchors.bottom:     parent.bottom
                sourceComponent:    batteryVisual

                property var battery: object
            }
        }
    }
    MouseArea {
        anchors.fill:   parent
        onClicked: {
            mainWindow.showIndicatorPopup(_root, batteryPopup)
        }
    }

    Component {
        id: batteryVisual

        Row {
            anchors.top:    parent.top
            anchors.bottom: parent.bottom

            // Charge estimate for this battery, taken once from the voltage with this aircraft's pack (E400: 8 cells
            // 16 Ah, E455: 12 cells 30 Ah, set by CustomAutoPilotPlugin when parameters are ready). It used to be taken on
            // the first voltage, usually before parameters had loaded, so with the E400 defaults, and the correction
            // after that didn't always happen. -5 = no estimate yet.
            property real mahRemaining: -5
            // The autopilot's mAh consumed (counted from its boot) at the moment of the estimate. Only what is used after
            // the estimate is subtracted: the voltage already reflects what was used before it, so subtracting all of
            // mAh consumed counted that charge twice whenever QGC connected after the aircraft had been drawing current.
            property real mahConsumedAtEstimate: 0
            property real _lastMahConsumed:      NaN    // to spot the autopilot rebooting (mAh consumed goes back down)
            property real _cells:       _activeVehicle ? _activeVehicle.batteryCells : 0
            property real _capacity:    _activeVehicle ? _activeVehicle.batteryMAH : 0
            property bool _paramsReady: _activeVehicle ? _activeVehicle.parameterManager.parametersReady : false

            on_CellsChanged:        { mahRemaining = -5; _estimate() }
            on_CapacityChanged:     { mahRemaining = -5; _estimate() }
            on_ParamsReadyChanged:  _estimate()
            Component.onCompleted:  _estimate()

            Connections {
                target: battery ? battery.voltage : null
                function onRawValueChanged() { _estimate() }
            }

            Connections {
                target: battery ? battery.mahConsumed : null
                function onRawValueChanged() {
                    // mAh consumed went back down: the autopilot rebooted (e.g. battery swap), so estimate again
                    var consumed = battery.mahConsumed.rawValue
                    if (mahRemaining !== -5 && !isNaN(consumed) && !isNaN(_lastMahConsumed) && consumed < _lastMahConsumed - 1) {
                        mahRemaining = -5
                    }
                    if (!isNaN(consumed)) {
                        _lastMahConsumed = consumed
                    }
                    _estimate()
                }
            }

            function _estimate() {
                if (mahRemaining !== -5 || !_paramsReady || _cells <= 0 || _capacity <= 0 || !battery) {
                    return
                }
                var volts = battery.voltage.rawValue
                var consumed = battery.mahConsumed.rawValue
                if (isNaN(volts) || volts <= 0 || isNaN(consumed)) {
                    return
                }
                getMahRemaining(_cells, _capacity)
                mahConsumedAtEstimate = consumed
            }

            function getBatteryColor() {
                switch (battery.chargeState.rawValue) {
                case MAVLink.MAV_BATTERY_CHARGE_STATE_OK:
                    return qgcPal.text
                case MAVLink.MAV_BATTERY_CHARGE_STATE_LOW:
                    return qgcPal.colorOrange
                case MAVLink.MAV_BATTERY_CHARGE_STATE_CRITICAL:
                case MAVLink.MAV_BATTERY_CHARGE_STATE_EMERGENCY:
                case MAVLink.MAV_BATTERY_CHARGE_STATE_FAILED:
                case MAVLink.MAV_BATTERY_CHARGE_STATE_UNHEALTHY:
                    return qgcPal.colorRed
                default:
                    return qgcPal.text
                }
            }
            /*these are estimated averages determined from a 100
            minute endurance flight on the E400 used to determine the starting
            estimated capicity of the flight battery*/

            function getMahRemaining(cell1,maxMah1) {

                var mahUsed

                //array containing the volatage used for voltage to MAH conversion for SSLion batteries.
                var battStageVolt = [4.075 * cell1,3.7325 * cell1,3.5275 * cell1, 3.37 * cell1, 3 * cell1,0]
                var battStageScaler =[.3445,.2375,.1783,.2395]
                var battStageMah = [(maxMah1 * battStageScaler[0]),(maxMah1 * battStageScaler[1]),(maxMah1 * battStageScaler[2]),(maxMah1 * battStageScaler[3])]
                //full
            if (battery.voltage.rawValue > battStageVolt[0]){
                //~100% battery over this voltage
                mahUsed = 0
            }
            //stage1
            else if (battery.voltage.rawValue >= battStageVolt[1]){
            //~5512 mah in this range max
            mahUsed = battStageMah[0] * ((battStageVolt[0] - battery.voltage.rawValue) / (battStageVolt[0] - battStageVolt[1]))
            }
            //stage2
            else if (battery.voltage.rawValue >= battStageVolt[2]){
                //~3800 mah
                mahUsed = battStageMah[0] + (battStageMah[1]  * (battStageVolt[1] - battery.voltage.rawValue) / (battStageVolt[1] - battStageVolt[2]))
            }
            //stage3
            else if (battery.voltage.rawValue >= battStageVolt[3]){
              //~2854 mah left
                mahUsed = battStageMah[0] + battStageMah[1] + (battStageMah[2]  * (battStageVolt[2] - battery.voltage.rawValue) / (battStageVolt[2] - battStageVolt[3]))
            }
            //stage4
            else if (battery.voltage.rawValue >= battStageVolt[4]){
              //~3832 mah left
                mahUsed = battStageMah[0] + battStageMah[1] + battStageMah[2] + (battStageMah[3]  * (battStageVolt[3] - battery.voltage.rawValue) / (battStageVolt[3] - battStageVolt[4]))
            }
            //stage5
            else if (battery.voltage.rawValue >= 0){
              //0 mah left
                mahUsed = maxMah1
            }
            mahRemaining = maxMah1 - mahUsed
            }

            function getBatteryPercentageText() {
                //handle mod 0 case? Some weird error in here that sometimes
                //happens when connecting to plane. Makes HUD set to NAN
                if (!isNaN(battery.mahConsumed.rawValue) && mahRemaining !== -5){
                    var percent = ((mahRemaining - (battery.mahConsumed.rawValue - mahConsumedAtEstimate))  / _capacity) * 100
                    // Keep within 0-100% (it went negative once the estimate was used up) and show 0% rather than
                    // nothing for an empty pack. Whole percent, rounded down as before.
                    percent = Math.floor(Math.min(100, Math.max(0, percent)))
                    return percent.toString() + battery.percentRemaining.units
                }
                else {return ""}
            }

            QGCColoredImage {
                anchors.top:        parent.top
                anchors.bottom:     parent.bottom
                width:              height
                sourceSize.width:   width
                source:             "/qmlimages/Battery.svg"
                fillMode:           Image.PreserveAspectFit
                color:              getBatteryColor()
            }

            QGCLabel {
                text:                   getBatteryPercentageText()
                font.pointSize:         ScreenTools.mediumFontPointSize
                color:                  getBatteryColor()
                anchors.verticalCenter: parent.verticalCenter
            }
        }
    }

    Component {
        id: batteryValuesAvailableComponent

        QtObject {
            property bool functionAvailable:        battery.function.rawValue !== MAVLink.MAV_BATTERY_FUNCTION_UNKNOWN
            property bool temperatureAvailable:     !isNaN(battery.temperature.rawValue)
            property bool currentAvailable:         !isNaN(battery.current.rawValue)
            property bool mahConsumedAvailable:     !isNaN(battery.mahConsumed.rawValue)
            property bool timeRemainingAvailable:   !isNaN(battery.timeRemaining.rawValue)
            property bool chargeStateAvailable:     battery.chargeState.rawValue !== MAVLink.MAV_BATTERY_CHARGE_STATE_UNDEFINED
        }
    }

    Component {
        id: batteryPopup

        Rectangle {
            width:          mainLayout.width   + mainLayout.anchors.margins * 2
            height:         mainLayout.height  + mainLayout.anchors.margins * 2
            radius:         ScreenTools.defaultFontPixelHeight / 2
            color:          qgcPal.window
            border.color:   qgcPal.text

            ColumnLayout {
                id:                 mainLayout
                anchors.margins:    ScreenTools.defaultFontPixelWidth
                anchors.top:        parent.top
                anchors.right:      parent.right
                spacing:            ScreenTools.defaultFontPixelHeight

                QGCLabel {
                    Layout.alignment:   Qt.AlignCenter
                    text:               qsTr("Battery Status")
                    font.family:        ScreenTools.demiboldFontFamily
                }

                RowLayout {
                    spacing: ScreenTools.defaultFontPixelWidth

                    ColumnLayout {
                        Repeater {
                            model: _activeVehicle ? _activeVehicle.batteries : 0

                            ColumnLayout {
                                spacing: 0

                                property var batteryValuesAvailable: nameAvailableLoader.item

                                Loader {
                                    id:                 nameAvailableLoader
                                    sourceComponent:    batteryValuesAvailableComponent

                                    property var battery: object
                                }

                               // QGCLabel { text: qsTr("Battery %1").arg(object.id.rawValue);    visible: false }
                                //QGCLabel { text: qsTr("Charge State");                          visible: batteryValuesAvailable.chargeStateAvailable }
                               // QGCLabel { text: qsTr("Remaining");                             visible: batteryValuesAvailable.timeRemainingAvailable }
                               // QGCLabel { text: qsTr("Remaining") }
                                QGCLabel { text: qsTr("Voltage") }
                                QGCLabel { text: qsTr("Consumed");                              visible: batteryValuesAvailable.mahConsumedAvailable }
                               // QGCLabel { text: qsTr("Temperature");                           visible: batteryValuesAvailable.temperatureAvailable }
                                //QGCLabel { text: qsTr("Function");                              visible: batteryValuesAvailable.functionAvailable }
                            }
                        }
                    }

                    ColumnLayout {
                        Repeater {
                            model: _activeVehicle ? _activeVehicle.batteries : 0

                            ColumnLayout {
                                spacing: 0

                                property var batteryValuesAvailable: valueAvailableLoader.item

                                Loader {
                                    id:                 valueAvailableLoader
                                    sourceComponent:    batteryValuesAvailableComponent

                                    property var battery: object
                                }

                                //QGCLabel { text: "" }
                                //QGCLabel { text: object.chargeState.enumStringValue;                                        visible: batteryValuesAvailable.chargeStateAvailable }
                                //QGCLabel { text: object.timeRemainingStr.value;                                             visible: batteryValuesAvailable.timeRemainingAvailable }
                                //QGCLabel { text: object.percentRemaining.valueString + " " + object.percentRemaining.units }
                                QGCLabel { text: object.voltage.valueString + " " + object.voltage.units }
                                QGCLabel { text: object.mahConsumed.valueString + " " + object.mahConsumed.units;           visible: batteryValuesAvailable.mahConsumedAvailable }
                                //QGCLabel { text: object.temperature.valueString + " " + object.temperature.units;           visible: batteryValuesAvailable.temperatureAvailable }
                                //QGCLabel { text: object.function.enumStringValue;                                           visible: batteryValuesAvailable.functionAvailable }
                            }
                        }
                    }
                }
            }
        }
    }
}
