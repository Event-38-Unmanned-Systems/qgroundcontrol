#pragma once

#include <QtCore/QElapsedTimer>
#include <QtCore/QLoggingCategory>
#include <QtCore/QObject>
#include <QtCore/QTimer>
#include <QtNetwork/QHostAddress>
#include <QtPositioning/QGeoCoordinate>

#include "TrilliumOrionProtocol.h"

class QUdpSocket;
class VideoManager;
class VideoSettings;

Q_DECLARE_LOGGING_CATEGORY(TrilliumGimbalLog)

/// Trillium (Orion) gimbal: starts its video and drives it from the joystick. Created by VideoManager.
///
/// All UDP, like SkyLink's "UDP" mode (from a capture of it):
///  - Discovery: version request broadcast to the gimbal's port 8745, answered on 8746 (skipped with a fixed IP).
///  - Everything else: from our port 8748 to the gimbal's port 8748; its replies and telemetry come back on 8748.
///
/// Video: the gimbal only streams after it is told where to send video, so this sends an OrionNetworkVideo packet
/// pointing the stream at QGC's video UDP port (this PC's address on the route to the gimbal), and re-sends it every
/// few seconds until QGC actually receives video. There is no periodic keep-alive: the gimbal streams telemetry to
/// us (~10 Hz), which shows the link is alive. If it goes quiet for kLinkTimeoutMs, one request is sent (and a gimbal
/// found by broadcast is searched for again).
///
/// Telemetry: GeolocateTelemetry, CameraState and recorder status are decoded into the properties below.
///
/// Control: pan/tilt and zoom are streamed while active; one-shot state commands are sent kOneShotRepeats times.
/// They are gimbal-level commands; mapping joystick input to them is the joystick code's job.
///
/// Configured from Video settings (auto-start toggle, gimbal IP, UDP port, max zoom) and follows changes to them.
class TrilliumGimbal : public QObject
{
    Q_OBJECT

    // ---- Telemetry from the gimbal (main thread; telemetryChanged at up to ~10 Hz) ----
    Q_PROPERTY(bool             telemetryValid      READ telemetryValid     NOTIFY telemetryChanged)
    Q_PROPERTY(double           pan                 READ pan                NOTIFY telemetryChanged)   ///< deg
    Q_PROPERTY(double           tilt                READ tilt               NOTIFY telemetryChanged)   ///< deg
    Q_PROPERTY(double           hfov                READ hfov               NOTIFY telemetryChanged)   ///< deg
    Q_PROPERTY(double           vfov                READ vfov               NOTIFY telemetryChanged)   ///< deg
    Q_PROPERTY(double           zoom                READ zoom               NOTIFY telemetryChanged)   ///< 1 = full wide
    Q_PROPERTY(int              activeCamera        READ activeCamera       NOTIFY telemetryChanged)   ///< -1 unknown
    Q_PROPERTY(bool             infraredActive      READ infraredActive     NOTIFY telemetryChanged)
    Q_PROPERTY(int              mode                READ mode               NOTIFY telemetryChanged)   ///< OrionMode_t
    Q_PROPERTY(QGeoCoordinate   gimbalCoordinate    READ gimbalCoordinate   NOTIFY telemetryChanged)   ///< AMSL; invalid without GPS
    Q_PROPERTY(QGeoCoordinate   targetCoordinate    READ targetCoordinate   NOTIFY telemetryChanged)   ///< where the camera looks; invalid without range data
    Q_PROPERTY(QGeoCoordinate   geopointTarget      READ geopointTarget     NOTIFY telemetryChanged)   ///< last Geopoint sent (AMSL)
    Q_PROPERTY(bool             trackActive         READ trackActive        NOTIFY telemetryChanged)
    /// Track box centre in the picture (from telemetry): fraction from the picture centre (+x right, +y down,
    /// -0.5 .. 0.5); coasting = the tracker has briefly lost the target.
    Q_PROPERTY(bool             trackBoxValid       READ trackBoxValid      NOTIFY telemetryChanged)
    Q_PROPERTY(double           trackBoxX           READ trackBoxX          NOTIFY telemetryChanged)
    Q_PROPERTY(double           trackBoxY           READ trackBoxY          NOTIFY telemetryChanged)
    Q_PROPERTY(bool             trackCoasting       READ trackCoasting      NOTIFY telemetryChanged)
    Q_PROPERTY(bool             recording           READ recording          NOTIFY telemetryChanged)
    Q_PROPERTY(double           recorderDiskUsed    READ recorderDiskUsed   NOTIFY telemetryChanged)   ///< 0..1

    // ---- For the Fly view camera controls ----
    /// A gimbal has answered since Trillium was enabled (stays true through link loss; false when disabled).
    Q_PROPERTY(bool             present             READ present            NOTIFY presentChanged)
    /// LinkLive: telemetry within kTelemetryTimeoutMs; LinkStale: no telemetry for that long; LinkLost: nothing at
    /// all for kLinkTimeoutMs.
    Q_PROPERTY(int              linkState           READ linkState          NOTIFY telemetryChanged)
    Q_PROPERTY(double           maxZoom             READ maxZoom            NOTIFY telemetryChanged)
    /// One zoom number across both EO cameras (1 = the wide camera's widest view), from the field of view; the
    /// camera's own zoom until the widest view has been seen (and for IR).
    /// Mode the joystick drives the gimbal in: Rate (0x10), Geo rate (0x11) or Scene (0x30). Saved.
    Q_PROPERTY(int              controlMode         READ controlMode        NOTIFY controlModeChanged)
    Q_PROPERTY(double           totalZoom           READ totalZoom          NOTIFY telemetryChanged)
    Q_PROPERTY(double           totalMaxZoom        READ totalMaxZoom       NOTIFY telemetryChanged)

public:
    TrilliumGimbal(VideoSettings* settings, VideoManager* videoManager);
    ~TrilliumGimbal() override;

    /// The gimbal created by VideoManager (main thread only), or nullptr.
    static TrilliumGimbal* instance();

    bool            telemetryValid  () const { return _telemetryValid; }
    double          pan             () const { return _panDeg; }
    double          tilt            () const { return _tiltDeg; }
    double          hfov            () const { return _hfovDeg; }
    double          vfov            () const { return _vfovDeg; }
    double          zoom            () const { return _reportedZoom; }
    int             activeCamera    () const { return _activeCamera; }
    bool            infraredActive  () const { return _activeCamera == kInfraredCameraIndex; }
    int             mode            () const { return _mode; }
    QGeoCoordinate  gimbalCoordinate() const { return _gimbalCoordinate; }
    QGeoCoordinate  targetCoordinate() const { return _targetCoordinate; }
    QGeoCoordinate  geopointTarget  () const { return _geopointTarget; }
    bool            trackActive     () const { return _trackActive; }
    bool            trackBoxValid   () const { return _telemetryValid && _geolocate.hasTrack && _geolocate.trackActive && _geolocate.trackSize > 0.0f; }
    double          trackBoxX       () const;
    double          trackBoxY       () const;
    bool            trackCoasting   () const { return _geolocate.hasTrack && _geolocate.trackCoasting; }
    bool            recording       () const { return _currentRecordingState(); }
    double          recorderDiskUsed() const { return _haveRecordStatus ? _recordStatus.diskConsumption : 0.0; }
    /// Last raw GeolocateTelemetry (velocity, image rotation, track details, ...).
    const TrilliumOrion::GeolocateTelemetry& lastGeolocateTelemetry() const { return _geolocate; }

    enum LinkState { LinkLive = 0, LinkStale = 1, LinkLost = 2 };
    Q_ENUM(LinkState)
    bool            present         () const { return _present; }
    int             linkState       () const { return _telemetryValid ? LinkLive : (_contact ? LinkStale : LinkLost); }
    double          maxZoom         () const { return static_cast<double>(_maxZoom); }
    double          totalZoom       () const;
    int             controlMode     () const { return _controlMode; }
    /// Select the joystick control mode (TrilliumOrion::kModeRate / kModeGeoRate / kModeScene); others are ignored.
    Q_INVOKABLE void setControlMode(int mode);
    /// Rate -> Geo rate -> Scene -> Rate.
    Q_INVOKABLE void cycleControlMode();
    double          totalMaxZoom    () const;

    // ---- Controls for QML (main thread) ----
    /// Zoom button: +1 in, -1 out (one ladder step at once, more while held), 0 = released.
    Q_INVOKABLE void zoomButton(int direction) { _setZoomDirection(direction); }
    Q_INVOKABLE void showInfrared(bool infrared) { _selectCamera(infrared ? kInfraredCameraIndex : kVisibleCameraIndex); }
    /// Switch EO <-> IR (from the camera the gimbal reports active).
    Q_INVOKABLE void toggleInfrared() { showInfrared(!infraredActive()); }
    /// Thermal calibration: flat field correction (the gimbal turns the IR camera to its black body briefly).
    Q_INVOKABLE void flatFieldCorrection() { _runFlatFieldCorrection(); }
    /// Point at pan/tilt w.r.t. the mount, degrees (tilt -90 = straight down).
    Q_INVOKABLE void aim(double panDeg, double tiltDeg);
    /// Point the camera at a map coordinate and keep it there (gimbal Geopoint mode). Ground height from terrain at
    /// the point, else the vehicle's home (takeoff) altitude.
    Q_INVOKABLE void pointAtCoordinate(const QGeoCoordinate& coordinate);
    Q_INVOKABLE void toggleOnboardRecording() { _requestRecording(RecordingRequest::Toggle); }
    /// Start tracking what is at (x, y) in the picture: fraction from the centre, -0.5 .. 0.5 (+x right, +y down).
    Q_INVOKABLE void trackAt(double x, double y);

signals:
    void telemetryChanged();
    void presentChanged();
    void controlModeChanged();

public:

    // ---- Gimbal commands. Safe to call from any thread; do nothing if there is no gimbal. ----
    /// Stabilized pan/tilt rate, deg/s (pan + = right, tilt + = up). Call it repeatedly while moving: the gimbal
    /// stops by itself if no rate command arrives for kRateTimeoutMs.
    static void setPanTiltRate(float panDegPerSec, float tiltDegPerSec);
    /// Zoom button (thread safe): +1 in, -1 out, one zoom ladder step per press and more while held; 0 = released.
    static void setZoomDirection(int direction);
    /// Switch the active camera by index (the order the gimbal reports; not necessarily EO = 0, IR = 1).
    static void selectCamera(int index);
    /// Switch to the visible (EO) or infrared (IR) camera (kVisibleCameraIndex / kInfraredCameraIndex).
    enum class CameraKind { Visible, Infrared };
    static void selectCameraKind(CameraKind kind);

    /// HD40-LV camera indexes (the order the gimbal numbers its cameras; 0 and 1 are both visible).
    static constexpr int kVisibleCameraIndex = 0;
    static constexpr int kInfraredCameraIndex = 2;
    /// Point at a pan/tilt angle w.r.t. the mount, degrees (tilt -90 = straight down).
    static void pointAt(float panDeg, float tiltDeg);

    /// Onboard recording (the gimbal's own recorder, if fitted). The gimbal's current recorder settings (onboard
    /// UDP stream, cameras, bitrates) are read first and kept; only the recording flag changes.
    static void setRecording(bool enable);
    static void toggleRecording();

    /// Joystick control mode: Rate -> Geo rate -> Scene -> Rate (thread safe).
    static void nextControlMode();
    /// Select a control mode (see setControlMode; thread safe).
    static void selectControlMode(int mode);

    /// Object tracking (needs a gimbal with a tracker). x/y: track box position in the image as a fraction from the
    /// center, -0.5..0.5. Pan/tilt rate or pointing commands take the gimbal out of track mode.
    static void startTracking(float x = 0.0f, float y = 0.0f);
    static void stopTracking();
    /// Move the primary track box by a fraction of the field of view.
    static void nudgeTracking(float dx, float dy);
    /// Grow (+) or shrink (-) the primary track box, as a fraction of the frame.
    static void resizeTracking(float delta);

private:
    template<typename Func>
    static void _onGimbalThread(Func func);

    void _applySettings(VideoSettings* settings);

    void setGimbalAddress(const QHostAddress& address); ///< null = find by broadcast; reconnects if running
    void setVideoPort(quint16 port);                     ///< re-points the gimbal immediately if connected
    void setVideoReceived(bool received);
    void start();
    void stop();

    void _setMaxZoom(double maxZoom);
    void _setRate(float panRadPerSec, float tiltRadPerSec);
    void _setZoomDirection(int direction);
    int _zoomCamera() const;
    struct ZoomRung { int camera; float zoom; };
    std::vector<ZoomRung> _ladderFor(int camera) const;
    void _zoomStep();
    void _onZoomHeld();
    void _sendRung();
    void _selectCamera(int index);
    void _setActiveCamera(int index);
    void _runFlatFieldCorrection();
    void _pointAt(float panRad, float tiltRad);

    enum class RecordingRequest { None, On, Off, Toggle };
    void _requestRecording(RecordingRequest request);
    void _sendRecordingCommand(bool enable, bool retry = false);
    void _setLocalRecording(bool on);
    void _sendGeopoint(const QGeoCoordinate& coordinate, double altAmslM, const char* source);
    void _keepLocalRecording();
    bool _currentRecordingState() const;
    void _onRecordVerifyTimer();
    double _zoomOf(int camera, qint64 maxAgeMs = 2000) const;
    void _learnEoCamera();
    void _loadEoLearning();
    void _saveEoLearning();
    void _onVideoRecordStatus(const TrilliumOrion::VideoRecordStatus& status);
    void _handlePacket(const TrilliumOrion::PacketParser::Packet& packet);
    void _sendTrackCommand(TrilliumOrion::TrackCommand command, float x, float y, float resize, int32_t index = 0);
    void _startTrack(float x, float y);
    void _stopTrack();

    void _startDiscovery();
    void _sendDiscovery();
    void _onUdpReadyRead();
    bool _ensureUdpBound();
    bool _ensureCommandSocketBound();
    void _onCommandReadyRead();
    bool _controlsUp() const;
    void _beginSession();
    void _sendRequest();
    void _onGeolocateTelemetry(const TrilliumOrion::GeolocateTelemetry& telemetry);
    void _setTelemetryValid(bool valid);
    QHostAddress _localAddressToward(const QHostAddress& gimbal) const;
    void _onHeartbeat();
    void _onLinkLost();
    void _sendVideoCommand();
    void _onControlTick();
    double _rateScale() const;
    void _sendPacket(const QByteArray& packet);
    void _sendRepeated(const QByteArray& packet);

    QUdpSocket* const _udp;        ///< discovery: to gimbal 8745, replies on 8746
    QUdpSocket* const _udpCommand; ///< commands: our 8748 <-> gimbal 8748
    QTimer _discoveryTimer;
    QTimer _heartbeatTimer;
    QTimer _resendTimer;
    VideoManager* _videoManager = nullptr;  ///< QGC's own recording of the received video follows the gimbal's
    QTimer _controlTimer;
    QTimer _recordStatusTimeout;
    QTimer _recordVerify;
    QElapsedTimer _lastRx;

    QHostAddress _configuredGimbal;
    QHostAddress _gimbal;               ///< gimbal found, or the configured IP; null while searching
    QHostAddress _replyLocalAddress;    ///< local address the gimbal's replies arrive on (fallback video destination)
    quint16 _videoPort = 5600;
    bool _started = false;
    bool _contact = false;              ///< gimbal answered on UDP 8748 within kLinkTimeoutMs
    bool _videoReceived = false;
    bool _present = false;              ///< gimbal has answered since start()

    // Gimbal control state
    float _ratePan = 0.0f;  ///< rad/s
    float _rateTilt = 0.0f; ///< rad/s
    QElapsedTimer _lastRateCommand;
    int _zoomDirection = 0;             ///< zoom button held: +1 in, -1 out
    int _cameraIndex = 0;       ///< last camera we selected (used until the gimbal reports one)
    int _zeroRateSends = 0;
    bool _cameraSwitchPending = false;  ///< camera switch sent, gimbal hasn't reported the new camera yet
    QElapsedTimer _cameraSwitchTime;
    // Zoom ladder (see _setZoomDirection): QGC's own place on it; the gimbal's reports are display only.
    std::vector<ZoomRung> _zoomLadder;
    int _rung = -1;                     ///< -1 = find the starting rung at the next press
    QElapsedTimer _rungSentTime;
    QTimer _zoomRepeat;                 ///< checks whether to send the next rung while held
    QElapsedTimer _zoomPressTime;
    ZoomRung _rungFrom { -1, 0.0f };    ///< rung the current step started from (pacing while held)
    int _zoomGen = 0;                   ///< bumped per rung sent: cancels repeats of an older rung
    int _telemetryCamera = -1;          ///< camera on screen, from GeolocateTelemetry
    static constexpr int kMaxCameras = 8;
    double _cameraZoom[kMaxCameras] = {};   ///< last zoom report per camera (display)
    QElapsedTimer _cameraZoomAge[kMaxCameras];
    double _widestHfovDeg = 0.0;        ///< learned (saved): wide EO camera's widest view
    double _narrowestHfovDeg = 0.0;     ///< learned (saved): long EO camera's narrowest view
    QElapsedTimer _eoSaveTime;
    float _maxZoom = 30.0f;

    // Telemetry
    bool _telemetryValid = false;
    QElapsedTimer _lastTelemetry;
    double _panDeg = 0.0;
    double _tiltDeg = 0.0;
    double _hfovDeg = 0.0;
    double _vfovDeg = 0.0;
    double _reportedZoom = 0.0;     ///< 0 = not reported yet
    QElapsedTimer _reportedZoomAge;
    int _activeCamera = -1;
    int _mode = 0xFF;
    uint8_t _controlMode = TrilliumOrion::kModeRate;   ///< mode for joystick rate commands
    bool _trackActive = false;
    QGeoCoordinate _gimbalCoordinate;
    QGeoCoordinate _targetCoordinate;
    QGeoCoordinate _geopointTarget;            ///< last Geopoint sent, AMSL
    TrilliumOrion::GeolocateTelemetry _geolocate;

    // Onboard recording
    TrilliumOrion::VideoRecordStatus _recordStatus;
    bool _haveRecordStatus = false;
    bool _recordingCommanded = false;          ///< last state we asked for
    QElapsedTimer _recordStatusAge;            ///< since the last VideoRecordStatus
    QElapsedTimer _recordCommandAge;           ///< since the last recording command
    // QGC's local recording follows the record button; if the video drops (which ends QGC's recording), it is
    // restarted, as a new file, when the video comes back.
    int _geopointGen = 0;                      ///< latest point-at-coordinate request (older terrain replies ignored)
    static constexpr int kGeopointTerrainTimeoutMs = 3000;
    bool _localRecordingWanted = false;
    QTimer _localRecordTimer;
    QElapsedTimer _localRecordAttempt;
    static constexpr int kLocalRecordCheckMs = 1000;
    static constexpr int kLocalRecordRetryMs = 3000;   ///< wait this long for a start to take before trying again
    enum class RecordVerify { None, Waiting, Asked };
    RecordVerify _recordVerifyState = RecordVerify::None;
    int _recordVerifyTries = 0;
    RecordingRequest _pendingRecording = RecordingRequest::None;

    static constexpr int kDiscoveryIntervalMs = 1000;
    static constexpr int kHeartbeatIntervalMs = 1000;    ///< link check (passive: nothing is sent)
    static constexpr int kLinkTimeoutMs = 10000;
    static constexpr int kOneShotRepeats = 3;          ///< one-shot state commands are sent this many times over UDP
    static constexpr int kOneShotSpacingMs = 100;      ///< ...this far apart
    static constexpr int kResendIntervalMs = 5000;
    static constexpr int kControlTickMs = 50;          ///< 20 Hz command rate while the gimbal is being moved
    static constexpr int kZeroRateRepeats = 3;         ///< "stop" sent this many times when motion ends
    static constexpr float kMinRateRadPerSec = 0.001f; ///< below this counts as stopped
    static constexpr int kRateTimeoutMs = 1000;        ///< stop if setPanTiltRate isn't refreshed within this
    static constexpr int kRecordStatusTimeoutMs = 1000; ///< wait this long for VideoRecordStatus before using defaults
    static constexpr int kWideEoCameraIndex = 0;       ///< HD40-LVV: EO zoom camera (wide end)
    static constexpr int kNarrowEoCameraIndex = 1;     ///< HD40-LVV: second EO camera, continues past the first's max zoom
    static constexpr int kTrackBoxIndex = 1;           ///< SkyLink nudges/resizes the track by index 1
    static constexpr int kZoomHoldDelayMs = 350;       ///< held this long = holding (a tap is exactly one rung)
    static constexpr int kZoomHoldCheckMs = 50;        ///< while held, check this often whether to send the next rung
    static constexpr int kZoomHoldFallbackMs = 700;    ///< while held without zoom reports: one rung this often
    static constexpr int kLadderResyncMs = 2000;       ///< re-find the rung if the camera changed without us this long
    static constexpr int kCameraSwitchTimeoutMs = 3000;
    static constexpr int kRecordVerifyMs = 1500;       ///< check the recorder this long after a command
    static constexpr int kRecordRetries = 3;           ///< re-send a recording command this many times if not confirmed
    static constexpr int kTelemetryTimeoutMs = 3000;   ///< telemetryValid goes false after this long without data
    static constexpr double kMinRateScale = 1.0 / 50.0; ///< zoom damping never slows the stick below this
    static constexpr float kRateImpulseTime = 0.25f;   ///< as in Trillium's MotionControl example (stabilized rate)
};
