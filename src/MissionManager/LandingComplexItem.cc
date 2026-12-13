/****************************************************************************
 *
 * (c) 2009-2020 QGROUNDCONTROL PROJECT <http://www.qgroundcontrol.org>
 *
 * QGroundControl is licensed according to the terms in the file
 * COPYING.md in the root of the source code directory.
 *
 ****************************************************************************/

#include "LandingComplexItem.h"
#include "JsonHelper.h"
#include "MissionController.h"
#include "QGCGeo.h"
#include "SimpleMissionItem.h"
#include "PlanMasterController.h"
#include "FlightPathSegment.h"
#include "TakeoffMissionItem.h"

#include <QPolygonF>

QGC_LOGGING_CATEGORY(LandingComplexItemLog, "LandingComplexItemLog")
const char* LandingComplexItem::transitionDistanceName          = "transitionDistance";
const char* LandingComplexItem::transitionAltName               = "transitionAlt";
const char* LandingComplexItem::_jsonFinalApproachCoordinateKey = "landingApproachCoordinate";
const char* LandingComplexItem::_jsonLoiterRadiusKey            = "loiterRadius";
const char* LandingComplexItem::_jsonLoiterClockwiseKey         = "loiterClockwise";
const char* LandingComplexItem::_jsonLandingCoordinateKey       = "landCoordinate";
const char* LandingComplexItem::_jsonAltitudesAreRelativeKey    = "altitudesAreRelative";
const char* LandingComplexItem::_jsonUseLoiterToAltKey          = "useLoiterToAlt";
const char* LandingComplexItem::_jsonStopTakingPhotosKey        = "stopTakingPhotos";
const char* LandingComplexItem::_jsonStopTakingVideoKey         = "stopVideoPhotos";
const char* LandingComplexItem::_jsonTerrainApproachKey         = "terrainApproach";
const char* LandingComplexItem::_jsonTransitionAltKey           = "transitionAlt";
const char* LandingComplexItem::_jsonAltTerFrameKey             = "AltFrame";
const char* LandingComplexItem::finalApproachToLandDistanceName = "LandingDistance";
const char* LandingComplexItem::landingHeadingName              = "LandingHeading";
const char* LandingComplexItem::finalApproachAltitudeName       = "FinalApproachAltitude";
const char* LandingComplexItem::loiterRadiusName                = "LoiterRadius";
const char* LandingComplexItem::loiterClockwiseName             = "LoiterClockwise";
const char* LandingComplexItem::landingAltitudeName             = "LandingAltitude";
const char* LandingComplexItem::useLoiterToAltName              = "UseLoiterToAlt";
const char* LandingComplexItem::stopTakingPhotosName            = "StopTakingPhotos";
const char* LandingComplexItem::stopTakingVideoName             = "StopTakingVideo";
const char* LandingComplexItem::terrainApproachName             = "TerrainApproach";


// Deprecated keys

// Support for separate relative alt settings for land/loiter was removed. It now only has a single
// relative alt setting stored in _jsonAltitudesAreRelativeKey.
const char* LandingComplexItem::_jsonDeprecatedLandingAltitudeRelativeKey   = "landAltitudeRelative";
const char* LandingComplexItem::_jsonDeprecatedLoiterAltitudeRelativeKey    = "loiterAltitudeRelative";

// Name changed from _jsonDeprecatedLoiterCoordinateKey to _jsonFinalApproachCoordinateKey to reflect
// the new support for using either a loiter or just a waypoint as the approach entry point.
const char* LandingComplexItem::_jsonDeprecatedLoiterCoordinateKey          = "loiterCoordinate";

LandingComplexItem::LandingComplexItem(PlanMasterController* masterController, bool flyView)
    : ComplexMissionItem        (masterController, flyView)
{
    _isIncomplete = false;

    // The following is used to compress multiple recalc calls in a row to into a single call.
    connect(this, &LandingComplexItem::_updateFlightPathSegmentsSignal, this, &LandingComplexItem::_updateFlightPathSegmentsDontCallDirectly,   Qt::QueuedConnection);
    qgcApp()->addCompressedSignal(QMetaMethod::fromSignal(&LandingComplexItem::_updateFlightPathSegmentsSignal));
}

void LandingComplexItem::_init(void)
{
    if (_masterController->controllerVehicle()->apmFirmware()) {
        // ArduPilot does not support camera commands
        stopTakingVideo()->setRawValue(false);
        stopTakingPhotos()->setRawValue(false);
    }

    // New items take their default altitude frame from the Mission Start altitude mode
    if (_missionController->globalAltitudeMode() == QGroundControlQmlGlobal::AltitudeModeTerrainFrame) {
            setLandingAltitudeMode(QGroundControlQmlGlobal::AltitudeModeTerrainFrame);
            _entryAltitudeMode = QGroundControlQmlGlobal::AltitudeModeTerrainFrame;
    }
    _updateTerrainTimer.setInterval(1000);

    terrainApproach()->setRawValue(terrainApproach()->rawDefaultValue());

    connect(landingDistance(),          &Fact::valueChanged,                                this, &LandingComplexItem::_recalcFromHeadingAndDistanceChange);
    connect(landingHeading(),           &Fact::valueChanged,                                this, &LandingComplexItem::_recalcFromHeadingAndDistanceChange);

    connect(loiterRadius(),             &Fact::valueChanged,                                this, &LandingComplexItem::_recalcFromRadiusChange);
    connect(loiterClockwise(),          &Fact::rawValueChanged,                             this, &LandingComplexItem::_recalcFromRadiusChange);

    connect(this,                       &LandingComplexItem::finalApproachCoordinateChanged,this, &LandingComplexItem::_recalcFromCoordinateChange);
    connect(this,                       &LandingComplexItem::transitionCoordinateChanged,   this, &LandingComplexItem::_recalcFromCoordinateChange);
    connect(this,                       &LandingComplexItem::landingCoordinateChanged,      this, &LandingComplexItem::_recalcFromCoordinateChange);
    connect(useLoiterToAlt(),           &Fact::rawValueChanged,                             this, &LandingComplexItem::_recalcFromCoordinateChange);
    connect(finalApproachAltitude(),    &Fact::valueChanged,                                this, &LandingComplexItem::_setDirty);
    connect(landingAltitude(),          &Fact::valueChanged,                                this, &LandingComplexItem::_setDirty);
    connect(transitionDistance(),       &Fact::valueChanged,                                this, &LandingComplexItem::_recalcFromCoordinateChange);
    connect(transitionAlt(),            &Fact::valueChanged,                                this, &LandingComplexItem::_recalcFromCoordinateChange);
    connect(landingDistance(),          &Fact::valueChanged,                                this, &LandingComplexItem::_setDirty);
    connect(landingHeading(),           &Fact::valueChanged,                                this, &LandingComplexItem::_setDirty);
    connect(loiterRadius(),             &Fact::valueChanged,                                this, &LandingComplexItem::_setDirty);
    connect(loiterClockwise(),          &Fact::valueChanged,                                this, &LandingComplexItem::_setDirty);
    connect(useLoiterToAlt(),           &Fact::valueChanged,                                this, &LandingComplexItem::_setDirty);
    connect(stopTakingPhotos(),         &Fact::valueChanged,                                this, &LandingComplexItem::_setDirty);
    connect(stopTakingVideo(),          &Fact::valueChanged,                                this, &LandingComplexItem::_setDirty);
    connect(this,                       &LandingComplexItem::finalApproachCoordinateChanged,this, &LandingComplexItem::_setDirty);
    connect(this,                       &LandingComplexItem::transitionCoordinateChanged,   this, &LandingComplexItem::_setDirty);
    connect(this,                       &LandingComplexItem::landingCoordinateChanged,      this, &LandingComplexItem::_setDirty);
    connect(this,                       &LandingComplexItem::altitudesAreRelativeChanged,   this, &LandingComplexItem::_setDirty);

    connect(stopTakingPhotos(),         &Fact::valueChanged,                                this, &LandingComplexItem::_signalLastSequenceNumberChanged);
    connect(stopTakingVideo(),          &Fact::valueChanged,                                this, &LandingComplexItem::_signalLastSequenceNumberChanged);

    connect(this,                       &LandingComplexItem::altitudesAreRelativeChanged,   this, &LandingComplexItem::_amslEntryAltChanged);
    connect(this,                       &LandingComplexItem::altitudesAreRelativeChanged,   this, &LandingComplexItem::_amslExitAltChanged);
    connect(terrainApproach(),          &Fact::valueChanged,                                this, &LandingComplexItem::_amslEntryAltChanged);
    connect(this,                       &LandingComplexItem::landingAltitudeModeChanged,    this, &LandingComplexItem::_amslEntryAltChanged);
    connect(finalApproachAltitude(),    &Fact::valueChanged,                                this, &LandingComplexItem::_amslEntryAltChanged);
    connect(landingAltitude(),          &Fact::valueChanged,                                this, &LandingComplexItem::_amslExitAltChanged);
    connect(this,                       &LandingComplexItem::amslEntryAltChanged,           this, &LandingComplexItem::maxAMSLAltitudeChanged);
    connect(this,                       &LandingComplexItem::amslExitAltChanged,            this, &LandingComplexItem::minAMSLAltitudeChanged);

    connect(this,                       &LandingComplexItem::landingCoordSetChanged,        this, &LandingComplexItem::readyForSaveStateChanged);
    connect(this,                       &LandingComplexItem::wizardModeChanged,             this, &LandingComplexItem::readyForSaveStateChanged);

    connect(this,                       &LandingComplexItem::finalApproachCoordinateChanged,this, &LandingComplexItem::complexDistanceChanged);
    connect(this,                       &LandingComplexItem::loiterTangentCoordinateChanged,this, &LandingComplexItem::complexDistanceChanged);
    connect(this,                       &LandingComplexItem::landingCoordinateChanged,      this, &LandingComplexItem::complexDistanceChanged);
    connect(this,                       &LandingComplexItem::landingAltitudeModeChanged,    this, &LandingComplexItem::_updateFlightPathSegmentsSignal);
    connect(this,                       &LandingComplexItem::loiterTangentCoordinateChanged,this, &LandingComplexItem::_updateFlightPathSegmentsSignal);
    connect(this,                       &LandingComplexItem::finalApproachCoordinateChanged,this, &LandingComplexItem::_updateFlightPathSegmentsSignal);
    connect(this,                       &LandingComplexItem::landingCoordinateChanged,      this, &LandingComplexItem::_updateFlightPathSegmentsSignal);
    connect(terrainApproach(),          &Fact::valueChanged,                                this, &LandingComplexItem::_updateFlightPathSegmentsSignal);
    connect(transitionAlt(),            &Fact::valueChanged,                                this, &LandingComplexItem::_updateFlightPathSegmentsSignal);
    connect(finalApproachAltitude(),    &Fact::valueChanged,                                this, &LandingComplexItem::_updateFlightPathSegmentsSignal);
    connect(landingAltitude(),          &Fact::valueChanged,                                this, &LandingComplexItem::_updateFlightPathSegmentsSignal);
    connect(this,                       &LandingComplexItem::altitudesAreRelativeChanged,   this, &LandingComplexItem::_updateFlightPathSegmentsSignal);
    connect(_missionController,         &MissionController::plannedHomePositionChanged,     this, &LandingComplexItem::_updateFlightPathSegmentsSignal);
    connect(this,                       &LandingComplexItem::landingAltitudeModeChanged,    this, &LandingComplexItem::_updateFlightPathSegmentsSignal);
    connect(_missionController,         &MissionController::surveyAltitudeModeChanged,     this, &LandingComplexItem::_recalcFromCoordinateChange);
    connect(terrainApproach(),          &Fact::valueChanged,                                this, &LandingComplexItem::recalcFlightPath);
    // A new loiter terrain height only changes the entry altitude, so update the mission line into the pattern in
    // place. A full rebuild of every mission line here ran on every move and made all lines disappear while dragging.
    connect(this, &LandingComplexItem::terrainAltitudeChanged2,                       this, [this]() { emit amslEntryAltChanged(amslEntryAlt()); });

    connect(finalApproachAltitude(),    &Fact::valueChanged,                                this, &LandingComplexItem::_updateFinalApproachCoodinateAltitudeFromFact);
    connect(landingAltitude(),          &Fact::valueChanged,                                this, &LandingComplexItem::_updateLandingCoodinateAltitudeFromFact);

    connect(&_updateTerrainTimer, &QTimer::timeout, this, &LandingComplexItem::_reallyUpdateTerrainAltitude2);
    connect(this, &LandingComplexItem::finalApproachCoordinateChanged, this, &LandingComplexItem::_updateTerrainAltitude2);

}

void LandingComplexItem::setLandingHeadingToTakeoffHeading()
{
    TakeoffMissionItem* takeoffMissionItem = _missionController->takeoffMissionItem();
    if (takeoffMissionItem && takeoffMissionItem->specifiesCoordinate()) {
        qreal heading = takeoffMissionItem->launchCoordinate().azimuthTo(takeoffMissionItem->coordinate());
        landingHeading()->setRawValue(heading);
    }
}

double LandingComplexItem::complexDistance(void) const
{
    return finalApproachCoordinate().distanceTo(loiterTangentCoordinate()) + loiterTangentCoordinate().distanceTo(landingCoordinate());
}

void LandingComplexItem::setLandingCoordinate(const QGeoCoordinate& coordinate)
{
    if (coordinate != _landingCoordinate) {
        _landingCoordinate = coordinate;
        if (_landingCoordSet) {
            emit exitCoordinateChanged(coordinate);
            emit landingCoordinateChanged(coordinate);
        } else {
            _ignoreRecalcSignals = true;
            emit exitCoordinateChanged(coordinate);
            emit landingCoordinateChanged(coordinate);
            _ignoreRecalcSignals = false;
            _landingCoordSet = true;
            _recalcFromHeadingAndDistanceChange();
            emit landingCoordSetChanged(true);
        }
    }
}

void LandingComplexItem::setTransitionCoordinate(const QGeoCoordinate& coordinate)
{
    if (coordinate != _transitionCoordinate) {
        _transitionCoordinate = coordinate;
        emit coordinateChanged(coordinate);
        emit transitionCoordinateChanged(coordinate);
    }
}

void LandingComplexItem::setFinalApproachCoordinate(const QGeoCoordinate& coordinate)
{
    if (coordinate != _finalApproachCoordinate) {
        _finalApproachCoordinate = coordinate;
        emit coordinateChanged(coordinate);
        emit finalApproachCoordinateChanged(coordinate);
    }
}

QPointF LandingComplexItem::_rotatePoint(const QPointF& point, const QPointF& origin, double angle)
{
    QPointF rotated;
    double radians = (M_PI / 180.0) * angle;

    rotated.setX(((point.x() - origin.x()) * cos(radians)) - ((point.y() - origin.y()) * sin(radians)) + origin.x());
    rotated.setY(((point.x() - origin.x()) * sin(radians)) + ((point.y() - origin.y()) * cos(radians)) + origin.y());

    return rotated;
}

void LandingComplexItem::_recalcFromHeadingAndDistanceChange(void)
{
    // Fixed:
    //      land
    //      heading
    //      distance
    //      radius
    // Adjusted:
    //      loiter
    //      loiter tangent
    //      glide slope 

    if (!_ignoreRecalcSignals && _landingCoordSet) {
        // These are our known values
        double radius = loiterRadius()->rawValue().toDouble();
        double landToTangentDistance = landingDistance()->rawValue().toDouble();
        double heading = landingHeading()->rawValue().toDouble();

        // Without the loiter the approach point is a waypoint, treated as a 1 m loiter like the other recalcs
        if (!useLoiterToAlt()->rawValue().toBool()) {
            radius = 1;
        }

        // Heading is from loiter to land, hence +180
        _loiterTangentCoordinate = _landingCoordinate.atDistanceAndAzimuth(landToTangentDistance, heading + 180);

        // transition coord mwrightE38
        _transitionCoordinate = _landingCoordinate.atDistanceAndAzimuth(transitionDistance()->rawValue().toDouble(), heading + 180);
        _transitionCoordinate.setAltitude(transitionAlt()->rawValue().toDouble());

        // Loiter coord is 90 degrees counter clockwise from tangent coord
        _finalApproachCoordinate = _loiterTangentCoordinate.atDistanceAndAzimuth(radius, heading - 180 + (_loiterClockwise()->rawValue().toBool() ? -90 : 90));
        _finalApproachCoordinate.setAltitude(finalApproachAltitude()->rawValue().toDouble());

        _ignoreRecalcSignals = true;
        emit loiterTangentCoordinateChanged(_loiterTangentCoordinate);
        emit finalApproachCoordinateChanged(_finalApproachCoordinate);
        emit transitionCoordinateChanged(_transitionCoordinate);
        emit coordinateChanged(_finalApproachCoordinate);
        _calcGlideSlope();
        _ignoreRecalcSignals = false;
    }
}

void LandingComplexItem::_recalcFromRadiusChange(void)
{
    // Fixed:
    //      land
    //      loiter tangent
    //      distance
    //      radius
    //      heading
    // Adjusted:
    //      loiter

    if (!_ignoreRecalcSignals) {
        // These are our known values
        double radius  = loiterRadius()->rawValue().toDouble();
        double landToTangentDistance = landingDistance()->rawValue().toDouble();
        double heading = landingHeading()->rawValue().toDouble();

        // Without the loiter the approach point is a waypoint, treated as a 1 m loiter like the other recalcs
        if (!useLoiterToAlt()->rawValue().toBool()) {
            radius = 1;
        }

        double landToLoiterDistance = _landingCoordinate.distanceTo(_finalApproachCoordinate);
        if (landToLoiterDistance < radius) {
            // Degnenerate case: Move tangent to loiter point
            _loiterTangentCoordinate = _finalApproachCoordinate;

            double heading = _landingCoordinate.azimuthTo(_loiterTangentCoordinate);

            _ignoreRecalcSignals = true;
            landingHeading()->setRawValue(heading);
            emit loiterTangentCoordinateChanged(_loiterTangentCoordinate);
            _ignoreRecalcSignals = false;
        } else {
            double landToLoiterDistance = qSqrt(qPow(radius, 2) + qPow(landToTangentDistance, 2));
            double angleLoiterToTangent = qRadiansToDegrees(qAsin(radius/landToLoiterDistance)) * (_loiterClockwise()->rawValue().toBool() ? -1 : 1);


            // transition coord mwrightE38
            _transitionCoordinate = _landingCoordinate.atDistanceAndAzimuth(transitionDistance()->rawValue().toDouble(), heading + 180 + angleLoiterToTangent);
            _transitionCoordinate.setAltitude(transitionAlt()->rawValue().toDouble());

            _finalApproachCoordinate = _landingCoordinate.atDistanceAndAzimuth(landToLoiterDistance, heading + 180 + angleLoiterToTangent);
            _finalApproachCoordinate.setAltitude(finalApproachAltitude()->rawValue().toDouble());

            _ignoreRecalcSignals = true;
            emit finalApproachCoordinateChanged(_finalApproachCoordinate);
            emit transitionCoordinateChanged(_transitionCoordinate);

            emit coordinateChanged(_finalApproachCoordinate);
            _ignoreRecalcSignals = false;
        }
    }
}

void LandingComplexItem::recalcFlightPath(void){
    emit _missionController->_recalcFlightPathSegmentsSignal();
}

void LandingComplexItem::_recalcFromCoordinateChange(void)
{
    // While loading, the facts are set one at a time and this would run part way through. Its last line clears
    // _ignoreRecalcSignals, which then let the loiter radius/direction from the file move the loiter point to the
    // default heading. _load() calls this once at the end instead.
    if (_loading) {
        return;
    }

    // Fixed:
    //      land
    //      loiter
    //      radius
    // Adjusted:
    //      loiter tangent
    //      heading
    //      distance
    //      glide slope


    if (landingDistance()->rawValue().toDouble() < landingDistance()->rawMin().toDouble()){

            // These are our known values
            double radius = loiterRadius()->rawValue().toDouble();
            double landToTangentDistance = landingDistance()->rawMin().toDouble()+1;
            double heading = landingHeading()->rawValue().toDouble();



            if (!useLoiterToAlt()->rawValue().toBool()){
                 radius = 1;
            }

            // Heading is from loiter to land, hence +180
            _loiterTangentCoordinate = _landingCoordinate.atDistanceAndAzimuth(landToTangentDistance, heading + 180);

            // transition coord mwrightE38
            _transitionCoordinate = _landingCoordinate.atDistanceAndAzimuth(transitionDistance()->rawValue().toDouble(), heading + 180);
            _transitionCoordinate.setAltitude(transitionAlt()->rawValue().toDouble());

            // Loiter coord is 90 degrees counter clockwise from tangent coord
            _finalApproachCoordinate = _loiterTangentCoordinate.atDistanceAndAzimuth(radius, heading - 180 + (_loiterClockwise()->rawValue().toBool() ? -90 : 90));
            _finalApproachCoordinate.setAltitude(finalApproachAltitude()->rawValue().toDouble());

            _ignoreRecalcSignals = true;
            landingDistance()->setRawValue(landingDistance()->rawMin().toDouble());
            emit loiterTangentCoordinateChanged(_loiterTangentCoordinate);
            emit transitionCoordinateChanged(_transitionCoordinate);
            emit finalApproachCoordinateChanged(_finalApproachCoordinate);
            emit coordinateChanged(_finalApproachCoordinate);
            _calcGlideSlope();

    }

    else if (landingDistance()->rawValue().toDouble() > landingDistance()->rawMax().toDouble()){
        // These are our known values
        double radius = loiterRadius()->rawValue().toDouble();
        double landToTangentDistance = landingDistance()->rawMax().toDouble()-1;
        double heading = landingHeading()->rawValue().toDouble();

        if (!useLoiterToAlt()->rawValue().toBool()){
             radius = 1;
        }

        // Heading is from loiter to land, hence +180
        _loiterTangentCoordinate = _landingCoordinate.atDistanceAndAzimuth(landToTangentDistance, heading + 180);

        // transition coord mwrightE38
        _transitionCoordinate = _landingCoordinate.atDistanceAndAzimuth(transitionDistance()->rawValue().toDouble(), heading + 180);
        _transitionCoordinate.setAltitude(transitionAlt()->rawValue().toDouble());

        // Loiter coord is 90 degrees counter clockwise from tangent coord
        _finalApproachCoordinate = _loiterTangentCoordinate.atDistanceAndAzimuth(radius, heading - 180 + (_loiterClockwise()->rawValue().toBool() ? -90 : 90));
        _finalApproachCoordinate.setAltitude(finalApproachAltitude()->rawValue().toDouble());

        _ignoreRecalcSignals = true;
        landingDistance()->setRawValue(landingDistance()->rawMin().toDouble());
        emit loiterTangentCoordinateChanged(_loiterTangentCoordinate);
        emit transitionCoordinateChanged(_transitionCoordinate);
        emit finalApproachCoordinateChanged(_finalApproachCoordinate);
        emit coordinateChanged(_finalApproachCoordinate);
        _calcGlideSlope();

}

    if (!_ignoreRecalcSignals && _landingCoordSet) {
        // These are our known values
        double radius = loiterRadius()->rawValue().toDouble();
        double landToLoiterDistance = _landingCoordinate.distanceTo(_finalApproachCoordinate);
        double landToLoiterHeading = _landingCoordinate.azimuthTo(_finalApproachCoordinate);

        if (!useLoiterToAlt()->rawValue().toBool()){
             radius = 1;
        }

        double landToTangentDistance;

        double loiterToTangentAngle = qRadiansToDegrees(qAsin(radius/landToLoiterDistance)) * (_loiterClockwise()->rawValue().toBool() ? 1 : -1);
        landToTangentDistance = qSqrt(qPow(landToLoiterDistance, 2) - qPow(radius, 2));

        _loiterTangentCoordinate = _landingCoordinate.atDistanceAndAzimuth(landToTangentDistance, landToLoiterHeading + loiterToTangentAngle);
        _transitionCoordinate = _landingCoordinate.atDistanceAndAzimuth(transitionDistance()->rawValue().toDouble(), landToLoiterHeading + loiterToTangentAngle);



        double heading = _loiterTangentCoordinate.azimuthTo(_landingCoordinate);

        _ignoreRecalcSignals = true;
        landingHeading()->setRawValue(heading);
        landingDistance()->setRawValue(landToTangentDistance);
        emit transitionCoordinateChanged(_transitionCoordinate);
        emit loiterTangentCoordinateChanged(_loiterTangentCoordinate);
        _calcGlideSlope();
        _ignoreRecalcSignals = false;
    }

                _ignoreRecalcSignals = false;
}

int LandingComplexItem::lastSequenceNumber(void) const
{
    // Must match appendMissionItems. Fixed items are:
    //  land start, stop photos, loiter/final approach, transition, land
    // Terrain frame adds the return altitude waypoint

    if (_landingAltMode == QGroundControlQmlGlobal::AltitudeModeTerrainFrame) {
        return _sequenceNumber + 5;
    }
    return _sequenceNumber + 4;
}

void LandingComplexItem::appendMissionItems(QList<MissionItem*>& items, QObject* missionItemParent)
{
    int seqNum = _sequenceNumber;

    // IMPORTANT NOTE: Any changes here must also be taken into account in scanForItem

    MissionItem* item = _createDoLandStartItem(seqNum++, missionItemParent);
    items.append(item);



        CameraSection::appendStopTakingPhotos(items, seqNum, missionItemParent);


    if (stopTakingVideo()->rawValue().toBool()) {
        CameraSection::appendStopTakingVideo(items, seqNum, missionItemParent);
    }

    if (_landingAltMode == QGroundControlQmlGlobal::AltitudeModeTerrainFrame){
    //create terrain item
    item = _createTerrainApproachItem(seqNum++, missionItemParent);
    items.append(item);

    }

    //create loiter item
    item = _createFinalApproachItem(seqNum++, missionItemParent);
    items.append(item);

    //create final approach point mwright
    item = _createTransitionItem(seqNum++, missionItemParent);
    items.append(item);

    item = _createLandItem(seqNum++,
                           _altitudesAreRelative,
                           _landingCoordinate.latitude(), _landingCoordinate.longitude(), landingAltitude()->rawValue().toDouble(),
                           missionItemParent);
    items.append(item);
}

void LandingComplexItem::setLandingAltitudeMode(QGroundControlQmlGlobal::AltMode altMode)
{
if (_landingAltMode != altMode) {
    _landingAltMode = altMode;
    _entryAltitudeMode = altMode;
    emit _missionController->_recalcFlightPathSegmentsSignal();
    emit landingAltitudeModeChanged();
    emit lastSequenceNumberChanged(lastSequenceNumber());   // Terrain frame adds the return altitude waypoint
}
}


QGroundControlQmlGlobal::AltMode LandingComplexItem::landingAltitudeMode(void)
{
return _landingAltMode;
}

MissionItem* LandingComplexItem::_createDoLandStartItem(int seqNum, QObject* parent)
{
    return new MissionItem(seqNum,                              // sequence number
                           MAV_CMD_DO_LAND_START,               // MAV_CMD
                           _altitudesAreRelative ? MAV_FRAME_GLOBAL_RELATIVE_ALT : MAV_FRAME_GLOBAL,
                           0.0, 0.0, 0.0, 0.0,
                           _finalApproachCoordinate.latitude(),
                           _finalApproachCoordinate.longitude(),
                           0.0,   // param 1-7
                           true,                                // autoContinue
                           false,                               // isCurrentItem
                           parent);
}
MissionItem* LandingComplexItem::_createTransitionItem(int seqNum, QObject* parent)
{
        return new MissionItem(seqNum,
                               MAV_CMD_NAV_WAYPOINT,
                               _altitudesAreRelative ? MAV_FRAME_GLOBAL_RELATIVE_ALT : MAV_FRAME_GLOBAL,
                               0,               // No hold time
                               0,               // Use default acceptance radius
                               0,               // Pass through waypoint
                               qQNaN(),         // Yaw not specified
                               _transitionCoordinate.latitude(),
                               _transitionCoordinate.longitude(),
                               _transitionAlt()->rawValue().toFloat(),
                               true,            // autoContinue
                               false,           // isCurrentItem
                               parent);

}

MissionItem* LandingComplexItem::_createTerrainApproachItem(int seqNum, QObject* parent)
{
    float tempTerAlt =_terrainApproach()->rawValue().toFloat();

    if (tempTerAlt < _terrainApproach()->rawMin().toFloat()){
       tempTerAlt = _terrainApproach()->rawMin().toFloat();
    }

            return new MissionItem(seqNum,
                                   MAV_CMD_NAV_WAYPOINT,
                                   MAV_FRAME_GLOBAL_TERRAIN_ALT,
                                   0,               // No hold time
                                   0,               // Use default acceptance radius
                                   0,               // Pass through waypoint
                                   qQNaN(),         // Yaw not specified
                                   _finalApproachCoordinate.latitude(),
                                   _finalApproachCoordinate.longitude(),
                                   tempTerAlt
                                   ,
                                   true,            // autoContinue
                                   false,           // isCurrentItem
                                   parent);

}

MissionItem* LandingComplexItem::_createFinalApproachItem(int seqNum, QObject* parent)
{
    if (useLoiterToAlt()->rawValue().toBool()) {
        return new MissionItem(seqNum,
                               MAV_CMD_NAV_LOITER_TO_ALT,
                               _altitudesAreRelative ? MAV_FRAME_GLOBAL_RELATIVE_ALT : MAV_FRAME_GLOBAL,
                               1.0,             // Heading required = true
                               loiterRadius()->rawValue().toDouble() * (_loiterClockwise()->rawValue().toBool() ? 1.0 : -1.0),
                               0.0,             // param 3 - unused
                               1.0,             // Exit crosstrack - tangent of loiter to land point
                               _finalApproachCoordinate.latitude(),
                               _finalApproachCoordinate.longitude(),
                               _finalApproachAltitude()->rawValue().toFloat(),
                               true,            // autoContinue
                               false,           // isCurrentItem
                               parent);
    } else {
        return new MissionItem(seqNum,
                               MAV_CMD_NAV_WAYPOINT,
                               _altitudesAreRelative ? MAV_FRAME_GLOBAL_RELATIVE_ALT : MAV_FRAME_GLOBAL,
                               0,               // No hold time
                               0,               // Use default acceptance radius
                               0,               // Pass through waypoint
                               qQNaN(),         // Yaw not specified
                               _finalApproachCoordinate.latitude(),
                               _finalApproachCoordinate.longitude(),
                               _finalApproachAltitude()->rawValue().toFloat(),
                               true,            // autoContinue
                               false,           // isCurrentItem
                               parent);
    }
}

// Parameters the pattern sends as NaN can come back from the vehicle as 0
static bool _isNaNOrZero(double value)
{
    return qIsNaN(value) || value == 0;
}

bool LandingComplexItem::_scanForItem(QmlObjectListModel* visualItems, bool flyView, PlanMasterController* masterController, IsLandItemFunc isLandItemFunc, CreateItemFunc createItemFunc)
{
    qCDebug(LandingComplexItemLog) << "LandingComplexItem::scanForItem count" << visualItems->count();

    // A valid landing pattern is comprised of the following commands in this order at the end of the item list.
    // This must match appendMissionItems:
    //  MAV_CMD_DO_LAND_START - required
    //  MAV_CMD_DO_SET_CAM_TRIGG_DIST 0 (stop taking photos) - required
    //  MAV_CMD_VIDEO_STOP_CAPTURE (stop taking video) - optional
    //  MAV_CMD_NAV_WAYPOINT in MAV_FRAME_GLOBAL_TERRAIN_ALT (terrain frame return altitude) - optional
    //  MAV_CMD_NAV_LOITER_TO_ALT or MAV_CMD_NAV_WAYPOINT (final approach)
    //  MAV_CMD_NAV_WAYPOINT (transition)
    //  MAV_CMD_NAV_LAND or MAV_CMD_NAV_VTOL_LAND

    auto missionItemAt = [visualItems](int index) -> MissionItem* {
        if (index < 0 || index > visualItems->count() - 1) {
            return nullptr;
        }
        SimpleMissionItem* item = visualItems->value<SimpleMissionItem*>(index);
        return item ? &item->missionItem() : nullptr;
    };

    // Start looking for the commands in reverse order from the end of the list
    int scanIndex = visualItems->count() - 1;

    MissionItem* missionItemLand = missionItemAt(scanIndex--);
    if (!missionItemLand || !isLandItemFunc(*missionItemLand)) {
        return false;
    }
    MAV_FRAME landPointFrame = missionItemLand->frame();

    MissionItem* missionItemTransition = missionItemAt(scanIndex--);
    if (!missionItemTransition || missionItemTransition->command() != MAV_CMD_NAV_WAYPOINT || missionItemTransition->frame() != landPointFrame ||
            missionItemTransition->param1() != 0 || missionItemTransition->param2() != 0 || missionItemTransition->param3() != 0 ||
            !_isNaNOrZero(missionItemTransition->param4())) {
        return false;
    }

    MissionItem* missionItemFinalApproach = missionItemAt(scanIndex--);
    if (!missionItemFinalApproach || missionItemFinalApproach->frame() != landPointFrame) {
        return false;
    }
    bool useLoiterToAlt = true;
    if (missionItemFinalApproach->command() == MAV_CMD_NAV_LOITER_TO_ALT) {
        // Heading required and exit crosstrack are sent as 1, but may not be stored by the vehicle
        if ((missionItemFinalApproach->param1() != 0 && missionItemFinalApproach->param1() != 1) || missionItemFinalApproach->param3() != 0 ||
                (missionItemFinalApproach->param4() != 0 && missionItemFinalApproach->param4() != 1)) {
            return false;
        }
    } else if (missionItemFinalApproach->command() == MAV_CMD_NAV_WAYPOINT) {
        if (missionItemFinalApproach->param1() != 0 || missionItemFinalApproach->param2() != 0 || missionItemFinalApproach->param3() != 0 ||
                !_isNaNOrZero(missionItemFinalApproach->param4())) {
            return false;
        }
        useLoiterToAlt = false;
    } else {
        return false;
    }

    // Optional terrain frame return altitude waypoint, at the final approach position
    bool terrainFrame = false;
    double terrainApproachAlt = 0;
    MissionItem* missionItemTerrain = missionItemAt(scanIndex);
    if (missionItemTerrain && missionItemTerrain->command() == MAV_CMD_NAV_WAYPOINT && missionItemTerrain->frame() == MAV_FRAME_GLOBAL_TERRAIN_ALT &&
            missionItemTerrain->param1() == 0 && missionItemTerrain->param2() == 0 && missionItemTerrain->param3() == 0 &&
            _isNaNOrZero(missionItemTerrain->param4()) &&
            QGC::fuzzyCompare(missionItemTerrain->param5(), missionItemFinalApproach->param5()) &&
            QGC::fuzzyCompare(missionItemTerrain->param6(), missionItemFinalApproach->param6())) {
        terrainFrame = true;
        terrainApproachAlt = missionItemTerrain->param7();
        scanIndex--;
    }

    bool stopTakingVideo = CameraSection::scanStopTakingVideo(visualItems, scanIndex, false /* removeScannedItems */);
    if (stopTakingVideo) {
        scanIndex--;
    }

    // Stop taking photos is always sent, as the single trigger distance 0 item (see CameraSection::appendStopTakingPhotos)
    MissionItem* missionItemStopPhotos = missionItemAt(scanIndex--);
    if (!missionItemStopPhotos || missionItemStopPhotos->command() != MAV_CMD_DO_SET_CAM_TRIGG_DIST || missionItemStopPhotos->param1() != 0) {
        return false;
    }

    // DO_LAND_START is sent with the final approach position, so its frame and position aren't checked
    MissionItem* missionItemDoLandStart = missionItemAt(scanIndex);
    if (!missionItemDoLandStart || missionItemDoLandStart->command() != MAV_CMD_DO_LAND_START ||
            missionItemDoLandStart->param1() != 0 || missionItemDoLandStart->param2() != 0 || missionItemDoLandStart->param3() != 0 || missionItemDoLandStart->param4() != 0) {
        return false;
    }
    int firstItem = scanIndex;

    // We made it this far so we do have a landing pattern at the end of the mission. Stuff all the scanned
    // information into the item, then remove the scanned items from the list.

    LandingComplexItem* complexItem = createItemFunc(masterController, flyView);

    complexItem->_ignoreRecalcSignals = true;
    complexItem->_loading = true;   // Facts are set one at a time below, see _recalcFromCoordinateChange

    complexItem->_altitudesAreRelative = landPointFrame == MAV_FRAME_GLOBAL_RELATIVE_ALT;
    complexItem->setFinalApproachCoordinate(QGeoCoordinate(missionItemFinalApproach->param5(), missionItemFinalApproach->param6()));
    complexItem->finalApproachAltitude()->setRawValue(missionItemFinalApproach->param7());
    complexItem->useLoiterToAlt()->setRawValue(useLoiterToAlt);

    if (useLoiterToAlt) {
        complexItem->loiterRadius()->setRawValue(qAbs(missionItemFinalApproach->param2()));
        complexItem->loiterClockwise()->setRawValue(missionItemFinalApproach->param2() > 0);
    }

    QGeoCoordinate landingCoordinate(missionItemLand->param5(), missionItemLand->param6());
    complexItem->_landingCoordinate.setLatitude(landingCoordinate.latitude());
    complexItem->_landingCoordinate.setLongitude(landingCoordinate.longitude());
    complexItem->landingAltitude()->setRawValue(missionItemLand->param7());

    // The transition point is placed from the transition distance, so keep the downloaded distance
    QGeoCoordinate transitionCoordinate(missionItemTransition->param5(), missionItemTransition->param6());
    complexItem->transitionDistance()->setRawValue(landingCoordinate.distanceTo(transitionCoordinate));
    complexItem->transitionAlt()->setRawValue(missionItemTransition->param7());

    complexItem->setLandingAltitudeMode(terrainFrame ? QGroundControlQmlGlobal::AltitudeModeTerrainFrame : QGroundControlQmlGlobal::AltitudeModeRelative);
    if (terrainFrame) {
        complexItem->terrainApproach()->setRawValue(terrainApproachAlt);
    }

    complexItem->stopTakingPhotos()->setRawValue(true);
    complexItem->stopTakingVideo()->setRawValue(stopTakingVideo);

    complexItem->_landingCoordSet = true;

    complexItem->_loading = false;
    complexItem->_ignoreRecalcSignals = false;

    complexItem->_updateTerrainAltitude2();
    complexItem->_recalcFromCoordinateChange();
    complexItem->setDirty(false);

    while (visualItems->count() > firstItem) {
        visualItems->removeAt(firstItem)->deleteLater();
    }
    visualItems->append(complexItem);

    if (!flyView) {
        qgcApp()->showAppMessage(tr("Landing pattern rebuilt from the downloaded mission. Check it before uploading."));
    }

    return true;
}

void LandingComplexItem::applyNewAltitude(double newAltitude)
{
    finalApproachAltitude()->setRawValue(newAltitude);
}

LandingComplexItem::ReadyForSaveState LandingComplexItem::readyForSaveState(void) const
{
    return _landingCoordSet && !_wizardMode ? ReadyForSave : NotReadyForSaveData;
}

void LandingComplexItem::setDirty(bool dirty)
{
    if (_dirty != dirty) {
        _dirty = dirty;
        emit dirtyChanged(_dirty);
    }
}

void LandingComplexItem::_setDirty(void)
{
    setDirty(true);
}

void LandingComplexItem::setSequenceNumber(int sequenceNumber)
{
    if (_sequenceNumber != sequenceNumber) {
        _sequenceNumber = sequenceNumber;
        emit sequenceNumberChanged(sequenceNumber);
        emit lastSequenceNumberChanged(lastSequenceNumber());
    }
}

double LandingComplexItem::amslEntryAlt(void) const
{
    if (_landingAltMode == QGroundControlQmlGlobal::AltitudeModeTerrainFrame){
        if (qIsNaN(_terrainAltitude2)) {   // "== NAN" is never true
            return terrainApproach()->rawValue().toDouble() + (_altitudesAreRelative ? _missionController->plannedHomePosition().altitude() : 0);
        }
        return terrainApproach()->rawValue().toDouble() + _terrainAltitude2;
    }
    else{
    return finalApproachAltitude()->rawValue().toDouble() + (_altitudesAreRelative ? _missionController->plannedHomePosition().altitude() : 0);
    }
}

double LandingComplexItem::amslTransitionAlt(void)
{
    return transitionAlt()->rawValue().toDouble() + (_altitudesAreRelative ? _missionController->plannedHomePosition().altitude() : 0);

}

double LandingComplexItem::amslLoiterAlt(void)
{
    return finalApproachAltitude()->rawValue().toDouble() + (_altitudesAreRelative ? _missionController->plannedHomePosition().altitude() : 0);

}

double LandingComplexItem::amslTerrainAlt(void)
{
    return terrainApproach()->rawValue().toDouble() + _terrainAltitude2;

}

double LandingComplexItem::amslExitAlt(void) const
{
    return landingAltitude()->rawValue().toDouble() + (_altitudesAreRelative ? _missionController->plannedHomePosition().altitude() : 0);

}

void LandingComplexItem::_signalLastSequenceNumberChanged(void)
{
    emit lastSequenceNumberChanged(lastSequenceNumber());
}

void LandingComplexItem::_updateFinalApproachCoodinateAltitudeFromFact(void)
{
    _finalApproachCoordinate.setAltitude(finalApproachAltitude()->rawValue().toDouble());
    emit finalApproachCoordinateChanged(_finalApproachCoordinate);
    emit coordinateChanged(_finalApproachCoordinate);
}

void LandingComplexItem::_updateLandingCoodinateAltitudeFromFact(void)
{
    _landingCoordinate.setAltitude(landingAltitude()->rawValue().toDouble());
    emit landingCoordinateChanged(_landingCoordinate);
}

double LandingComplexItem::greatestDistanceTo(const QGeoCoordinate &other) const
{
    return qMax(_finalApproachCoordinate.distanceTo(other),_landingCoordinate.distanceTo(other));
}

QJsonObject LandingComplexItem::_save(void)
{
    QJsonObject saveObject;

    QGeoCoordinate coordinate;
    QJsonValue jsonCoordinate;

    coordinate = _finalApproachCoordinate;
    coordinate.setAltitude(finalApproachAltitude()->rawValue().toDouble());
    JsonHelper::saveGeoCoordinate(coordinate, true /* writeAltitude */, jsonCoordinate);
    saveObject[_jsonFinalApproachCoordinateKey] = jsonCoordinate;

    coordinate = _landingCoordinate;
    coordinate.setAltitude(landingAltitude()->rawValue().toDouble());
    JsonHelper::saveGeoCoordinate(coordinate, true /* writeAltitude */, jsonCoordinate);
    saveObject[_jsonLandingCoordinateKey] = jsonCoordinate;

    saveObject[_jsonTerrainApproachKey] = terrainApproach()->rawValue().toDouble();
    saveObject[_jsonTransitionAltKey] = transitionAlt()->rawValue().toDouble();

    if (_landingAltMode == QGroundControlQmlGlobal::AltitudeModeTerrainFrame){
        saveObject[_jsonAltTerFrameKey]        = true;
    } else{ saveObject[_jsonAltTerFrameKey]        = false;}

    saveObject[_jsonStopTakingPhotosKey]        = stopTakingPhotos()->rawValue().toBool();

    saveObject[_jsonLoiterRadiusKey]            = loiterRadius()->rawValue().toDouble();
    saveObject[_jsonStopTakingPhotosKey]        = stopTakingPhotos()->rawValue().toBool();
    saveObject[_jsonStopTakingVideoKey]         = stopTakingVideo()->rawValue().toBool();
    saveObject[_jsonLoiterClockwiseKey]         = loiterClockwise()->rawValue().toBool();
    saveObject[_jsonUseLoiterToAltKey]          = useLoiterToAlt()->rawValue().toBool();
    saveObject[_jsonAltitudesAreRelativeKey]    = _altitudesAreRelative;

    return saveObject;
}

bool LandingComplexItem::_load(const QJsonObject& complexObject, int sequenceNumber, const QString& jsonComplexItemTypeValue, bool useDeprecatedRelAltKeys, QString& errorString)
{
    QList<JsonHelper::KeyValidateInfo> keyInfoList = {
        { JsonHelper::jsonVersionKey,                   QJsonValue::Double, true },
        { VisualMissionItem::jsonTypeKey,               QJsonValue::String, true },
        { ComplexMissionItem::jsonComplexItemTypeKey,   QJsonValue::String, true },
        { _jsonDeprecatedLoiterCoordinateKey,           QJsonValue::Array,  false }, // Loiter changed to Final Approach
        { _jsonFinalApproachCoordinateKey,              QJsonValue::Array,  false },
        { _jsonLoiterRadiusKey,                         QJsonValue::Double, true },
        { _jsonLoiterClockwiseKey,                      QJsonValue::Bool,   true },
        { _jsonLandingCoordinateKey,                    QJsonValue::Array,  true },
        { _jsonStopTakingPhotosKey,                     QJsonValue::Bool,   false },
        { _jsonStopTakingVideoKey,                      QJsonValue::Bool,   false },
        { _jsonUseLoiterToAltKey,                       QJsonValue::Bool,   false },
        { _jsonAltTerFrameKey,                          QJsonValue::Bool,   false },
        { _jsonTerrainApproachKey,                      QJsonValue::Double, false },
        { _jsonTransitionAltKey,                        QJsonValue::Double, false },
    };
    if (!JsonHelper::validateKeys(complexObject, keyInfoList, errorString)) {
        return false;
    }

    if (!complexObject.contains(_jsonDeprecatedLoiterCoordinateKey) && !complexObject.contains(_jsonFinalApproachCoordinateKey)) {
        QList<JsonHelper::KeyValidateInfo> keyInfoList = {
            { _jsonFinalApproachCoordinateKey, QJsonValue::Array, true },
        };
        if (!JsonHelper::validateKeys(complexObject, keyInfoList, errorString)) {
            return false;
        }
    }

    QString itemType = complexObject[VisualMissionItem::jsonTypeKey].toString();
    QString complexType = complexObject[ComplexMissionItem::jsonComplexItemTypeKey].toString();
    if (itemType != VisualMissionItem::jsonTypeComplexItemValue || complexType != jsonComplexItemTypeValue) {
        errorString = tr("%1 does not support loading this complex mission item type: %2:%3").arg(qgcApp()->applicationName()).arg(itemType).arg(complexType);
        return false;
    }

    setSequenceNumber(sequenceNumber);

    _ignoreRecalcSignals = true;

    if (useDeprecatedRelAltKeys) {
        QList<JsonHelper::KeyValidateInfo> v1KeyInfoList = {
            { _jsonDeprecatedLoiterAltitudeRelativeKey,   QJsonValue::Bool,  true },
            { _jsonDeprecatedLandingAltitudeRelativeKey,  QJsonValue::Bool,  true },
        };
        if (!JsonHelper::validateKeys(complexObject, v1KeyInfoList, errorString)) {
            return false;
        }

        bool loiterAltitudeRelative = complexObject[_jsonDeprecatedLoiterAltitudeRelativeKey].toBool();
        bool landingAltitudeRelative = complexObject[_jsonDeprecatedLandingAltitudeRelativeKey].toBool();
        if (loiterAltitudeRelative != landingAltitudeRelative) {
            qgcApp()->showAppMessage(tr("Fixed Wing Landing Pattern: "
                                        "Setting the loiter and landing altitudes with different settings for altitude relative is no longer supported. "
                                        "Both have been set to relative altitude. Be sure to adjust/check your plan prior to flight."));
            _altitudesAreRelative = true;
        } else {
            _altitudesAreRelative = loiterAltitudeRelative;
        }
    } else {
        QList<JsonHelper::KeyValidateInfo> v2KeyInfoList = {
            { _jsonAltitudesAreRelativeKey, QJsonValue::Bool,  true },
        };
        if (!JsonHelper::validateKeys(complexObject, v2KeyInfoList, errorString)) {
            _ignoreRecalcSignals = false;
            return false;
        }
        _altitudesAreRelative = complexObject[_jsonAltitudesAreRelativeKey].toBool();
    }

    _loading = true;

    QGeoCoordinate coordinate;
    QString finalApproachKey = complexObject.contains(_jsonFinalApproachCoordinateKey) ? _jsonFinalApproachCoordinateKey : _jsonDeprecatedLoiterCoordinateKey;
    if (!JsonHelper::loadGeoCoordinate(complexObject[finalApproachKey], true /* altitudeRequired */, coordinate, errorString)) {
        _loading = false;
        return false;
    }
    _finalApproachCoordinate = coordinate;
    _entrycoord = coordinate;
    _entrycoord.setAltitude(complexObject[_jsonTerrainApproachKey].toDouble());
    finalApproachAltitude()->setRawValue(coordinate.altitude());

    if (!JsonHelper::loadGeoCoordinate(complexObject[_jsonLandingCoordinateKey], true /* altitudeRequired */, coordinate, errorString)) {
        _loading = false;
        return false;
    }
    _landingCoordinate = coordinate;
    if (complexObject[_jsonAltTerFrameKey].toBool()){
        setLandingAltitudeMode(QGroundControlQmlGlobal::AltitudeModeTerrainFrame);
        _entryAltitudeMode = QGroundControlQmlGlobal::AltitudeModeTerrainFrame;
    }else {
        setLandingAltitudeMode(QGroundControlQmlGlobal::AltitudeModeRelative);
        _entryAltitudeMode = QGroundControlQmlGlobal::AltitudeModeRelative;
    }
    landingAltitude()->setRawValue(coordinate.altitude());
    terrainApproach()->setRawValue(complexObject[_jsonTerrainApproachKey].toDouble());
    loiterRadius()->setRawValue(complexObject[_jsonLoiterRadiusKey].toDouble());
    loiterClockwise()->setRawValue(complexObject[_jsonLoiterClockwiseKey].toBool());
    useLoiterToAlt()->setRawValue(complexObject[_jsonUseLoiterToAltKey].toBool(true));
    stopTakingPhotos()->setRawValue(complexObject[_jsonStopTakingPhotosKey].toBool(false));
    stopTakingVideo()->setRawValue(complexObject[_jsonStopTakingVideoKey].toBool(false));
    // The transition altitude is editable but wasn't saved; older plans don't have it: keep the default
    if (complexObject.contains(_jsonTransitionAltKey)) {
        transitionAlt()->setRawValue(complexObject[_jsonTransitionAltKey].toDouble());
    }

    // The glide slope is calculated by _recalcFromCoordinateChange() below, from the loaded geometry. It used to be
    // calculated here from the default landing distance, which could change the distance before the heading was known.

    _loading                = false;
    _landingCoordSet        = true;
    _ignoreRecalcSignals    = false;
    _updateTerrainAltitude2();
    _recalcFromCoordinateChange();
    emit coordinateChanged(this->coordinate());    // This will kick off terrain query
    emit _missionController->_recalcFlightPathSegmentsSignal();
    return true;
}

void LandingComplexItem::setAltitudesAreRelative(bool altitudesAreRelative)
{
    if (altitudesAreRelative != _altitudesAreRelative) {
        _altitudesAreRelative = altitudesAreRelative;
        emit altitudesAreRelativeChanged(_altitudesAreRelative);
    }
}


void LandingComplexItem::_updateTerrainAltitude2(void)
{
    if ((finalApproachCoordinate().latitude() == 0 && finalApproachCoordinate().longitude() == 0) || _ignoreRecalcSignals) {
        // This is an intermediate state we don't react to
        return;
    }

    _terrainAltitude2 = qQNaN();
    emit terrainAltitudeChanged2(qQNaN());

    if (!_flyView && finalApproachCoordinate().isValid()) {
        // We use a timer so that any additional requests before the timer fires result in only a single request
        _updateTerrainTimer.start();
    }
}

void LandingComplexItem::_reallyUpdateTerrainAltitude2(void)
{
    QGeoCoordinate coord = finalApproachCoordinate();
    if (specifiesCoordinate() && coord.isValid() && (qIsNaN(_terrainAltitude2) || !QGC::fuzzyCompare(_lastLatTerrainQuery, coord.latitude()) || !QGC::fuzzyCompare(_lastLonTerrainQuery, coord.longitude()))) {
        _lastLatTerrainQuery = coord.latitude();
        _lastLonTerrainQuery = coord.longitude();
        if (_currentTerrainAtCoordinateQuery) {
            disconnect(_currentTerrainAtCoordinateQuery, &TerrainAtCoordinateQuery::terrainDataReceived, this, &LandingComplexItem::_terrainDataReceived2);
            _currentTerrainAtCoordinateQuery = nullptr;
        }
        _currentTerrainAtCoordinateQuery = new TerrainAtCoordinateQuery(true /* autoDelet */);
        connect(_currentTerrainAtCoordinateQuery, &TerrainAtCoordinateQuery::terrainDataReceived, this, &LandingComplexItem::_terrainDataReceived2);
        QList<QGeoCoordinate> rgCoord;
        rgCoord.append(coordinate());
        _currentTerrainAtCoordinateQuery->requestData(rgCoord);
    }
}

void LandingComplexItem::_terrainDataReceived2(bool success, QList<double> heights)
{
    _terrainAltitude2 = success ? heights[0] : qQNaN();
    emit terrainAltitudeChanged2(_terrainAltitude2);
    qCDebug(LandingComplexItemLog) << "Terrain altitude at final approach" << _terrainAltitude2;
    _currentTerrainAtCoordinateQuery = nullptr;
    emit _updateFlightPathSegmentsSignal();
}
