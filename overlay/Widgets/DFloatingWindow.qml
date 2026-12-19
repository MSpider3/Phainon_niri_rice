pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.Common
import qs.Services
import "../DCommon/Common/WindowFit.js" as WindowFit

FloatingWindow {
    id: root

    readonly property bool isFloatingWindowSurface: true

    default property alias content: contentItem.data

    property color surfaceColor: Theme.floatingWindowSurface
    property bool contentVisible: true
    readonly property var openingScreen: parentWindow ? null : CompositorService.getFocusedScreen()

    function widthWithin(preferred, inset) {
        return WindowFit.bounded(preferred, WindowFit.openingExtent(root, "width", openingScreen), inset);
    }

    function heightWithin(preferred, inset) {
        return WindowFit.bounded(preferred, WindowFit.openingExtent(root, "height", openingScreen), inset);
    }

    function fittedWidth(preferred) {
        return WindowFit.width(root, preferred, openingScreen);
    }

    function fittedHeight(preferred) {
        return WindowFit.height(root, preferred, openingScreen);
    }

    function fittedMinimumSize(width, height) {
        return WindowFit.minimumSize(root, width, height);
    }

    color: "transparent"

    Rectangle {
        anchors.fill: parent
        color: root.surfaceColor
        visible: root.contentVisible && !Form.active
    }

    // Coreflame: the form's frame instead of the plain surface; windows that draw their own
    // frame set surfaceColor transparent.
    CfFrame {
        anchors.fill: parent
        // Khaslana's red offset hangs 6px right and down; keep it inside the window
        anchors.rightMargin: Form.khaslana ? 6 : 0
        anchors.bottomMargin: Form.khaslana ? 6 : 0
        visible: root.contentVisible && Form.active && root.surfaceColor.a > 0
    }

    // No surfaceColor gate: compositor window rules can make this window translucent.
    // Coreflame: no blur under the forms; it is a rectangle and would show past cut or torn edges.
    WindowBlur {
        targetWindow: root
        blurEnabled: root.contentVisible && !Form.active
        blurX: 0
        blurY: 0
        blurWidth: root.visible ? root.width : 0
        blurHeight: root.visible ? root.height : 0
    }

    Item {
        id: contentItem

        readonly property bool isFloatingWindowSurface: true
        property bool disablePopupTransparency: true

        anchors.fill: parent
        visible: root.contentVisible
    }
}
