import QtQuick
import Quickshell
import Quickshell.Wayland
import Quickshell.Widgets
import "../.."

PanelWindow {
  id: root

  // Only as big as the expanded pill (+ margin/shadow) instead of a fullscreen
  // transparent surface. A fullscreen layer surface gets redrawn every animation
  // frame and its input mask is re-committed on every width change.
  // Revert to all four anchors if something else needs the full screen.
  implicitWidth: 420
  implicitHeight: 180
  WlrLayershell.exclusionMode: ExclusionMode.Ignore
  color: "transparent"

  mask: Region {
    item: musicRect
  }

  // top-only anchor => surface is centered horizontally by the compositor
  anchors {
    top: true
  }

  Rectangle {
    id: dropShadow

    width: musicRect.width + 2
    height: musicRect.height + 2
    radius: musicRect.radius
    color: Colors.surface_bright
    // follows the pill's own fade, no separate state check / snapping
    opacity: musicRect.opacity * 0.4
    visible: musicRect.visible
    anchors.centerIn: musicRect
    z: -1
  }

  Rectangle {
    id: musicRect

    readonly property bool shown: Music.activePlayer !== null && Music.activePlayer.isPlaying
    readonly property bool expanded: hover.hovered
    readonly property real expandedWidth: 380
    readonly property real collapsedWidth: musicRow.implicitWidth + 24

    clip: true
    z: 1
    color: Colors.on_secondary

    // Single source of truth (no State/Transition/PropertyChanges fighting the bindings)
    width: !shown ? 0 : (expanded ? expandedWidth : collapsedWidth)
    height: expanded ? musicRow.implicitHeight + 140 : 31
    opacity: shown ? 1 : 0
    visible: opacity > 0

    // Rectangle clamps radius to min(w, h) / 2 itself, so no dependency on the
    // animating height (which would restart this Behavior every frame).
    radius: expanded ? 16 : 8

    Behavior on opacity {
      NumberAnimation {
        duration: 250
        easing.type: Easing.OutCubic
      }
    }
    Behavior on width {
      NumberAnimation {
        duration: 300
        easing.type: Easing.Bezier
        easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1]
      }
    }
    Behavior on height {
      NumberAnimation {
        duration: 300
        easing.type: Easing.Bezier
        easing.bezierCurve: [0.34, 0.8, 0.34, 1, 1, 1]
      }
    }
    Behavior on radius {
      NumberAnimation {
        duration: 300
        easing.type: Easing.OutCubic
      }
    }
    Behavior on anchors.topMargin {
      NumberAnimation {
        duration: 300
        easing.type: Easing.OutCubic
      }
    }

    HoverHandler {
      id: hover
    }

    anchors {
      top: parent.top
      horizontalCenter: parent.horizontalCenter
      topMargin: expanded ? 6 : 2
    }

    Row {
      id: musicRow

      spacing: 8
      // fade the whole collapsed content once; children don't need their own opacity
      opacity: musicRect.expanded ? 0 : 1
      visible: opacity > 0

      Behavior on opacity {
        NumberAnimation {
          duration: 150
          easing.type: Easing.OutCubic
        }
      }

      // Anchored to the left edge (not centerIn). centerIn re-centers every frame
      // while the pill is still animating to the new width, which clips wider text.
      anchors {
        left: parent.left
        leftMargin: 12
        verticalCenter: parent.verticalCenter
      }

      ClippingRectangle {
        width: 19
        height: 19
        radius: 180

        Image {
          id: musicImage

          asynchronous: true
          source: Music.albumArt ?? ""
          sourceSize: Qt.size(19, 19)
          fillMode: Image.PreserveAspectCrop

          anchors {
            fill: parent
          }
        }
      }

      // Plain Item instead of Row: the Row positioner also writes x on its children,
      // which fights the manual slide offsets. All three slots stay alive and cross-fade.
      Item {
        id: controls

        // shared by every slot so slide + fade + pill resize all finish together
        readonly property int dur: 300
        readonly property real slideOffset: 24

        // 0 = artist, 1 = title, 2 = bars
        property int cycleState: 0
        readonly property Item current: [artistText, titleText, barsItem][cycleState]

        // Jumps immediately; musicRect's width Behavior does the smoothing.
        // (width == implicitWidth for Text; works for MusicBars either way)
        implicitWidth: current.width
        implicitHeight: 19

        // where slot `i` rests relative to the active one:
        // active => 0, next => waiting on the right, previous => parked on the left
        function slotX(i) {
          const r = (i - cycleState + 3) % 3;
          if (r === 0)
            return 0;
          return r === 1 ? slideOffset : -slideOffset;
        }

        Timer {
          id: cycleTimer

          interval: 3000
          running: true
          repeat: true

          onTriggered: {
            controls.cycleState = (controls.cycleState + 1) % 3;

            if (controls.cycleState === 0) {
              interval = 3000;
            } else if (controls.cycleState === 1) {
              interval = 5000;
            } else {
              interval = 60000;
            }
          }
        }

        // MPRIS tends to emit title/artist/art changes in a burst; coalesce them
        Timer {
          id: trackChangeDebounce

          interval: 120

          onTriggered: {
            controls.cycleState = 0;
            cycleTimer.interval = 5000;
            cycleTimer.restart();
          }
        }

        Connections {
          function onTrackTitleChanged() {
            trackChangeDebounce.restart();
          }

          target: Music
        }

        Text {
          id: artistText

          text: Music.trackArtist
          font.pixelSize: 13
          font.weight: 500
          font.family: "Inter"
          color: Colors.on_surface
          anchors.verticalCenter: parent.verticalCenter

          x: controls.slotX(0)
          opacity: controls.cycleState === 0 ? 1 : 0
          visible: opacity > 0

          Behavior on x {
            NumberAnimation {
              duration: controls.dur
              easing.type: Easing.OutCubic
            }
          }
          Behavior on opacity {
            NumberAnimation {
              duration: controls.dur
              easing.type: Easing.OutCubic
            }
          }
        }

        Text {
          id: titleText

          text: Music.shortenStrings(Music.trackTitle || "Unknown Title")
          font.pixelSize: 13
          font.weight: 500
          font.family: "Inter"
          color: Colors.on_surface
          anchors.verticalCenter: parent.verticalCenter

          x: controls.slotX(1)
          opacity: controls.cycleState === 1 ? 1 : 0
          visible: opacity > 0

          Behavior on x {
            NumberAnimation {
              duration: controls.dur
              easing.type: Easing.OutCubic
            }
          }
          Behavior on opacity {
            NumberAnimation {
              duration: controls.dur
              easing.type: Easing.OutCubic
            }
          }
        }

        MusicBars {
          id: barsItem

          maxHeight: 15
          barWidth: 3
          barSpacing: 4
          anchors.verticalCenter: parent.verticalCenter

          x: controls.slotX(2)
          opacity: controls.cycleState === 2 ? 1 : 0
          visible: opacity > 0 // also stops the bar animation while hidden

          Behavior on x {
            NumberAnimation {
              duration: controls.dur
              easing.type: Easing.OutCubic
            }
          }
          Behavior on opacity {
            NumberAnimation {
              duration: controls.dur
              easing.type: Easing.OutCubic
            }
          }
        }
      }
    }

    MusicControl {}
  }
}
