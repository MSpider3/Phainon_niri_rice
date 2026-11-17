import QtQuick

// Holds a panel's opening animation until its surface has drawn its first frame, as DMS does for
// its popouts. Mapping a layer surface and building its scene took longer than the animation, so
// starting at once spent the motion before anything was on screen and the panel popped in late.
Item {
    id: gate

    // The panel asks to be open
    required property bool wanted
    // The surface has drawn since it was mapped
    property bool ready: false

    Connections {
        target: gate.Window.window
        enabled: !gate.ready

        function onFrameSwapped() {
            gate.ready = true;
        }
    }

    Connections {
        target: gate.Window.window

        function onVisibleChanged() {
            if (!gate.Window.window.visible)
                gate.ready = false;
        }
    }

    // A frame that never comes (an output going away) must not keep the panel shut
    Timer {
        interval: 250
        running: gate.wanted && !gate.ready
        onTriggered: gate.ready = true
    }
}
