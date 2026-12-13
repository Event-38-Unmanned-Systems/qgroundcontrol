/****************************************************************************
 *
 * (c) 2009-2020 QGROUNDCONTROL PROJECT <http://www.qgroundcontrol.org>
 *
 * QGroundControl is licensed according to the terms in the file
 * COPYING.md in the root of the source code directory.
 *
 ****************************************************************************/

#pragma once

#include "QmlObjectListModel.h"

#include <QGeoCoordinate>
#include <QElapsedTimer>
#include <QTimer>

class Vehicle;

class TrajectoryPoints : public QObject
{
    Q_OBJECT

public:
    TrajectoryPoints(Vehicle* vehicle, QObject* parent = nullptr);

    Q_INVOKABLE QVariantList list(void) const { return _points; }

    void start  (void);
    void stop   (void);

public slots:
    void clear  (void);

signals:
    void pointAdded     (QGeoCoordinate coordinate);
    void updateLastPoint(QGeoCoordinate coordinate);
    void pointsCleared  (void);
    void pointsRemovedFromStart (int count);                ///< The oldest points aged out of the trail
    void updateFirstPoint       (QGeoCoordinate coordinate);///< The start of the trail moved along its oldest segment

private slots:
    void _vehicleCoordinateChanged(QGeoCoordinate coordinate);
    void _trimTrail               (void);
    void _communicationLostChanged(bool communicationLost);

private:
    Vehicle*        _vehicle;
    QVariantList    _points;
    QGeoCoordinate  _lastPoint;
    double          _lastAzimuth;
    QList<qint64>   _times;         ///< When each point was recorded (_clock), same order as _points
    QElapsedTimer   _clock;         ///< Monotonic: not affected by changes to the system clock
    QTimer          _trimTimer;

    qint64          _pausedMsecs    = 0;    ///< Total time communication was lost, left out of the trail clock
    qint64          _pauseStart     = -1;   ///< _clock time communication was lost, -1 while connected

    qint64 _trailMsecs  (void) const;
    qint64 _now         (void) const;

    static constexpr int _trimIntervalMsecs = 500;

    static constexpr double _distanceTolerance = 2.0;
    static constexpr double _azimuthTolerance = 1.5;
};
