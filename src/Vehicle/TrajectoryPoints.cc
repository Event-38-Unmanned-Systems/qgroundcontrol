/****************************************************************************
 *
 * (c) 2009-2020 QGROUNDCONTROL PROJECT <http://www.qgroundcontrol.org>
 *
 * QGroundControl is licensed according to the terms in the file
 * COPYING.md in the root of the source code directory.
 *
 ****************************************************************************/

#include "TrajectoryPoints.h"
#include "Vehicle.h"
#include "QGCApplication.h"
#include "SettingsManager.h"
#include "FlyViewSettings.h"
#include "VehicleLinkManager.h"

TrajectoryPoints::TrajectoryPoints(Vehicle* vehicle, QObject* parent)
    : QObject       (parent)
    , _vehicle      (vehicle)
    , _lastAzimuth  (qQNaN())
{
    _clock.start();
    _trimTimer.setInterval(_trimIntervalMsecs);
    connect(&_trimTimer, &QTimer::timeout, this, &TrajectoryPoints::_trimTrail);
}

void TrajectoryPoints::_vehicleCoordinateChanged(QGeoCoordinate coordinate)
{
    // The goal of this algorithm is to limit the number of trajectory points whic represent the vehicle path.
    // Fewer points means higher performance of map display.

    if (_lastPoint.isValid()) {
        double distance = _lastPoint.distanceTo(coordinate);
        if (distance > _distanceTolerance) {
            //-- Update flight distance
            _vehicle->updateFlightDistance(distance);
            // Vehicle has moved far enough from previous point for an update
            double newAzimuth = _lastPoint.azimuthTo(coordinate);
            if (qIsNaN(_lastAzimuth) || qAbs(newAzimuth - _lastAzimuth) > _azimuthTolerance) {
                // The new position IS NOT colinear with the last segment. Append the new position to the list.
                _lastAzimuth = _lastPoint.azimuthTo(coordinate);
                _lastPoint = coordinate;
                _points.append(QVariant::fromValue(coordinate));
                _times.append(_now());
                emit pointAdded(coordinate);
            } else {
                // The new position IS colinear with the last segment. Don't add a new point, just update
                // the last point to be the new position.
                _lastPoint = coordinate;
                _points[_points.count() - 1] = QVariant::fromValue(coordinate);
                _times[_times.count() - 1] = _now();
                emit updateLastPoint(coordinate);
            }
            if (!_trimTimer.isActive() && _points.count() > 1) {
                _trimTimer.start();
            }
        }
    } else {
        // Add the very first trajectory point to the list
        _lastPoint = coordinate;
        _points.append(QVariant::fromValue(coordinate));
        _times.append(_now());
        emit pointAdded(coordinate);
    }
}

void TrajectoryPoints::start(void)
{
    clear();
    connect(_vehicle, &Vehicle::coordinateChanged, this, &TrajectoryPoints::_vehicleCoordinateChanged);
    // Made in the Vehicle constructor after this object, so connect here. Stays connected after stop() so the
    // trail keeps pausing after disarm too.
    connect(_vehicle->vehicleLinkManager(), &VehicleLinkManager::communicationLostChanged, this, &TrajectoryPoints::_communicationLostChanged, Qt::UniqueConnection);
    _communicationLostChanged(_vehicle->vehicleLinkManager()->communicationLost());
}

void TrajectoryPoints::stop(void)
{
    disconnect(_vehicle, &Vehicle::coordinateChanged, this, &TrajectoryPoints::_vehicleCoordinateChanged);
}

void TrajectoryPoints::clear(void)
{
    _trimTimer.stop();
    _points.clear();
    _times.clear();
    _lastPoint = QGeoCoordinate();
    _lastAzimuth = qQNaN();
    emit pointsCleared();
}

qint64 TrajectoryPoints::_trailMsecs(void) const
{
    return static_cast<qint64>(qgcApp()->toolbox()->settingsManager()->flyViewSettings()->flightPathTrailMinutes()->rawValue().toDouble() * 60.0 * 1000.0);
}

// Keeps only the last part of the flight in the trail (Fly View setting, 0 = whole flight). Runs while the trail has
// segments, including after disarm, so the trail fades out after landing. The start of the trail moves smoothly along
// the oldest segment, assuming constant speed along it.
void TrajectoryPoints::_trimTrail(void)
{
    const qint64 trailMsecs = _trailMsecs();
    if (trailMsecs <= 0 || _points.count() < 2) {
        _trimTimer.stop();
        return;
    }
    if (_pauseStart >= 0) {
        // Communication lost: keep the last known track on the map
        return;
    }
    const qint64 cutoff = _now() - trailMsecs;

    // Drop the points whose following segment ended before the cutoff. The last point is always kept, recording
    // carries on from it.
    int removeCount = 0;
    while (removeCount < _points.count() - 1 && _times[removeCount + 1] <= cutoff) {
        removeCount++;
    }
    if (removeCount > 0) {
        _points.erase(_points.begin(), _points.begin() + removeCount);
        _times.erase(_times.begin(), _times.begin() + removeCount);
        emit pointsRemovedFromStart(removeCount);
    }

    if (_points.count() < 2) {
        // The whole trail has aged out. Start a new segment from the remaining point on the next move.
        _lastAzimuth = qQNaN();
        _trimTimer.stop();
        return;
    }

    // Move the start of the trail to where the vehicle was at the cutoff, along the oldest segment
    if (_times[0] < cutoff) {
        const double fraction = static_cast<double>(cutoff - _times[0]) / static_cast<double>(_times[1] - _times[0]);
        const QGeoCoordinate start  = _points[0].value<QGeoCoordinate>();
        const QGeoCoordinate next   = _points[1].value<QGeoCoordinate>();
        const QGeoCoordinate newStart = start.atDistanceAndAzimuth(start.distanceTo(next) * fraction, start.azimuthTo(next));
        _points[0] = QVariant::fromValue(newStart);
        _times[0] = cutoff;
        emit updateFirstPoint(newStart);
    }
}

// The trail clock: monotonic time with the time communication was lost left out, so the trail doesn't age while
// there is no telemetry and carries on fading from where it stopped once telemetry returns.
qint64 TrajectoryPoints::_now(void) const
{
    const qint64 elapsed = _clock.elapsed();
    return elapsed - _pausedMsecs - (_pauseStart >= 0 ? elapsed - _pauseStart : 0);
}

void TrajectoryPoints::_communicationLostChanged(bool communicationLost)
{
    if (communicationLost && _pauseStart < 0) {
        _pauseStart = _clock.elapsed();
    } else if (!communicationLost && _pauseStart >= 0) {
        _pausedMsecs += _clock.elapsed() - _pauseStart;
        _pauseStart = -1;
    }
}
