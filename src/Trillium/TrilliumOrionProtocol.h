#pragma once

/// Minimal encoder for the Trillium Engineering "OrionPublic" gimbal protocol: just what is needed to tell an
/// Orion gimbal (HD25/HD40/HD45/...) where to stream video. Plain C++ (no Qt) so it can be unit tested on its own.
///
/// Source: github.com/trilliumeng/orion-sdk
///   Communications/OrionComm.h            ports
///   Communications/OrionPublicProtocol.xml packet IDs and the OrionNetworkVideo layout
///   PythonGen/.../protocol.py.j2          framing and checksum
/// The bytes produced here were checked against the SDK's own generated encoder.

#include <cstddef>
#include <cstdint>
#include <cstring>
#include <vector>

namespace TrilliumOrion {

constexpr uint16_t kUdpDiscoveryOutPort = 8745; ///< QGC -> gimbal discovery broadcast
constexpr uint16_t kUdpDiscoveryInPort  = 8746; ///< gimbal -> QGC discovery reply
constexpr uint16_t kUdpCommandPort      = 8748; ///< UDP commands/telemetry, same port at both ends (SkyLink "UDP" mode)

constexpr uint8_t kPktCmd          = 0x01; ///< ORION_PKT_CMD: pan/tilt command
constexpr uint8_t kPktCrownVersion = 40;   ///< sent with no payload = version request (used as hello/heartbeat)
constexpr uint8_t kPktCameraSwitch = 0x60; ///< ORION_PKT_CAMERA_SWITCH
constexpr uint8_t kPktCameraState  = 0x61; ///< ORION_PKT_CAMERA_STATE: zoom/focus
constexpr uint8_t kPktGeolocateTelemetry = 0xD4; ///< ORION_PKT_GEOLOCATE_TELEMETRY: gimbal position/pointing (~10 Hz)
constexpr uint8_t kPktNetworkVideo = 98;   ///< ORION_PKT_NETWORK_VIDEO
constexpr uint8_t kPktTrackCmd     = 0x74; ///< ORION_PKT_TRACK_CMD
constexpr uint8_t kPktVideoRecordStatus = 0x75; ///< ORION_PKT_VIDEORECORD_STATUS (send empty to request)
constexpr uint8_t kPktVideoRecordCmd    = 0x76; ///< ORION_PKT_VIDEORECORD_CMD

/// OrionMode_t values used here.
constexpr uint8_t kModeRate     = 0x10; ///< Target = line-of-sight angular rate, rad/s
constexpr uint8_t kModeGeoRate  = 0x11; ///< Inertial rate, with motion compensation when a slant range is available
constexpr uint8_t kModeScene    = 0x30; ///< Target = angular rate of the image (the gimbal holds the scene)
constexpr uint8_t kModeTrack    = 0x31; ///< Target = where to start the track box, fraction of the image from centre
constexpr uint8_t kModePosition = 0x50; ///< Target = pan/tilt angle w.r.t. the mount, rad
constexpr uint8_t kModeFfcAuto  = 0x20; ///< Flat field correction: the gimbal points the IR camera at its black body

enum class StreamType : uint8_t {
    H264 = 0,   ///< h.264 + KLV in an MPEG transport stream
    H265 = 4,   ///< h.265 + KLV in an MPEG transport stream
    None = 255, ///< disable video streaming
};

/// Framing: 0xD0 0x0D | id | length | payload | checksum A | checksum B.
/// Checksum is Fletcher-style mod 251 over everything before it, as in the SDK.
inline std::vector<uint8_t> buildPacket(uint8_t id, const std::vector<uint8_t>& payload = {})
{
    std::vector<uint8_t> pkt = {0xD0, 0x0D, id, static_cast<uint8_t>(payload.size())};
    pkt.insert(pkt.end(), payload.begin(), payload.end());

    unsigned a = (pkt[0] + 1u) % 251u;
    unsigned b = a;
    for (std::size_t i = 1; i < pkt.size(); ++i) {
        a = (a + pkt[i]) % 251u;
        b = (b + a) % 251u;
    }
    pkt.push_back(static_cast<uint8_t>(a));
    pkt.push_back(static_cast<uint8_t>(b));
    return pkt;
}

/// OrionNetworkVideo packet (all fields, big-endian):
///   DestIp u32 | Port u16 | Bitrate u32 (bps, 0 = gimbal default) | Ttl s8 (-1 = default)
///   StreamType u8 | MjpegQuality u8 | [SaveSettings:1 TsPacketCount:4 FramePeriod:3] | KlvMode u8
/// Defaults match the SDK's video_player example.
/// @param destIp IPv4 address in host order, e.g. 192.168.1.50 = 0xC0A80132
inline std::vector<uint8_t> networkVideoPacket(uint32_t destIp, uint16_t port, uint32_t bitrate = 0,
                                               StreamType streamType = StreamType::H264, int8_t ttl = -1,
                                               bool saveSettings = false)
{
    std::vector<uint8_t> p;
    auto put32 = [&p](uint32_t v) {
        p.push_back(static_cast<uint8_t>(v >> 24));
        p.push_back(static_cast<uint8_t>(v >> 16));
        p.push_back(static_cast<uint8_t>(v >> 8));
        p.push_back(static_cast<uint8_t>(v));
    };
    put32(destIp);
    p.push_back(static_cast<uint8_t>(port >> 8));
    p.push_back(static_cast<uint8_t>(port));
    put32(bitrate);
    p.push_back(static_cast<uint8_t>(ttl));
    p.push_back(static_cast<uint8_t>(streamType));
    p.push_back(30);                                  // MjpegQuality (unused for h.264)
    p.push_back(saveSettings ? 0x80 : 0x00);          // TsPacketCount=0, FramePeriod=0 -> "no change"
    p.push_back(0);                                   // KlvMode: legacy (SDK default)
    return buildPacket(kPktNetworkVideo, p);
}

namespace detail {

/// float32 scale and round half away from zero, clamped to the field's range (matches the SDK encoder).
inline int32_t scaleSigned(float value, float scaler, int32_t lo, int32_t hi)
{
    const float scaled = value * scaler;
    float r = scaled >= 0.0f ? scaled + 0.5f : scaled - 0.5f;
    if (r != r) { // NaN
        r = 0.0f;
    }
    if (r > static_cast<float>(hi)) {
        return hi;
    }
    if (r < static_cast<float>(lo)) {
        return lo;
    }
    return static_cast<int32_t>(r);
}

inline void put16(std::vector<uint8_t>& p, int32_t v)
{
    p.push_back(static_cast<uint8_t>((v >> 8) & 0xFF));
    p.push_back(static_cast<uint8_t>(v & 0xFF));
}

} // namespace detail

/// OrionCmd (ID 0x01): Target[pan, tilt] s16 x1000 | Mode u8 | Stabilized u8 | ImpulseTime u8 x10 (seconds).
/// Rate mode: targets in rad/s. Position mode: angles in rad (tilt negative = down).
inline std::vector<uint8_t> orionCmdPacket(float pan, float tilt, uint8_t mode, bool stabilized, float impulseTime)
{
    std::vector<uint8_t> p;
    detail::put16(p, detail::scaleSigned(pan, 1000.0f, -32768, 32767));
    detail::put16(p, detail::scaleSigned(tilt, 1000.0f, -32768, 32767));
    p.push_back(mode);
    p.push_back(stabilized ? 1 : 0);
    p.push_back(static_cast<uint8_t>(detail::scaleSigned(impulseTime, 10.0f, 0, 255)));
    return buildPacket(kPktCmd, p);
}

/// OrionCameraState (ID 0x61): Zoom s16 x100 (<1 = no change, 1 = full wide) | Focus s16 x10000 (-1 = no change)
/// | [KeepActiveCamera:1 Index:7]
inline std::vector<uint8_t> cameraStatePacket(float zoom, float focus = -1.0f, bool keepActiveCamera = true,
                                              uint8_t index = 0)
{
    std::vector<uint8_t> p;
    detail::put16(p, detail::scaleSigned(zoom, 100.0f, -32768, 32767));
    detail::put16(p, detail::scaleSigned(focus, 10000.0f, -32768, 32767));
    p.push_back(static_cast<uint8_t>((keepActiveCamera ? 0x80 : 0x00) | (index & 0x7F)));
    return buildPacket(kPktCameraState, p);
}

/// OrionCameraSwitch (ID 0x60): Index u8 (camera to switch to, from 0).
inline std::vector<uint8_t> cameraSwitchPacket(uint8_t index)
{
    return buildPacket(kPktCameraSwitch, {index});
}

// ---- Tracking ----------------------------------------------------------------------------------------------------

/// OrionTrackCmd_t
enum class TrackCommand : uint8_t {
    StartPrimary = 0,       ///< Target = track box position in the image, fraction from center (-0.5..0.5)
    StartSecondary = 1,
    StopAll = 2,
    StopAllButPrimary = 3,
    NudgePrimary = 4,       ///< Target = offset, fraction of FOV
    ResizePrimary = 5,      ///< Resize = size change, fraction of the frame
    NudgeByIndex = 6,
    ResizeByIndex = 7,
    RemoveByIndex = 8,
    RemoveByPixel = 9,
};

constexpr uint8_t kPktGeopointCmd = 0xD5; ///< ORION_PKT_GEOPOINT_CMD

/// GeopointCmd (ID 0xD5), per Trillium's protocol documentation: TargetLat, TargetLon I32 (radians x 180e7/pi),
/// TargetAlt I32 (m above the WGS-84 ellipsoid x 10000), TargetVelNED 3 x I16 (m/s x 100), then 3 bytes of optional
/// fields that SkyLink sends as zero (21 bytes, matches a SkyLink capture). The gimbal keeps its line of sight on the
/// point (Geopoint mode) until another mode is commanded, and echoes the command back.
inline std::vector<uint8_t> geopointCmdPacket(double latRad, double lonRad, double altEllipsoidM,
                                               float velNorth = 0.0f, float velEast = 0.0f, float velDown = 0.0f)
{
    auto put32 = [](std::vector<uint8_t>& p, int32_t v) {
        const uint32_t u = static_cast<uint32_t>(v);
        p.push_back(static_cast<uint8_t>(u >> 24));
        p.push_back(static_cast<uint8_t>(u >> 16));
        p.push_back(static_cast<uint8_t>(u >> 8));
        p.push_back(static_cast<uint8_t>(u));
    };
    auto scaled32 = [](double v, double scale) {
        const double x = v * scale;
        return static_cast<int32_t>(x >= 2147483647.0 ? 2147483647.0 : (x <= -2147483647.0 ? -2147483647.0 : (x < 0 ? x - 0.5 : x + 0.5)));
    };
    auto scaled16 = [](float v) {
        const double x = static_cast<double>(v) * 100.0;
        return static_cast<int32_t>(x >= 32767.0 ? 32767.0 : (x <= -32767.0 ? -32767.0 : (x < 0 ? x - 0.5 : x + 0.5)));
    };
    constexpr double kLatLonScale = 572957795.1308; // 180e7 / pi
    std::vector<uint8_t> p;
    put32(p, scaled32(latRad, kLatLonScale));
    put32(p, scaled32(lonRad, kLatLonScale));
    put32(p, scaled32(altEllipsoidM, 10000.0));
    detail::put16(p, scaled16(velNorth));
    detail::put16(p, scaled16(velEast));
    detail::put16(p, scaled16(velDown));
    p.push_back(0);     // optional fields, zero as SkyLink sends them
    p.push_back(0);
    p.push_back(0);
    return buildPacket(kPktGeopointCmd, p);
}

/// TrackCmd (ID 0x74): Cmd u8 | Target[x, y] s16 x1000 | TrackIndex s32 | Resize s16 x1000
inline std::vector<uint8_t> trackCmdPacket(TrackCommand cmd, float x = 0.0f, float y = 0.0f, int32_t trackIndex = 0,
                                           float resize = 0.0f)
{
    std::vector<uint8_t> p;
    p.push_back(static_cast<uint8_t>(cmd));
    detail::put16(p, detail::scaleSigned(x, 1000.0f, -32768, 32767));
    detail::put16(p, detail::scaleSigned(y, 1000.0f, -32768, 32767));
    const uint32_t index = static_cast<uint32_t>(trackIndex);
    p.push_back(static_cast<uint8_t>(index >> 24));
    p.push_back(static_cast<uint8_t>(index >> 16));
    p.push_back(static_cast<uint8_t>(index >> 8));
    p.push_back(static_cast<uint8_t>(index));
    detail::put16(p, detail::scaleSigned(resize, 1000.0f, -32768, 32767));
    return buildPacket(kPktTrackCmd, p);
}

// ---- Onboard recording (VideoRecord) -----------------------------------------------------------------------------

constexpr uint8_t kKlvModeDoNotChange = 255;

/// Settings carried by VideoRecordCmd. The same packet also configures the gimbal's onboard UDP stream, so callers
/// should start from the gimbal's current VideoRecordStatus and change only what they mean to.
struct VideoRecordSettings {
    bool enableUdpStream = false;
    bool enableRecording = false;
    bool enableKlvData = false;
    bool enableOrionData = false;
    bool streamOnRestart = false;
    bool enableObr = true;               ///< onboard recording/streaming tool on
    uint32_t udpDestIp = 0;              ///< host order
    uint16_t udpPort = 0;
    uint32_t bitrateKbps[4] = {6000, 6000, 6000, 6000}; ///< per camera; must not be 0
    uint8_t klvMode = kKlvModeDoNotChange;
    bool enableCamera[4] = {true, true, false, false};
};

/// VideoRecordCmd (ID 0x76). DeleteAllRecordings is always sent as 0 and Ident as 0 (as required from clients).
///   [UdpStream Recording Klv Orion DeleteAll Ident StreamOnRestart OBR] | UdpDestIp u32 | UdpPort u16
///   | Bitrate0..2 u32 | KlvMode u8 | [Cam0 Cam1 Cam2 Cam3 Reserved:4] | Bitrate3 u32
inline std::vector<uint8_t> videoRecordCmdPacket(const VideoRecordSettings& s)
{
    std::vector<uint8_t> p;
    auto put32 = [&p](uint32_t v) {
        p.push_back(static_cast<uint8_t>(v >> 24));
        p.push_back(static_cast<uint8_t>(v >> 16));
        p.push_back(static_cast<uint8_t>(v >> 8));
        p.push_back(static_cast<uint8_t>(v));
    };
    auto bitrate = [&s](int i) { return s.bitrateKbps[i] != 0 ? s.bitrateKbps[i] : 6000u; };
    p.push_back(static_cast<uint8_t>((s.enableUdpStream ? 0x80 : 0) | (s.enableRecording ? 0x40 : 0) |
                                     (s.enableKlvData ? 0x20 : 0) | (s.enableOrionData ? 0x10 : 0) |
                                     /* DeleteAllRecordings 0x08 and Ident 0x04 never set */
                                     (s.streamOnRestart ? 0x02 : 0) | (s.enableObr ? 0x01 : 0)));
    put32(s.udpDestIp);
    detail::put16(p, s.udpPort);
    put32(bitrate(0));
    put32(bitrate(1));
    put32(bitrate(2));
    p.push_back(s.klvMode);
    p.push_back(static_cast<uint8_t>((s.enableCamera[0] ? 0x80 : 0) | (s.enableCamera[1] ? 0x40 : 0) |
                                     (s.enableCamera[2] ? 0x20 : 0) | (s.enableCamera[3] ? 0x10 : 0)));
    put32(bitrate(3));
    return buildPacket(kPktVideoRecordCmd, p);
}

/// Fields of VideoRecordStatus (ID 0x75) needed to send a VideoRecordCmd that changes only one thing.
struct VideoRecordStatus {
    bool udpEnabled = false;
    bool recordingEnabled = false;
    bool klvData = false;
    bool orionData = false;
    bool obrEnabled = false;
    uint32_t udpDestIp = 0;
    uint16_t udpPort = 0;
    uint8_t klvMode = 0;
    uint8_t state = 0;                    ///< VideoRecordState_t: 0 idle, 1 recording, 2 recording+streaming, 3 streaming, 4 stalled
    float diskConsumption = 0.0f;         ///< 0..1
    bool diskFull = false;
    uint16_t cameraBitrateKbps[4] = {0, 0, 0, 0};
    bool cameraEnabled[4] = {false, false, false, false};
    bool hasCamera3 = false;
};

/// Decode a VideoRecordStatus payload. Layout: Version[16] | 3 x Camera | flags | UdpDestIp u32 | UdpPort u16
/// | UdpBitrate u32 | KlvMode u8 | State u8 | DiskConsumption s16 x10000 | Error bits | Reserved u8 | [Camera 3]
/// where Camera = Status u8 | StreamId u8 | Bitrate u16 | FrameStatistics s16 | [Enabled:1 pad:7] | Reserved u64.
inline bool decodeVideoRecordStatus(const uint8_t* data, size_t size, VideoRecordStatus& out)
{
    constexpr size_t kCamera = 15;
    constexpr size_t kMin = 16 + 3 * kCamera + 1 + 4 + 2 + 4 + 1 + 1 + 2 + 1 + 1;
    if (size < kMin) {
        return false;
    }
    auto u16 = [data](size_t i) { return static_cast<uint16_t>((data[i] << 8) | data[i + 1]); };
    auto u32 = [data](size_t i) {
        return (static_cast<uint32_t>(data[i]) << 24) | (static_cast<uint32_t>(data[i + 1]) << 16) |
               (static_cast<uint32_t>(data[i + 2]) << 8) | static_cast<uint32_t>(data[i + 3]);
    };
    auto camera = [&](size_t at, int index) {
        out.cameraBitrateKbps[index] = u16(at + 2);
        out.cameraEnabled[index] = (data[at + 6] & 0x80) != 0;
    };
    size_t i = 16;
    for (int c = 0; c < 3; ++c, i += kCamera) {
        camera(i, c);
    }
    const uint8_t flags = data[i++];
    out.udpEnabled = (flags & 0x80) != 0;
    out.recordingEnabled = (flags & 0x40) != 0;
    out.klvData = (flags & 0x20) != 0;
    out.orionData = (flags & 0x10) != 0;
    out.obrEnabled = (flags & 0x08) != 0;
    out.udpDestIp = u32(i); i += 4;
    out.udpPort = u16(i); i += 2;
    i += 4; // UdpBitrate
    out.klvMode = data[i++];
    out.state = data[i++];
    out.diskConsumption = static_cast<int16_t>(u16(i)) / 10000.0f; i += 2;
    out.diskFull = (data[i++] & 0x80) != 0;
    i++; // Reserved2
    out.hasCamera3 = size >= i + kCamera;
    if (out.hasCamera3) {
        camera(i, 3);
    }
    return true;
}

// ---- Telemetry (gimbal -> QGC) ------------------------------------------------------------------------------------

namespace detail {

inline int16_t s16(const uint8_t* d) { return static_cast<int16_t>((d[0] << 8) | d[1]); }
inline uint16_t u16(const uint8_t* d) { return static_cast<uint16_t>((d[0] << 8) | d[1]); }
inline uint32_t u32(const uint8_t* d)
{
    return (static_cast<uint32_t>(d[0]) << 24) | (static_cast<uint32_t>(d[1]) << 16) | (static_cast<uint32_t>(d[2]) << 8) | d[3];
}
inline int32_t s32(const uint8_t* d) { return static_cast<int32_t>(u32(d)); }

} // namespace detail

/// OrionCameraState as reported by the gimbal (ID 0x61): the actual zoom/focus of a camera. Sent ~1 Hz, ~10 Hz while
/// zoom is changing.
struct CameraStateReport {
    float zoom = 0.0f;      ///< 1 = full wide
    float focus = 0.0f;
    bool keepActiveCamera = false;
    uint8_t index = 0;      ///< camera index
};

inline bool decodeCameraState(const uint8_t* data, size_t size, CameraStateReport& out)
{
    if (size < 5) {
        return false;
    }
    out.zoom = detail::s16(data) / 100.0f;
    out.focus = detail::s16(data + 2) / 10000.0f;
    out.keepActiveCamera = (data[4] & 0x80) != 0;
    out.index = data[4] & 0x7F;
    return true;
}

/// GeolocateTelemetryCore (ID 0xD4), the fields QGC uses. Scaling as in the Orion SDK.
struct GeolocateTelemetry {
    uint32_t systemTimeMs = 0;
    double geoidUndulationM = 0.0;  ///< geoid height above the WGS-84 ellipsoid
    double latRad = 0.0;            ///< gimbal position
    double lonRad = 0.0;
    double altM = 0.0;              ///< above the WGS-84 ellipsoid
    float velNED[3] = {0, 0, 0};    ///< m/s
    float panRad = 0.0f;            ///< includes camera alignment offsets
    float tiltRad = 0.0f;
    float hfovRad = 0.0f;
    float vfovRad = 0.0f;
    float losECEF[3] = {0, 0, 0};   ///< gimbal -> image location, ECEF metres; all 0 if no range data
    uint16_t pixelWidth = 0;
    uint16_t pixelHeight = 0;
    uint8_t mode = 0xFF;            ///< OrionMode_t
    float imageRotationRad = 0.0f;
    int8_t cameraIndex = -1;        ///< -1 if the gimbal doesn't send it
    bool hasTrack = false;
    float trackPosRad[2] = {0, 0};  ///< primary track offset from the line of sight
    float trackSize = 0.0f;
    float trackConfidence = 0.0f;
    bool trackCoasting = false;
    bool trackActive = false;
};

/// Decode GeolocateTelemetryCore. Fields after vfov have defaults and may be missing from shorter packets.
inline bool decodeGeolocateTelemetry(const uint8_t* d, size_t size, GeolocateTelemetry& out)
{
    using namespace detail;
    constexpr double kLatLonScale = 572957795.1308; // 180e7 / pi
    constexpr double kAngle16 = 10430.06004058;     // 32767 / pi
    constexpr double kFov16 = 10430.21919553;       // 65535 / (2 pi)
    size_t i = 0;
    auto have = [&](size_t n) { return i + n <= size; };
    if (!have(4 + 4 + 2 + 2 + 4 + 4 + 4 + 6 + 8 + 2 + 2 + 2 + 2)) {
        return false;
    }
    out = GeolocateTelemetry();
    out.systemTimeMs = u32(d + i); i += 4;
    i += 4 + 2;                                        // gpsITOW, gpsWeek
    out.geoidUndulationM = s16(d + i) / 273.0583333333; i += 2; // 32767 / 120
    out.latRad = s32(d + i) / kLatLonScale; i += 4;
    out.lonRad = s32(d + i) / kLatLonScale; i += 4;
    out.altM = s32(d + i) / 10000.0; i += 4;
    for (int k = 0; k < 3; ++k, i += 2) { out.velNED[k] = s16(d + i) / 100.0f; }
    i += 8;                                            // gimbalQuat
    out.panRad = static_cast<float>(s16(d + i) / kAngle16); i += 2;
    out.tiltRad = static_cast<float>(s16(d + i) / kAngle16); i += 2;
    out.hfovRad = static_cast<float>(u16(d + i) / kFov16); i += 2;
    out.vfovRad = static_cast<float>(u16(d + i) / kFov16); i += 2;

    // Optional tail (defaults apply if the packet ends early)
    if (!have(6)) { return true; }
    for (int k = 0; k < 3; ++k, i += 2) { out.losECEF[k] = s16(d + i); }
    if (!have(4)) { return true; }
    out.pixelWidth = u16(d + i); i += 2;
    out.pixelHeight = u16(d + i); i += 2;
    if (!have(1)) { return true; }
    out.mode = d[i]; i += 1;
    if (!have(1 + 1 + 1 + 1 + 8 + 2 + 1 + 4 + 1 + 1 + 1 + 1 + 1)) { return true; }
    i += 1 + 1 + 1 + 1;                                // pathProgress, stareTime, pathFrom, pathTo
    i += 8 + 2 + 1 + 4;                                // imageShifts, imageShiftDeltaTime, confidence, outputShifts
    i += 1 + 1 + 1 + 1;                                // rangeSource, leapSeconds, pan/tiltAlignment
    const uint8_t insRotationOption = d[i]; i += 1;
    if (insRotationOption != 0) {
        if (!have(8)) { return true; }
        i += 8;                                        // insQuat
    }
    if (!have(2)) { return true; }
    out.imageRotationRad = static_cast<float>(s16(d + i) / kAngle16); i += 2;
    if (!have(1)) { return true; }
    out.cameraIndex = static_cast<int8_t>(d[i]); i += 1;
    if (!have(1)) { return true; }
    out.hasTrack = d[i] != 0; i += 1;
    if (out.hasTrack && have(7)) {
        out.trackPosRad[0] = static_cast<float>(s16(d + i) / kAngle16);
        out.trackPosRad[1] = static_cast<float>(s16(d + i + 2) / kAngle16);
        out.trackSize = d[i + 4] / 1000.0f;
        out.trackConfidence = d[i + 5] / 100.0f;
        out.trackCoasting = (d[i + 6] & 0x02) != 0;
        out.trackActive = (d[i + 6] & 0x01) != 0;
    } else {
        out.hasTrack = false;
    }
    return true;
}

// ---- Receiving -----------------------------------------------------------------------------------------------------

/// Splits a TCP byte stream into checksum-verified Orion packets.
class PacketParser {
public:
    struct Packet {
        uint8_t id = 0;
        std::vector<uint8_t> payload;
    };

    void append(const uint8_t* data, size_t size) { _buffer.insert(_buffer.end(), data, data + size); }

    /// Next complete, valid packet, or false if more data is needed. Garbage is skipped.
    bool next(Packet& packet)
    {
        while (true) {
            size_t start = 0;
            while (start + 1 < _buffer.size() && !(_buffer[start] == 0xD0 && _buffer[start + 1] == 0x0D)) {
                ++start;
            }
            _buffer.erase(_buffer.begin(), _buffer.begin() + static_cast<std::ptrdiff_t>(start));
            if (_buffer.size() < 6) {
                return false;
            }
            const size_t total = 4u + _buffer[3] + 2u;
            if (_buffer.size() < total) {
                return false;
            }
            std::vector<uint8_t> body(_buffer.begin(), _buffer.begin() + static_cast<std::ptrdiff_t>(total - 2));
            const std::vector<uint8_t> check = buildPacket(body[2], std::vector<uint8_t>(body.begin() + 4, body.end()));
            if (check[total - 2] == _buffer[total - 2] && check[total - 1] == _buffer[total - 1]) {
                packet.id = body[2];
                packet.payload.assign(body.begin() + 4, body.end());
                _buffer.erase(_buffer.begin(), _buffer.begin() + static_cast<std::ptrdiff_t>(total));
                return true;
            }
            _buffer.erase(_buffer.begin()); // bad checksum: resync after this byte
        }
    }

    void clear() { _buffer.clear(); }

private:
    std::vector<uint8_t> _buffer;
};

} // namespace TrilliumOrion
