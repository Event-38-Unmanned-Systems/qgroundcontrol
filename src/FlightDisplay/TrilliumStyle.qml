/****************************************************************************
 *
 * (c) 2009-2020 QGROUNDCONTROL PROJECT <http://www.qgroundcontrol.org>
 *
 * QGroundControl is licensed according to the terms in the file
 * COPYING.md in the root of the source code directory.
 *
 ****************************************************************************/

import QtQuick 2.12

import QGroundControl.Palette       1.0
import QGroundControl.ScreenTools   1.0

/// Colors and sizes shared by the Trillium camera controls (TrilliumCameraRail, TrilliumRailButton).
/// Dark colors match the E38 camera panel and toolbar; the light (outdoor) theme gets a matching light set.
QtObject {
    property bool   light:          _qgcPal.globalTheme === QGCPalette.Light

    property color  panel:          light ? "#ffffff" : "#212529"
    property color  overlay:        light ? Qt.rgba(1, 1, 1, 0.80) : Qt.rgba(33/255, 37/255, 41/255, 0.80)   ///< panel colour at the HUD's 80%
    property color  button:         light ? "#f1f3f5" : "#495057"
    // Light theme: pale buttons on a pale panel over a bright map have no contrast, so they get a dark outline.
    property color  buttonBorder:   light ? "#6c757d" : "transparent"
    property real   buttonBorderWidth: light ? Math.max(1, Math.round(ScreenTools.defaultFontPixelHeight * 0.08)) : 0
    property color  buttonText:     light ? "#212529" : "#ffffff"
    property color  selected:       light ? "#212529" : "#ffffff"
    property color  selectedText:   light ? "#ffffff" : "#212529"
    property color  text:           light ? "#212529" : "#ffffff"
    property color  mutedText:      light ? "#495057" : "#adb5bd"
    property color  divider:        light ? Qt.rgba(0, 0, 0, 0.12) : Qt.rgba(1, 1, 1, 0.12)
    property color  track:          light ? Qt.rgba(0, 0, 0, 0.15) : Qt.rgba(1, 1, 1, 0.16)
    property color  marker:         light ? "#212529" : "#ffffff"
    property color  record:         "#ed1c22"
    property color  live:           "#00e04b"
    property color  stale:          "#de8500"
    property color  lost:           "#ed1c22"

    /// Touch target: ~9 mm (glove friendly on the Tab Active5), never smaller than ~2.6 lines of text.
    property real   touch:          Math.round(Math.max(ScreenTools.minTouchPixels * 0.9, ScreenTools.defaultFontPixelHeight * 2.6))
    property real   radius:         Math.round(ScreenTools.defaultFontPixelHeight * 0.6)
    property real   margin:         Math.round(ScreenTools.defaultFontPixelWidth * 0.75)

    /// Font point size: ratio x QGC's default size, but no bigger than a text line of limitPx pixels (so text shrinks
    /// with the buttons when the column has to shrink to fit the screen), and never below a readable minimum.
    // Text size: a fixed multiple of QGC's own font size (Settings > General > font size), the same on every screen
    // and window size. It used to be capped by the button height, which is sized in millimetres from the screen's
    // pixel density and squeezed to fit the window, so text shrank on large monitors and grew on tablets. limitPx is
    // kept for callers but no longer used; labels shrink only to fit their width (HorizontalFit).
    property real   fit:            1.0     ///< the rail's shrink-to-fit factor (text shrinks with the buttons)

    function fontPoints(ratio, limitPx) {
        return ScreenTools.defaultFontPointSize * ratio * fit
    }

    property QtObject _qgcPal:      QGCPalette { colorGroupEnabled: true }
}
