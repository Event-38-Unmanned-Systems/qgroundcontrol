#include "TrilliumGimbal.h"

#include <QtCore/QAtomicPointer>
#include <QtCore/QSettings>

#include <cmath>
#include <initializer_list>
#include <vector>
#include <QtCore/QtMath>
#include <cmath>
#include <QtNetwork/QNetworkDatagram>
#include <QtNetwork/QUdpSocket>

#include "AppSettings.h"
#include "Fact.h"
#include "QGCApplication.h"
#include "MultiVehicleManager.h"
#include "SettingsManager.h"
#include "TerrainQuery.h"
#include "Vehicle.h"
#include "QGCLoggingCategory.h"
#include "VideoManager.h"
#include "VideoSettings.h"
#include "TrilliumOrionProtocol.h"

QGC_LOGGING_CATEGORY(TrilliumGimbalLog, "TrilliumGimbalLog")

namespace {

QByteArray toByteArray(const std::vector<uint8_t>& bytes)
{
    return QByteArray(reinterpret_cast<const char*>(bytes.data()), static_cast<int>(bytes.size()));
}

/// The gimbal created by VideoManager, for the static joystick entry points (read from the joystick thread).
QAtomicPointer<TrilliumGimbal> s_instance;

} // namespace

TrilliumGimbal* TrilliumGimbal::instance()
{
    return s_instance.loadAcquire();
}

TrilliumGimbal::TrilliumGimbal(VideoSettings* settings, VideoManager* videoManager)
    : QObject(videoManager)
    , _udp(new QUdpSocket(this))
    , _udpCommand(new QUdpSocket(this))
    , _videoManager(videoManager)
{
    _discoveryTimer.setInterval(kDiscoveryIntervalMs);
    _heartbeatTimer.setInterval(kHeartbeatIntervalMs);
    _resendTimer.setInterval(kResendIntervalMs);
    _controlTimer.setInterval(kControlTickMs);
    _recordStatusTimeout.setSingleShot(true);
    _recordStatusTimeout.setInterval(kRecordStatusTimeoutMs);
    (void) connect(&_recordStatusTimeout, &QTimer::timeout, this, [this]() {
        // No VideoRecordStatus reply (older firmware, or no recorder): use the last status or defaults.
        if (_pendingRecording == RecordingRequest::None) {
            return;
        }
        const bool current = _currentRecordingState();
        const bool enable = (_pendingRecording == RecordingRequest::Toggle) ? !current : (_pendingRecording == RecordingRequest::On);
        _pendingRecording = RecordingRequest::None;
        qCDebug(TrilliumGimbalLog) << "No recorder status from gimbal; sending recording command anyway";
        _sendRecordingCommand(enable);
    });
    (void) connect(&_controlTimer, &QTimer::timeout, this, &TrilliumGimbal::_onControlTick);
    _localRecordTimer.setInterval(kLocalRecordCheckMs);
    (void) connect(&_localRecordTimer, &QTimer::timeout, this, &TrilliumGimbal::_keepLocalRecording);
    (void) connect(videoManager, &VideoManager::streamingChanged, this, &TrilliumGimbal::_keepLocalRecording);
    (void) connect(videoManager, &VideoManager::recordingChanged, this, [this, videoManager]() {
        if (_localRecordingWanted && !videoManager->recording()) {
            qCWarning(TrilliumGimbalLog) << "Local recording ended (video lost?); restarting as a new file when video is back";
            _localRecordAttempt.invalidate();
        }
        _keepLocalRecording();
    });
    (void) connect(&_zoomRepeat, &QTimer::timeout, this, &TrilliumGimbal::_onZoomHeld);
    _recordVerify.setSingleShot(true);
    (void) connect(&_recordVerify, &QTimer::timeout, this, &TrilliumGimbal::_onRecordVerifyTimer);
    _loadEoLearning();
    {
        QSettings settings;
        settings.beginGroup(QStringLiteral("TrilliumGimbal"));
        const int saved = settings.value(QStringLiteral("controlMode"), TrilliumOrion::kModeRate).toInt();
        if (saved == TrilliumOrion::kModeRate || saved == TrilliumOrion::kModeGeoRate || saved == TrilliumOrion::kModeScene) {
            _controlMode = static_cast<uint8_t>(saved);
        }
    }

    (void) connect(&_discoveryTimer, &QTimer::timeout, this, &TrilliumGimbal::_sendDiscovery);
    (void) connect(&_heartbeatTimer, &QTimer::timeout, this, &TrilliumGimbal::_onHeartbeat);
    (void) connect(&_resendTimer, &QTimer::timeout, this, [this]() {
        // UDP has no delivery guarantee and a booting gimbal ignores the first command: repeat until video arrives.
        if (_videoReceived) {
            _resendTimer.stop();
        } else if (_controlsUp()) {
            qCDebug(TrilliumGimbalLog) << "No video yet; re-sending video command";
            _sendVideoCommand();
        }
    });

    (void) connect(_udp, &QUdpSocket::readyRead, this, &TrilliumGimbal::_onUdpReadyRead);
    (void) connect(_udpCommand, &QUdpSocket::readyRead, this, &TrilliumGimbal::_onCommandReadyRead);

    // Keep re-sending the video command until video actually arrives.
    setVideoReceived(videoManager->streaming());
    (void) connect(videoManager, &VideoManager::streamingChanged, this, [this, videoManager]() {
        setVideoReceived(videoManager->streaming());
    });

    _applySettings(settings);
    s_instance.storeRelease(this);
}

void TrilliumGimbal::_applySettings(VideoSettings* settings)
{
    Fact* const enabledFact    = settings->trilliumAutoStart();
    Fact* const gimbalIpFact   = settings->trilliumGimbalIp();
    Fact* const udpPortFact    = settings->udpPort();
    Fact* const maxZoomFact    = settings->trilliumMaxZoom();

    // Point the gimbal at the port QGC listens on (Video settings "UDP Port", e.g. 0.0.0.0:5600).
    auto applyPort = [this, udpPortFact]() {
        const QString url = udpPortFact->rawValue().toString();
        bool ok = false;
        const quint16 port = url.mid(url.lastIndexOf(QLatin1Char(':')) + 1).toUShort(&ok);
        setVideoPort(ok && port != 0 ? port : 5600);
    };
    // Blank (or not a valid IP) = find the gimbal by broadcast.
    auto applyGimbalIp = [this, gimbalIpFact]() {
        setGimbalAddress(QHostAddress(gimbalIpFact->rawValue().toString().trimmed()));
    };
    auto applyMaxZoom = [this, maxZoomFact]() {
        _setMaxZoom(maxZoomFact->rawValue().toDouble());
    };
    auto applyEnabled = [this, enabledFact]() {
        if (enabledFact->rawValue().toBool()) {
            start();
        } else {
            stop();
        }
    };

    applyPort();
    applyGimbalIp();
    applyMaxZoom();
    applyEnabled();
    (void) connect(udpPortFact,  &Fact::rawValueChanged, this, applyPort);
    (void) connect(gimbalIpFact, &Fact::rawValueChanged, this, applyGimbalIp);
    (void) connect(maxZoomFact,  &Fact::rawValueChanged, this, applyMaxZoom);
    (void) connect(enabledFact,  &Fact::rawValueChanged, this, applyEnabled);
}

TrilliumGimbal::~TrilliumGimbal()
{
    (void) s_instance.testAndSetOrdered(this, nullptr);
    _udp->close();
    _udpCommand->close();
}

void TrilliumGimbal::setVideoPort(quint16 port)
{
    if (port == 0 || port == _videoPort) {
        return;
    }
    _videoPort = port;
    if (_controlsUp()) {
        _sendVideoCommand();
    }
}

void TrilliumGimbal::setGimbalAddress(const QHostAddress& address)
{
    if (address == _configuredGimbal) {
        return;
    }
    _configuredGimbal = address;
    if (_started) {
        stop();
        start();
    }
}

void TrilliumGimbal::setVideoReceived(bool received)
{
    if (received == _videoReceived) {
        return;
    }
    _videoReceived = received;
    if (received) {
        _resendTimer.stop();
    } else if (_controlsUp()) {
        // Video stopped (e.g. gimbal camera restarted): ask again until it is back.
        _sendVideoCommand();
        _resendTimer.start();
    }
}

void TrilliumGimbal::stop()
{
    _started = false;
    _contact = false;
    _discoveryTimer.stop();
    _heartbeatTimer.stop();
    _resendTimer.stop();
    _controlTimer.stop();
    _recordStatusTimeout.stop();
    _pendingRecording = RecordingRequest::None;
    _recordVerify.stop();
    _recordVerifyState = RecordVerify::None;
    _cameraSwitchPending = false;
    _zoomRepeat.stop();
    _zoomDirection = 0;
    ++_zoomGen;
    _rung = -1;
    _lastRx.invalidate();
    _udp->close();
    _udpCommand->close();
    if (_telemetryValid) {
        _setTelemetryValid(false);
    }
    emit telemetryChanged(); // linkState
    if (_present) {
        _present = false;
        emit presentChanged();
    }
    qCDebug(TrilliumGimbalLog) << "Stopped";
}

void TrilliumGimbal::start()
{
    if (_started) {
        return;
    }
    _started = true;
    _contact = false;
    _lastRx.invalidate();
    (void) _ensureCommandSocketBound();
    if (!_configuredGimbal.isNull()) {
        _gimbal = _configuredGimbal;
        _beginSession();
    } else {
        _startDiscovery();
    }
}

bool TrilliumGimbal::_ensureUdpBound()
{
    if (_udp->state() == QAbstractSocket::BoundState) {
        return true;
    }
    // Discovery: version request to the gimbal's UDP port 8745, which answers on 8746. Share the port so
    // SkyLink/OrionUI can still run alongside QGC.
    if (!_udp->bind(QHostAddress::AnyIPv4, TrilliumOrion::kUdpDiscoveryInPort,
                    QAbstractSocket::ShareAddress | QAbstractSocket::ReuseAddressHint)) {
        qCWarning(TrilliumGimbalLog) << "Could not bind UDP port" << TrilliumOrion::kUdpDiscoveryInPort
                                     << _udp->errorString();
        return false;
    }
    return true;
}

bool TrilliumGimbal::_ensureCommandSocketBound()
{
    if (_udpCommand->state() == QAbstractSocket::BoundState) {
        return true;
    }
    // SkyLink's UDP mode sends everything from port 8748 to the gimbal's port 8748 and gets replies/telemetry back on
    // 8748. Share the port so SkyLink can still run alongside QGC.
    if (!_udpCommand->bind(QHostAddress::AnyIPv4, TrilliumOrion::kUdpCommandPort,
                           QAbstractSocket::ShareAddress | QAbstractSocket::ReuseAddressHint)) {
        qCWarning(TrilliumGimbalLog) << "Could not bind UDP port" << TrilliumOrion::kUdpCommandPort
                                     << _udpCommand->errorString();
        return false;
    }
    return true;
}

void TrilliumGimbal::_onCommandReadyRead()
{
    // Replies to our commands and the gimbal's telemetry. Any datagram from the gimbal shows the link is alive.
    while (_udpCommand->hasPendingDatagrams()) {
        const QNetworkDatagram datagram = _udpCommand->receiveDatagram();
        if (_gimbal.isNull() || QHostAddress(datagram.senderAddress().toIPv4Address()) != _gimbal) {
            continue;
        }
        const QHostAddress local(datagram.destinationAddress().toIPv4Address());
        if (!local.isNull() && local != QHostAddress(QHostAddress::Broadcast)) {
            _replyLocalAddress = local;
        }
        _lastRx.start();
        if (!_contact) {
            _contact = true;
            qCInfo(TrilliumGimbalLog) << "Gimbal" << _gimbal.toString() << "answering on UDP" << TrilliumOrion::kUdpCommandPort;
            emit telemetryChanged(); // linkState
        }
        if (!_present) {
            _present = true;
            emit presentChanged();
        }
        // Each datagram holds whole packets.
        const QByteArray data = datagram.data();
        TrilliumOrion::PacketParser parser;
        parser.append(reinterpret_cast<const uint8_t*>(data.constData()), static_cast<size_t>(data.size()));
        TrilliumOrion::PacketParser::Packet packet;
        while (parser.next(packet)) {
            _handlePacket(packet);
        }
    }
}

void TrilliumGimbal::_startDiscovery()
{
    _gimbal = QHostAddress();
    qCDebug(TrilliumGimbalLog) << "Looking for a Trillium gimbal...";
    _sendDiscovery();
    _discoveryTimer.start();
}

void TrilliumGimbal::_sendDiscovery()
{
    if (!_ensureUdpBound()) {
        return; // retried on the next discovery tick
    }
    // Same as OrionCommOpenNetwork in the SDK: broadcast a version request; the gimbal answers from its IP.
    (void) _udp->writeDatagram(toByteArray(TrilliumOrion::buildPacket(TrilliumOrion::kPktCrownVersion)),
                               QHostAddress::Broadcast, TrilliumOrion::kUdpDiscoveryOutPort);
}

void TrilliumGimbal::_onUdpReadyRead()
{
    QHostAddress found;
    while (_udp->hasPendingDatagrams()) {
        const QNetworkDatagram datagram = _udp->receiveDatagram();
        const QByteArray data = datagram.data();
        // Only accept replies that look like Orion packets.
        if (data.size() < 6 || static_cast<uint8_t>(data[0]) != 0xD0 || static_cast<uint8_t>(data[1]) != 0x0D) {
            continue;
        }
        found = QHostAddress(datagram.senderAddress().toIPv4Address());
    }
    if (found.isNull() || !_discoveryTimer.isActive()) {
        return;
    }
    _discoveryTimer.stop();
    qCDebug(TrilliumGimbalLog) << "Found gimbal at" << found.toString();
    _gimbal = found;
    _beginSession();
}

void TrilliumGimbal::_beginSession()
{
    // Everything goes over UDP 8748, like SkyLink's UDP mode: register with the gimbal, start its video, and keep
    // the link alive.
    qCInfo(TrilliumGimbalLog) << "Using gimbal" << _gimbal.toString() << "over UDP" << TrilliumOrion::kUdpCommandPort;
    _haveRecordStatus = false;
    // One request so the gimbal knows where to send telemetry (needed if video is already flowing, e.g. after a QGC
    // restart, so no video command goes out). Nothing is sent periodically.
    _sendRequest();
    if (!_videoReceived) {
        _sendVideoCommand();
        _resendTimer.start();
    }
    _heartbeatTimer.start();   // passive link check
    _controlTimer.start();
}

void TrilliumGimbal::_sendRequest()
{
    // Empty CameraState = request: the gimbal answers with the current zoom/camera and sends its telemetry to us.
    _sendPacket(toByteArray(TrilliumOrion::buildPacket(TrilliumOrion::kPktCameraState)));
}

QHostAddress TrilliumGimbal::_localAddressToward(const QHostAddress& gimbal) const
{
    // Ask the OS which local address it would use to reach the gimbal (a "connected" UDP socket sends nothing).
    QUdpSocket probe;
    probe.connectToHost(gimbal, TrilliumOrion::kUdpCommandPort);
    QHostAddress local;
    if (probe.waitForConnected(200)) {
        local = QHostAddress(probe.localAddress().toIPv4Address());
    }
    probe.abort();
    if (local.isNull() || local.toIPv4Address() == 0) {
        local = _replyLocalAddress; // the address the gimbal's replies arrive on
    }
    return local;
}

void TrilliumGimbal::_sendVideoCommand()
{
    if (_gimbal.isNull()) {
        return;
    }
    const QHostAddress local = _localAddressToward(_gimbal);
    const quint32 dest = local.toIPv4Address();
    if (dest == 0) {
        qCWarning(TrilliumGimbalLog) << "No local IPv4 address for the gimbal link; not sending video command";
        return;
    }
    _sendPacket(toByteArray(TrilliumOrion::networkVideoPacket(dest, _videoPort)));
    qCInfo(TrilliumGimbalLog) << "Video command (UDP) to" << _gimbal.toString() << ": stream to"
                              << local.toString() << "port" << _videoPort;
}

void TrilliumGimbal::_handlePacket(const TrilliumOrion::PacketParser::Packet& packet)
{
    if (packet.id == TrilliumOrion::kPktGeolocateTelemetry) {
        TrilliumOrion::GeolocateTelemetry telemetry;
        if (TrilliumOrion::decodeGeolocateTelemetry(packet.payload.data(), packet.payload.size(), telemetry)) {
            _onGeolocateTelemetry(telemetry);
        }
    } else if (packet.id == TrilliumOrion::kPktCameraState) {
        TrilliumOrion::CameraStateReport report;
        if (TrilliumOrion::decodeCameraState(packet.payload.data(), packet.payload.size(), report)) {
            const int cam = report.index;
            if (cam >= 0 && cam < kMaxCameras) {
                _cameraZoom[cam] = report.zoom;
                _cameraZoomAge[cam].start();
            }
            // Display only. The camera on screen comes from GeolocateTelemetry (late reports from a camera the gimbal
            // just left still arrive); zoom reports are used for it only until telemetry is heard.
            if (!_telemetryValid || cam == _telemetryCamera) {
                _reportedZoom = report.zoom;
                _reportedZoomAge.start();
                if (!_telemetryValid) {
                    _setActiveCamera(cam);
                }
            }
            emit telemetryChanged();
        }
    } else if (packet.id == TrilliumOrion::kPktCameraSwitch && !packet.payload.empty()) {
        if (_activeCamera != packet.payload[0]) {
            _setActiveCamera(packet.payload[0]);
            emit telemetryChanged();
        }
    } else if (packet.id == TrilliumOrion::kPktVideoRecordStatus) {
        TrilliumOrion::VideoRecordStatus status;
        if (TrilliumOrion::decodeVideoRecordStatus(packet.payload.data(), packet.payload.size(), status)) {
            _onVideoRecordStatus(status);
        }
    }
}

void TrilliumGimbal::_onHeartbeat()
{
    // Passive link check: the gimbal streams telemetry to us, so nothing needs to be sent while it does.
    if (_telemetryValid && (!_lastTelemetry.isValid() || _lastTelemetry.elapsed() > kTelemetryTimeoutMs)) {
        _setTelemetryValid(false);
    }
    if (_contact && _lastRx.isValid() && _lastRx.elapsed() > kLinkTimeoutMs) {
        _onLinkLost();
        if (_started && !_gimbal.isNull()) {
            _sendRequest(); // fixed IP: one request in case the gimbal forgot about us (e.g. it rebooted)
        }
    }
}

namespace {

/// WGS-84 geodetic (rad, rad, m above ellipsoid) <-> ECEF (m).
void geodeticToEcef(double lat, double lon, double h, double ecef[3])
{
    constexpr double a = 6378137.0;
    constexpr double e2 = 6.69437999014e-3;
    const double n = a / std::sqrt(1.0 - e2 * std::sin(lat) * std::sin(lat));
    ecef[0] = (n + h) * std::cos(lat) * std::cos(lon);
    ecef[1] = (n + h) * std::cos(lat) * std::sin(lon);
    ecef[2] = (n * (1.0 - e2) + h) * std::sin(lat);
}

void ecefToGeodetic(const double ecef[3], double& lat, double& lon, double& h)
{
    constexpr double a = 6378137.0;
    constexpr double e2 = 6.69437999014e-3;
    const double p = std::sqrt(ecef[0] * ecef[0] + ecef[1] * ecef[1]);
    lon = std::atan2(ecef[1], ecef[0]);
    lat = std::atan2(ecef[2], p * (1.0 - e2));
    for (int i = 0; i < 5; ++i) {
        const double n = a / std::sqrt(1.0 - e2 * std::sin(lat) * std::sin(lat));
        h = p / std::cos(lat) - n;
        lat = std::atan2(ecef[2], p * (1.0 - e2 * n / (n + h)));
    }
    const double n = a / std::sqrt(1.0 - e2 * std::sin(lat) * std::sin(lat));
    h = p / std::cos(lat) - n;
}

} // namespace

void TrilliumGimbal::_onGeolocateTelemetry(const TrilliumOrion::GeolocateTelemetry& t)
{
    _geolocate = t;
    _lastTelemetry.start();
    _panDeg = qRadiansToDegrees(static_cast<double>(t.panRad));
    _tiltDeg = qRadiansToDegrees(static_cast<double>(t.tiltRad));
    _hfovDeg = qRadiansToDegrees(static_cast<double>(t.hfovRad));
    _vfovDeg = qRadiansToDegrees(static_cast<double>(t.vfovRad));
    _mode = t.mode;
    _trackActive = t.hasTrack && t.trackActive;
    if (t.cameraIndex >= 0) {
        if (_telemetryCamera != t.cameraIndex) {
            _telemetryCamera = t.cameraIndex;
            const double z = _zoomOf(t.cameraIndex);
            if (z > 0.0) {
                _reportedZoom = z;      // zoom readout follows the camera now on screen
            }
        }
        _setActiveCamera(t.cameraIndex);
    }
    _learnEoCamera();

    // Gimbal position (no GPS fix = 0,0): altitudes reported above the ellipsoid, shown AMSL like the rest of QGC.
    const bool havePosition = t.latRad != 0.0 || t.lonRad != 0.0;
    _gimbalCoordinate = havePosition ? QGeoCoordinate(qRadiansToDegrees(t.latRad), qRadiansToDegrees(t.lonRad),
                                                      t.altM - t.geoidUndulationM)
                                     : QGeoCoordinate();

    // Where the camera is looking: gimbal + line-of-sight vector (only when the gimbal has range data).
    const bool haveLos = t.losECEF[0] != 0.0f || t.losECEF[1] != 0.0f || t.losECEF[2] != 0.0f;
    if (havePosition && haveLos) {
        double ecef[3];
        geodeticToEcef(t.latRad, t.lonRad, t.altM, ecef);
        for (int k = 0; k < 3; ++k) {
            ecef[k] += static_cast<double>(t.losECEF[k]);
        }
        double lat = 0.0, lon = 0.0, h = 0.0;
        ecefToGeodetic(ecef, lat, lon, h);
        _targetCoordinate = QGeoCoordinate(qRadiansToDegrees(lat), qRadiansToDegrees(lon), h - t.geoidUndulationM);
    } else {
        _targetCoordinate = QGeoCoordinate();
    }

    if (!_telemetryValid) {
        _setTelemetryValid(true);
    } else {
        emit telemetryChanged();
    }
}

void TrilliumGimbal::_setTelemetryValid(bool valid)
{
    _telemetryValid = valid;
    qCDebug(TrilliumGimbalLog) << "Telemetry" << (valid ? "receiving" : "lost");
    emit telemetryChanged();
}

void TrilliumGimbal::_onLinkLost()
{
    qCWarning(TrilliumGimbalLog) << "No data from gimbal for" << kLinkTimeoutMs / 1000 << "s";
    _contact = false;
    _lastRx.invalidate();
    _recordStatusTimeout.stop();
    _pendingRecording = RecordingRequest::None;
    emit telemetryChanged(); // linkState: lost (present stays true, so the controls stay on screen)
    if (_configuredGimbal.isNull()) {
        // Found by broadcast: it may come back with a different IP, so search again.
        _heartbeatTimer.stop();
        _resendTimer.stop();
        _controlTimer.stop();
        if (_started) {
            _startDiscovery();
        }
    }
    // Fixed IP: _onHeartbeat sends one request, and the video command is re-sent until video is back.
}

// ---------------------------------------------------------------------------------------------------------------------
// Gimbal control
// ---------------------------------------------------------------------------------------------------------------------

bool TrilliumGimbal::_controlsUp() const
{
    // Gimbal known (found, or fixed IP). With a fixed IP, commands are sent even if replies don't get through.
    return _started && !_gimbal.isNull();
}

void TrilliumGimbal::_sendRepeated(const QByteArray& packet)
{
    // For one-shot commands that set a state (safe to apply more than once): a lossy radio link may drop a single
    // datagram, so send it a few times, spaced out to get past short loss bursts.
    _sendPacket(packet);
    for (int i = 1; i < kOneShotRepeats; ++i) {
        QTimer::singleShot(i * kOneShotSpacingMs, this, [this, packet]() { _sendPacket(packet); });
    }
}

void TrilliumGimbal::_sendPacket(const QByteArray& packet)
{
    // Everything (video start, keep-alive, pan/tilt, zoom, camera, pointing, recording, tracking) goes over UDP,
    // our 8748 -> gimbal 8748.
    if (_controlsUp() && _ensureCommandSocketBound()) {
        (void) _udpCommand->writeDatagram(packet, _gimbal, TrilliumOrion::kUdpCommandPort);
    }
}

void TrilliumGimbal::_setMaxZoom(double maxZoom)
{
    _maxZoom = static_cast<float>(qMax(1.0, maxZoom));
    emit telemetryChanged(); // maxZoom
}

void TrilliumGimbal::trackAt(double x, double y)
{
    if (!_controlsUp()) {
        qCWarning(TrilliumGimbalLog) << "Track ignored: not connected to the gimbal";
        return;
    }
    // The track start target's vertical axis is positive up (the tap is positive down), as the track box in telemetry.
    _startTrack(static_cast<float>(qBound(-0.5, x, 0.5)), static_cast<float>(-qBound(-0.5, y, 0.5)));
}

void TrilliumGimbal::_startTrack(float x, float y)
{
    // As SkyLink starts a track (capture): one gimbal command in track mode whose target is the track box position
    // in the picture, stabilized, impulse 0.5. The gimbal reports track mode ~0.1 s later. Any rate command ends the
    // track, so drop the "stop" rate commands still queued from the stick. Sent once and never re-sent: a late copy
    // would pick the spot again after the gimbal has moved. If it doesn't take, the operator taps again.
    _ratePan = 0.0f;
    _rateTilt = 0.0f;
    _zeroRateSends = 0;
    _sendPacket(toByteArray(TrilliumOrion::orionCmdPacket(x, y, TrilliumOrion::kModeTrack, true, 0.5f)));
    qCInfo(TrilliumGimbalLog) << "Track at" << x << y;
}

double TrilliumGimbal::trackBoxX() const
{
    // Telemetry gives the box as an angle from the line of sight (pan); as a fraction of the picture width:
    const double half = std::tan(static_cast<double>(_geolocate.hfovRad) / 2.0);
    return half > 0.0 ? std::tan(static_cast<double>(_geolocate.trackPosRad[0])) / (2.0 * half) : 0.0;
}

double TrilliumGimbal::trackBoxY() const
{
    // Telemetry's vertical track offset is positive down (opposite to the track start target, which is positive up:
    // in a SkyLink capture a target of +0.262 is reported as -0.100 rad, i.e. 0.256 of the picture height).
    const double half = std::tan(static_cast<double>(_geolocate.vfovRad) / 2.0);
    return half > 0.0 ? std::tan(static_cast<double>(_geolocate.trackPosRad[1])) / (2.0 * half) : 0.0;
}

void TrilliumGimbal::_stopTrack()
{
    // SkyLink ends a track with a rate command: go back to the selected stick mode, holding still.
    _sendRepeated(toByteArray(TrilliumOrion::orionCmdPacket(0.0f, 0.0f, _controlMode, true, kRateImpulseTime)));
    qCInfo(TrilliumGimbalLog) << "Track stop";
}

void TrilliumGimbal::aim(double panDeg, double tiltDeg)
{
    _pointAt(static_cast<float>(qDegreesToRadians(panDeg)), static_cast<float>(qDegreesToRadians(tiltDeg)));
}

void TrilliumGimbal::pointAtCoordinate(const QGeoCoordinate& coordinate)
{
    // Map "Point camera here" / "Point camera at coordinate". The gimbal needs the point's height: terrain at the
    // point, or (no terrain, or no answer within kGeopointTerrainTimeoutMs) the vehicle's home (takeoff) altitude.
    if (!_controlsUp() || !coordinate.isValid()) {
        qCWarning(TrilliumGimbalLog) << "Point at coordinate ignored:" << (coordinate.isValid() ? "not connected to the gimbal" : "invalid coordinate");
        return;
    }
    const int gen = ++_geopointGen;
    const QGeoCoordinate target(coordinate.latitude(), coordinate.longitude());

    auto fallback = [this, gen, target]() {
        if (gen != _geopointGen) {
            return;
        }
        ++_geopointGen;     // a late terrain reply no longer applies
        Vehicle* vehicle = qgcApp()->toolbox()->multiVehicleManager()->activeVehicle();
        const QGeoCoordinate home = vehicle ? vehicle->homePosition() : QGeoCoordinate();
        if (home.isValid() && !qIsNaN(home.altitude())) {
            _sendGeopoint(target, home.altitude(), "home altitude");
        } else {
            qCWarning(TrilliumGimbalLog) << "Point at coordinate: no terrain and no home altitude; not sent";
        }
    };

    TerrainAtCoordinateQuery* query = new TerrainAtCoordinateQuery(true /* autoDelete */);
    (void) connect(query, &TerrainAtCoordinateQuery::terrainDataReceived, this,
                   [this, gen, target, fallback](bool success, QList<double> heights) {
        if (gen != _geopointGen) {
            return;     // timed out (fallback used) or a newer request
        }
        if (success && !heights.isEmpty() && !qIsNaN(heights.first())) {
            ++_geopointGen;
            _sendGeopoint(target, heights.first(), "terrain");
        } else {
            fallback();
        }
    });
    QTimer::singleShot(kGeopointTerrainTimeoutMs, this, fallback);
    query->requestData(QList<QGeoCoordinate>{ target });
}

void TrilliumGimbal::_sendGeopoint(const QGeoCoordinate& coordinate, double altAmslM, const char* source)
{
    // The gimbal wants height above the WGS-84 ellipsoid: AMSL + the geoid height it reports.
    const double undulation = _telemetryValid ? _geolocate.geoidUndulationM : 0.0;
    const double altEllipsoid = altAmslM + undulation;
    // Any rate command ends Geopoint, so drop the "stop" rate commands still queued from the stick.
    _ratePan = 0.0f;
    _rateTilt = 0.0f;
    _zeroRateSends = 0;
    _sendRepeated(toByteArray(TrilliumOrion::geopointCmdPacket(qDegreesToRadians(coordinate.latitude()),
                                                                qDegreesToRadians(coordinate.longitude()), altEllipsoid)));
    _geopointTarget = QGeoCoordinate(coordinate.latitude(), coordinate.longitude(), altAmslM);
    emit telemetryChanged();
    qCInfo(TrilliumGimbalLog) << "Geopoint" << coordinate.latitude() << coordinate.longitude() << "ground"
                              << altAmslM << "m AMSL (" << source << "), ellipsoid" << altEllipsoid << "m";
}

void TrilliumGimbal::_setRate(float panRadPerSec, float tiltRadPerSec)
{
    _ratePan = panRadPerSec;
    _rateTilt = tiltRadPerSec;
    _lastRateCommand.start();
}

void TrilliumGimbal::_setZoomDirection(int direction)
{
    // Zoom ladder: each press steps one rung (an exact camera + zoom). Exact values need no "stop" on release (the
    // lens drives there and stops by itself), can be repeated safely on a lossy link, and never leave the lens running.
    // Held (after kZoomHoldDelayMs): see _onZoomHeld.
    const int newDirection = direction > 0 ? 1 : (direction < 0 ? -1 : 0);
    if (newDirection == _zoomDirection) {
        return;
    }
    _zoomDirection = newDirection;
    if (newDirection == 0) {
        _zoomRepeat.stop();
        return;
    }
    _zoomPressTime.start();
    _zoomStep();
    _zoomRepeat.start(kZoomHoldCheckMs);
}

void TrilliumGimbal::_onZoomHeld()
{
    // Holding: send the next rung once the lens is about halfway (in zoom ratio) to the current one, so it keeps
    // moving instead of stopping at every rung; on release it ends at most one rung past where it was. The rungs are
    // still fixed ladder values: zoom reports only pace when the next one is sent. Without usable reports, step on
    // time (kZoomHoldFallbackMs).
    if (_zoomDirection == 0 || _rung < 0 || _rung >= static_cast<int>(_zoomLadder.size())
        || _zoomPressTime.elapsed() < kZoomHoldDelayMs) {
        return;
    }
    const ZoomRung& target = _zoomLadder[_rung];
    const double lens = _zoomOf(target.camera, 500);
    bool advance = false;
    if (lens > 0.0 && _rungSentTime.isValid() && _cameraZoomAge[target.camera].elapsed() < _rungSentTime.elapsed()) {
        // From where the step started (the previous rung on this camera, or one ladder step below/above it).
        const double from = (_rungFrom.camera == target.camera && _rungFrom.zoom > 0.0f)
                                ? static_cast<double>(_rungFrom.zoom)
                                : static_cast<double>(target.zoom) / (_zoomDirection > 0 ? 1.4 : 1.0 / 1.4);
        const double span = std::log(static_cast<double>(target.zoom) / from);
        const double done = std::log(lens / from);
        // Only a lens coming from the step's start counts (just after a camera switch the new camera's lens may come
        // from the far side of the target, e.g. still at 19x); otherwise wait for the time fallback.
        const double progress = qAbs(span) < 1e-3 ? 1.0 : done / span;
        advance = progress >= 0.5 && progress <= 2.0;
        if (!advance && _rungSentTime.elapsed() >= kZoomHoldFallbackMs) {
            advance = true;
        }
    } else if (_rungSentTime.isValid() && _rungSentTime.elapsed() >= kZoomHoldFallbackMs) {
        advance = true;
    }
    if (advance) {
        _zoomStep();
    }
}

std::vector<TrilliumGimbal::ZoomRung> TrilliumGimbal::_ladderFor(int camera) const
{
    // HD40-LVV EO: camera 0 (wide, 1.16x .. 4.80x) then camera 1 (1.00x .. 19.2x), steps of ~x1.4. QGC names the
    // camera for each rung. The rungs next to the switch stay just inside the ends of the ranges (4.6x, 1.1x): the
    // gimbal switches cameras by itself when camera 0 is driven to 4.80x or camera 1 to 1.00x, and the repeats of
    // the same command would then pull it back.
    std::vector<ZoomRung> ladder;
    const float maxZoom = qMax(1.0f, _maxZoom);
    auto add = [&](int cam, std::initializer_list<float> zooms) {
        for (float z : zooms) {
            if (z <= maxZoom + 0.001f) {
                ladder.push_back({cam, z});
            }
        }
    };
    if (camera == kWideEoCameraIndex || camera == kNarrowEoCameraIndex) {
        add(kWideEoCameraIndex,   {1.0f, 1.4f, 2.0f, 2.8f, 4.0f, 4.6f});
        add(kNarrowEoCameraIndex, {1.1f, 1.5f, 2.1f, 2.9f, 4.0f, 5.6f, 8.0f, 11.0f, 16.0f, 19.2f});
    } else {
        // Any other camera (IR): its own ladder up to the Video settings maximum.
        for (float z = 1.0f; z <= maxZoom + 0.001f; z *= 1.4142f) {
            ladder.push_back({camera, std::round(z * 10.0f) / 10.0f});
        }
    }
    return ladder;
}

void TrilliumGimbal::_zoomStep()
{
    if (!_controlsUp() || _zoomDirection == 0) {
        return;
    }
    const int onScreen = (_telemetryValid && _telemetryCamera >= 0 && !_cameraSwitchPending) ? _telemetryCamera : _zoomCamera();
    const std::vector<ZoomRung> ladder = _ladderFor(onScreen);
    if (ladder.empty()) {
        return;
    }

    // QGC keeps its own place on the ladder; the gimbal's zoom reports are display only. They are used just to find the
    // starting rung: on the first press, and when the camera on screen is not the one the ladder is on (EO/IR switch,
    // another controller) and QGC hasn't sent a rung recently (so not our own camera switch still in progress).
    const bool sameLadder = _rung >= 0 && _rung < static_cast<int>(_zoomLadder.size()) && _zoomLadder.size() == ladder.size()
                            && _zoomLadder[0].camera == ladder[0].camera;
    const bool rungCameraOnScreen = sameLadder && _zoomLadder[_rung].camera == onScreen;
    const bool recentlySent = _rungSentTime.isValid() && _rungSentTime.elapsed() < kLadderResyncMs;
    if (!sameLadder || (!rungCameraOnScreen && !recentlySent)) {
        _zoomLadder = ladder;
        const double current = _zoomOf(onScreen, 10000);
        const double z = current > 0.0 ? current : 1.0;
        // Start so that the step goes to the next rung past the current zoom in the direction pressed: zoom in from
        // the highest rung at or below it, zoom out from the lowest rung at or above it (5% tolerance).
        int first = -1, last = -1, below = -1, above = -1;
        for (int i = 0; i < static_cast<int>(_zoomLadder.size()); ++i) {
            if (_zoomLadder[i].camera != onScreen) {
                continue;
            }
            if (first < 0) {
                first = i;
            }
            last = i;
            const double rz = static_cast<double>(_zoomLadder[i].zoom);
            if (rz <= z * 1.05) {
                below = i;
            }
            if (above < 0 && rz >= z / 1.05) {
                above = i;
            }
        }
        if (first < 0) {
            first = last = 0;
        }
        _rung = _zoomDirection > 0 ? (below >= 0 ? below : first) : (above >= 0 ? above : last);
        qCDebug(TrilliumGimbalLog) << "Zoom ladder from camera" << onScreen << "at" << z << "x: rung" << _rung;
    }

    const int next = qBound(0, _rung + _zoomDirection, static_cast<int>(_zoomLadder.size()) - 1);
    if (next == _rung) {
        return;     // at the end of the ladder
    }
    _rungFrom = _zoomLadder[_rung];
    _rung = next;
    _sendRung();
}

void TrilliumGimbal::_sendRung()
{
    const ZoomRung& rung = _zoomLadder[_rung];
    // As SkyLink sends it: camera + zoom, KeepActiveCamera clear (switches to that camera if needed).
    const QByteArray packet = toByteArray(TrilliumOrion::cameraStatePacket(rung.zoom, -1.0f, false,
                                                                           static_cast<uint8_t>(rung.camera)));
    _sendPacket(packet);
    _rungSentTime.start();
    if (rung.camera != _activeCamera) {
        _cameraIndex = rung.camera;
        _cameraSwitchPending = true;
        _cameraSwitchTime.start();
    }
    // Repeat for the lossy link; a newer rung cancels the repeats of this one (a late repeat would undo it).
    const int gen = ++_zoomGen;
    for (int i = 1; i < kOneShotRepeats; ++i) {
        QTimer::singleShot(i * kOneShotSpacingMs, this, [this, packet, gen]() {
            if (gen == _zoomGen) {
                _sendPacket(packet);
            }
        });
    }
    qCDebug(TrilliumGimbalLog) << "Zoom rung" << _rung << "camera" << rung.camera << rung.zoom << "x";
}

double TrilliumGimbal::totalZoom() const
{
    // One zoom number across both EO cameras, from the field of view: 1 = the wide camera's widest view.
    if ((_activeCamera == kWideEoCameraIndex || _activeCamera == kNarrowEoCameraIndex) && _widestHfovDeg > 0.0
        && _hfovDeg > 0.01 && _telemetryValid) {
        return qMax(1.0, std::tan(qDegreesToRadians(_widestHfovDeg) / 2.0) / std::tan(qDegreesToRadians(_hfovDeg) / 2.0));
    }
    return _reportedZoom;
}

double TrilliumGimbal::totalMaxZoom() const
{
    if ((_activeCamera == kWideEoCameraIndex || _activeCamera == kNarrowEoCameraIndex) && _widestHfovDeg > 0.0
        && _narrowestHfovDeg > 0.0) {
        return std::tan(qDegreesToRadians(_widestHfovDeg) / 2.0) / std::tan(qDegreesToRadians(_narrowestHfovDeg) / 2.0);
    }
    return static_cast<double>(_maxZoom);
}

void TrilliumGimbal::_learnEoCamera()
{
    // Widest view of the wide EO camera and narrowest of the long one, for the combined zoom number (saved).
    if (_hfovDeg <= 0.01 || _hfovDeg >= 179.0) {
        return;
    }
    bool changed = false;
    if (_activeCamera == kWideEoCameraIndex && _hfovDeg > _widestHfovDeg + 0.01) {
        _widestHfovDeg = _hfovDeg;
        changed = true;
    } else if (_activeCamera == kNarrowEoCameraIndex && (_narrowestHfovDeg <= 0.0 || _hfovDeg < _narrowestHfovDeg - 0.001)) {
        _narrowestHfovDeg = _hfovDeg;
        changed = true;
    }
    if (changed && (!_eoSaveTime.isValid() || _eoSaveTime.elapsed() > 5000)) {
        _saveEoLearning();
    }
}

void TrilliumGimbal::_loadEoLearning()
{
    QSettings settings;
    settings.beginGroup(QStringLiteral("TrilliumGimbal"));
    _widestHfovDeg = settings.value(QStringLiteral("eoWidestHfov"), 0.0).toDouble();
    _narrowestHfovDeg = settings.value(QStringLiteral("eoNarrowestHfov"), 0.0).toDouble();
}

void TrilliumGimbal::_saveEoLearning()
{
    QSettings settings;
    settings.beginGroup(QStringLiteral("TrilliumGimbal"));
    settings.setValue(QStringLiteral("eoWidestHfov"), _widestHfovDeg);
    settings.setValue(QStringLiteral("eoNarrowestHfov"), _narrowestHfovDeg);
    _eoSaveTime.start();
}

int TrilliumGimbal::_zoomCamera() const
{
    // Zoom the camera that is actually on screen (as reported), else the one we last selected. Right after a
    // switch, the one we switched to.
    if (_cameraSwitchPending && _cameraSwitchTime.elapsed() <= kCameraSwitchTimeoutMs) {
        return _cameraIndex;
    }
    return _activeCamera >= 0 ? _activeCamera : _cameraIndex;
}

void TrilliumGimbal::setControlMode(int mode)
{
    if (mode != TrilliumOrion::kModeRate && mode != TrilliumOrion::kModeGeoRate && mode != TrilliumOrion::kModeScene) {
        qCWarning(TrilliumGimbalLog) << "Unsupported control mode" << mode;
        return;
    }
    if (_controlMode != mode) {
        _controlMode = static_cast<uint8_t>(mode);
        QSettings settings;
        settings.beginGroup(QStringLiteral("TrilliumGimbal"));
        settings.setValue(QStringLiteral("controlMode"), mode);
        emit controlModeChanged();
        qCInfo(TrilliumGimbalLog) << "Control mode" << Qt::hex << mode;
    }
    // Put the gimbal in the mode now (holding still), not only at the next stick movement.
    if (_controlsUp() && qAbs(_ratePan) <= kMinRateRadPerSec && qAbs(_rateTilt) <= kMinRateRadPerSec) {
        _sendRepeated(toByteArray(TrilliumOrion::orionCmdPacket(0.0f, 0.0f, _controlMode, true, kRateImpulseTime)));
    }
}

void TrilliumGimbal::cycleControlMode()
{
    switch (_controlMode) {
    case TrilliumOrion::kModeRate:    setControlMode(TrilliumOrion::kModeGeoRate); break;
    case TrilliumOrion::kModeGeoRate: setControlMode(TrilliumOrion::kModeScene);   break;
    default:                          setControlMode(TrilliumOrion::kModeRate);    break;
    }
}

double TrilliumGimbal::_zoomOf(int camera, qint64 maxAgeMs) const
{
    if (camera < 0 || camera >= kMaxCameras || !_cameraZoomAge[camera].isValid()
        || _cameraZoomAge[camera].elapsed() > maxAgeMs) {
        return 0.0;
    }
    return _cameraZoom[camera];
}

void TrilliumGimbal::_selectCamera(int index)
{
    if (index < 0 || index > 127) {
        return;
    }
    _cameraIndex = index;
    _sendRepeated(toByteArray(TrilliumOrion::cameraSwitchPacket(static_cast<uint8_t>(index))));
    qCDebug(TrilliumGimbalLog) << "Switch to camera" << index;
    if (_activeCamera != index) {
        _cameraSwitchPending = true;    // zoom commands go to the new camera from now on
        _cameraSwitchTime.start();
    }
}

void TrilliumGimbal::_setActiveCamera(int index)
{
    _activeCamera = index;
    if (_cameraSwitchPending && (index == _cameraIndex || _cameraSwitchTime.elapsed() > kCameraSwitchTimeoutMs)) {
        _cameraSwitchPending = false;
    }
}

void TrilliumGimbal::_runFlatFieldCorrection()
{
    if (!_controlsUp()) {
        qCWarning(TrilliumGimbalLog) << "FFC ignored: not connected to the gimbal";
        return;
    }
    // FFC_AUTO: the gimbal turns the IR camera to its black body, calibrates, then carries on. Pan/tilt targets unused.
    _sendRepeated(toByteArray(TrilliumOrion::orionCmdPacket(0.0f, 0.0f, TrilliumOrion::kModeFfcAuto, false, 0.0f)));
    qCInfo(TrilliumGimbalLog) << "Flat field correction (IR)";
}

void TrilliumGimbal::_pointAt(float panRad, float tiltRad)
{
    // Position mode w.r.t. the mount; cancels any rate motion in progress.
    _ratePan = 0.0f;
    _rateTilt = 0.0f;
    _zeroRateSends = 0;
    _sendRepeated(toByteArray(TrilliumOrion::orionCmdPacket(panRad, tiltRad, TrilliumOrion::kModePosition, false, 0.0f)));
    qCDebug(TrilliumGimbalLog) << "Point at pan" << qRadiansToDegrees(panRad) << "tilt" << qRadiansToDegrees(tiltRad);
}

double TrilliumGimbal::_rateScale() const
{
    // Zoom damping: divide the stick rate by the zoom, so a stick movement sweeps the same share of the picture at any
    // zoom (full stick = the max rate at the widest view). EO: the combined zoom from the field of view across both
    // cameras; IR: the zoom the camera reports.
    const double zoom = totalZoom();
    if (!(zoom > 1.0)) {
        return 1.0;
    }
    return qMax(kMinRateScale, 1.0 / zoom);
}

void TrilliumGimbal::_onControlTick()
{
    if (!_controlsUp()) {
        return;
    }

    // Safety: if whoever is driving the rate goes quiet (joystick unplugged, vehicle disconnected, a lost button
    // release...), stop instead of moving forever.
    if ((_ratePan != 0.0f || _rateTilt != 0.0f) && _lastRateCommand.isValid() && _lastRateCommand.elapsed() > kRateTimeoutMs) {
        qCDebug(TrilliumGimbalLog) << "No rate command for" << kRateTimeoutMs << "ms; stopping";
        _ratePan = 0.0f;
        _rateTilt = 0.0f;
    }

    // Pan/tilt: stream stabilized rate commands while moving, then a few "stop" commands. The rate is damped with
    // zoom (see _rateScale).
    const bool moving = qAbs(_ratePan) > kMinRateRadPerSec || qAbs(_rateTilt) > kMinRateRadPerSec;
    if (moving) {
        const float scale = static_cast<float>(_rateScale());
        _sendPacket(toByteArray(TrilliumOrion::orionCmdPacket(_ratePan * scale, _rateTilt * scale, _controlMode, true,
                                                              kRateImpulseTime)));
        _zeroRateSends = kZeroRateRepeats;
    } else if (_zeroRateSends > 0) {
        _sendPacket(toByteArray(TrilliumOrion::orionCmdPacket(0.0f, 0.0f, _controlMode, true, kRateImpulseTime)));
        _zeroRateSends--;
    }
}

void TrilliumGimbal::_requestRecording(RecordingRequest request)
{
    if (!_controlsUp()) {
        qCWarning(TrilliumGimbalLog) << "Recording command ignored: not connected to the gimbal";
        return;
    }
    if (_pendingRecording != RecordingRequest::None) {
        qCDebug(TrilliumGimbalLog) << "Recording command already pending; ignored";
        return;
    }
    // Ask for the recorder's current settings first so the command only changes the recording flag.
    _pendingRecording = request;
    _sendRepeated(toByteArray(TrilliumOrion::buildPacket(TrilliumOrion::kPktVideoRecordStatus)));
    _recordStatusTimeout.start();
}

void TrilliumGimbal::_onVideoRecordStatus(const TrilliumOrion::VideoRecordStatus& status)
{
    const bool wasRecording = _haveRecordStatus && _recordStatus.recordingEnabled;
    _recordStatus = status;
    _haveRecordStatus = true;
    _recordStatusAge.start();
    emit telemetryChanged();
    if (status.recordingEnabled != wasRecording) {
        qCInfo(TrilliumGimbalLog) << "Onboard recording" << (status.recordingEnabled ? "on" : "off")
                                  << "- disk used" << qRound(status.diskConsumption * 100.0f) << "%";
    }
    if (status.diskFull) {
        qCWarning(TrilliumGimbalLog) << "Gimbal recorder disk is full";
    }
    if (_pendingRecording != RecordingRequest::None) {
        const bool enable = (_pendingRecording == RecordingRequest::Toggle) ? !status.recordingEnabled
                                                                             : (_pendingRecording == RecordingRequest::On);
        _pendingRecording = RecordingRequest::None;
        _recordStatusTimeout.stop();
        _sendRecordingCommand(enable);
    } else if (_recordVerifyState == RecordVerify::Asked) {
        // Check that the gimbal did what we asked; re-send if not (the command may have been lost on the radio link).
        if (status.recordingEnabled == _recordingCommanded) {
            _recordVerifyState = RecordVerify::None;
            _recordVerify.stop();
            emit telemetryChanged();
        } else if (_recordVerifyTries < kRecordRetries) {
            qCWarning(TrilliumGimbalLog) << "Recorder still" << (status.recordingEnabled ? "on" : "off") << "; re-sending command";
            _sendRecordingCommand(_recordingCommanded, true);
        } else {
            _recordVerifyState = RecordVerify::None;
            _recordVerify.stop();
            emit telemetryChanged(); // shows what the gimbal actually reports
            qCWarning(TrilliumGimbalLog) << "Gimbal did not" << (_recordingCommanded ? "start" : "stop") << "recording after"
                                         << kRecordRetries << "retries";
        }
    }
}

bool TrilliumGimbal::_currentRecordingState() const
{
    // While a command is being confirmed, what we commanded (late duplicate status replies still show the old
    // state). Otherwise whichever is newer: the gimbal's last recorder status, or the last command we sent (status
    // replies can be lost, and toggling from a stale status would send the wrong command).
    if (_recordVerifyState != RecordVerify::None) {
        return _recordingCommanded;
    }
    if (_haveRecordStatus && (!_recordCommandAge.isValid() || _recordStatusAge.elapsed() <= _recordCommandAge.elapsed())) {
        return _recordStatus.recordingEnabled;
    }
    return _recordingCommanded;
}

void TrilliumGimbal::_onRecordVerifyTimer()
{
    if (_recordVerifyState == RecordVerify::None || !_controlsUp()) {
        _recordVerifyState = RecordVerify::None;
        return;
    }
    if (_recordVerifyState == RecordVerify::Asked && _recordVerifyTries >= kRecordRetries) {
        _recordVerifyState = RecordVerify::None;
        emit telemetryChanged();
        qCWarning(TrilliumGimbalLog) << "No recorder status from the gimbal; can't confirm recording"
                                     << (_recordingCommanded ? "started" : "stopped");
        return;
    }
    if (_recordVerifyState == RecordVerify::Asked) {
        ++_recordVerifyTries;   // no reply: ask again (counts as a try)
    }
    _recordVerifyState = RecordVerify::Asked;
    _sendRepeated(toByteArray(TrilliumOrion::buildPacket(TrilliumOrion::kPktVideoRecordStatus)));
    _recordVerify.start(kRecordVerifyMs);
}

void TrilliumGimbal::_setLocalRecording(bool on)
{
    // Record button (on screen or joystick): QGC also records the video it receives, to the Video save path in its
    // own settings and format, alongside the gimbal's onboard recording. Kept going until the button stops it: if the
    // video drops, QGC's recording ends, and it is started again (a new file) once video is back.
    if (!_videoManager) {
        return;
    }
    _localRecordingWanted = on;
    _localRecordAttempt.invalidate();
    if (on) {
        _localRecordTimer.start();
        _keepLocalRecording();
    } else {
        _localRecordTimer.stop();
        if (_videoManager->recording()) {
            _videoManager->stopRecording();
            qCInfo(TrilliumGimbalLog) << "Local recording stopped";
        }
    }
}

void TrilliumGimbal::_keepLocalRecording()
{
    if (!_localRecordingWanted || !_videoManager || _videoManager->recording() || !_videoManager->streaming()) {
        return;     // not wanted, already recording, or no video yet (checked again every second)
    }
    if (_localRecordAttempt.isValid() && _localRecordAttempt.elapsed() < kLocalRecordRetryMs) {
        return;     // a start is still on its way
    }
    if (qgcApp()->toolbox()->settingsManager()->appSettings()->videoSavePath().isEmpty()) {
        // QGC shows its own "save path must be specified" message; don't repeat it every few seconds.
        _localRecordingWanted = false;
        _localRecordTimer.stop();
    }
    _localRecordAttempt.start();
    _videoManager->startRecording();
    qCInfo(TrilliumGimbalLog) << "Local recording started";
}

void TrilliumGimbal::_sendRecordingCommand(bool enable, bool retry)
{
    TrilliumOrion::VideoRecordSettings settings; // defaults: OBR on, cameras 0 and 1, 6000 kbps, KLV unchanged
    if (_haveRecordStatus) {
        // Keep everything the gimbal already has; only the recording flag changes.
        settings.enableUdpStream = _recordStatus.udpEnabled;
        settings.enableKlvData = _recordStatus.klvData;
        settings.enableOrionData = _recordStatus.orionData;
        settings.udpDestIp = _recordStatus.udpDestIp;
        settings.udpPort = _recordStatus.udpPort;
        bool anyCamera = false;
        for (int i = 0; i < 4; ++i) {
            settings.bitrateKbps[i] = _recordStatus.cameraBitrateKbps[i]; // 0 -> default in the encoder
            if (i < 3 || _recordStatus.hasCamera3) {
                settings.enableCamera[i] = _recordStatus.cameraEnabled[i];
                anyCamera = anyCamera || settings.enableCamera[i];
            }
        }
        if (!anyCamera) { // nothing selected: record EO and IR
            settings.enableCamera[0] = true;
            settings.enableCamera[1] = true;
        }
    }
    settings.enableObr = true;
    settings.enableRecording = enable;
    _recordingCommanded = enable;
    _recordCommandAge.start();
    if (!retry) {
        _setLocalRecording(enable);
    }
    _sendRepeated(toByteArray(TrilliumOrion::videoRecordCmdPacket(settings)));
    qCInfo(TrilliumGimbalLog) << (enable ? "Start" : "Stop") << "onboard recording" << (retry ? "(retry)" : "");
    emit telemetryChanged(); // recording

    // Then ask the gimbal what it did, and re-send until it matches (see _onVideoRecordStatus).
    if (retry) {
        ++_recordVerifyTries;
    } else {
        _recordVerifyTries = 0;
    }
    _recordVerifyState = RecordVerify::Waiting;
    _recordVerify.start(kRecordVerifyMs);
}

void TrilliumGimbal::_sendTrackCommand(TrilliumOrion::TrackCommand command, float x, float y, float resize, int32_t index)
{
    const QByteArray packet = toByteArray(TrilliumOrion::trackCmdPacket(command, x, y, index, resize));
    // Start/stop set a state and can be repeated; nudge/resize are relative, so send those once.
    const bool repeatable = command == TrilliumOrion::TrackCommand::StartPrimary ||
                            command == TrilliumOrion::TrackCommand::StopAll;
    if (repeatable) {
        _sendRepeated(packet);
    } else {
        _sendPacket(packet);
    }
    qCDebug(TrilliumGimbalLog) << "Track command" << static_cast<int>(command) << x << y << resize;
}

// ---------------------------------------------------------------------------------------------------------------------
// Public commands. Safe from any thread (joystick handlers run on the joystick thread); queued to the gimbal on the
// main thread, and dropped if there is no gimbal.
// ---------------------------------------------------------------------------------------------------------------------

template<typename Func>
void TrilliumGimbal::_onGimbalThread(Func func)
{
    TrilliumGimbal* const gimbal = s_instance.loadAcquire();
    if (gimbal) {
        QMetaObject::invokeMethod(gimbal, [gimbal, func]() { func(gimbal); }, Qt::QueuedConnection);
    }
}

void TrilliumGimbal::setPanTiltRate(float panDegPerSec, float tiltDegPerSec)
{
    const float pan = static_cast<float>(qDegreesToRadians(static_cast<double>(panDegPerSec)));
    const float tilt = static_cast<float>(qDegreesToRadians(static_cast<double>(tiltDegPerSec)));
    _onGimbalThread([pan, tilt](TrilliumGimbal* gimbal) { gimbal->_setRate(pan, tilt); });
}

void TrilliumGimbal::setZoomDirection(int direction)
{
    _onGimbalThread([direction](TrilliumGimbal* gimbal) { gimbal->_setZoomDirection(direction); });
}

void TrilliumGimbal::selectCamera(int index)
{
    _onGimbalThread([index](TrilliumGimbal* gimbal) { gimbal->_selectCamera(index); });
}

constexpr int TrilliumGimbal::kVisibleCameraIndex;
constexpr int TrilliumGimbal::kInfraredCameraIndex;

void TrilliumGimbal::selectCameraKind(CameraKind kind)
{
    selectCamera(kind == CameraKind::Infrared ? kInfraredCameraIndex : kVisibleCameraIndex);
}

void TrilliumGimbal::pointAt(float panDeg, float tiltDeg)
{
    const float pan = static_cast<float>(qDegreesToRadians(static_cast<double>(panDeg)));
    const float tilt = static_cast<float>(qDegreesToRadians(static_cast<double>(tiltDeg)));
    _onGimbalThread([pan, tilt](TrilliumGimbal* gimbal) { gimbal->_pointAt(pan, tilt); });
}

void TrilliumGimbal::setRecording(bool enable)
{
    _onGimbalThread([enable](TrilliumGimbal* gimbal) {
        gimbal->_requestRecording(enable ? RecordingRequest::On : RecordingRequest::Off);
    });
}

void TrilliumGimbal::toggleRecording()
{
    _onGimbalThread([](TrilliumGimbal* gimbal) { gimbal->_requestRecording(RecordingRequest::Toggle); });
}

void TrilliumGimbal::nextControlMode()
{
    _onGimbalThread([](TrilliumGimbal* gimbal) { gimbal->cycleControlMode(); });
}

void TrilliumGimbal::selectControlMode(int mode)
{
    _onGimbalThread([mode](TrilliumGimbal* gimbal) { gimbal->setControlMode(mode); });
}

void TrilliumGimbal::startTracking(float x, float y)
{
    const float cx = qBound(-0.5f, x, 0.5f);
    const float cy = qBound(-0.5f, y, 0.5f);
    _onGimbalThread([cx, cy](TrilliumGimbal* gimbal) { gimbal->_startTrack(cx, cy); });
}

void TrilliumGimbal::stopTracking()
{
    _onGimbalThread([](TrilliumGimbal* gimbal) { gimbal->_stopTrack(); });
}

void TrilliumGimbal::nudgeTracking(float dx, float dy)
{
    _onGimbalThread([dx, dy](TrilliumGimbal* gimbal) {
        gimbal->_sendTrackCommand(TrilliumOrion::TrackCommand::NudgeByIndex, dx, dy, 0.0f, kTrackBoxIndex);   // as SkyLink
    });
}

void TrilliumGimbal::resizeTracking(float delta)
{
    _onGimbalThread([delta](TrilliumGimbal* gimbal) {
        gimbal->_sendTrackCommand(TrilliumOrion::TrackCommand::ResizeByIndex, 0.0f, 0.0f, delta, kTrackBoxIndex);  // as SkyLink
    });
}
