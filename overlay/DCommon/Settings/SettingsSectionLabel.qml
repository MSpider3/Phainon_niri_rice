import QtQuick
import qs.DCommon.Common
import qs.Common as Shell
import qs.DCommon.Widgets

Item {
    id: root

    property string text: ""
    property alias actions: actionsRow.data
    property bool collapsible: false
    property bool expanded: true
    property real topGap: SettingsMetrics.sectionLabelTopGap
    property real bottomGap: SettingsMetrics.sectionLabelBottomGap
    property bool pointerFocused: false
    // Coreflame: set by SettingsCard, drawn as the mockup's small labels (control centre labels stay stock)
    property bool formStyle: false
    readonly property bool cf: formStyle && Shell.Form.active

    activeFocusOnTab: collapsible && enabled
    onActiveFocusChanged: {
        if (!activeFocus)
            pointerFocused = false;
    }
    Accessible.role: collapsible ? Accessible.Button : Accessible.StaticText
    Accessible.name: text
    Accessible.onPressAction: {
        if (collapsible && enabled)
            toggleRequested();
    }

    Keys.onPressed: event => {
        if (!collapsible || !enabled)
            return;
        switch (event.key) {
        case Qt.Key_Space:
        case Qt.Key_Return:
        case Qt.Key_Enter:
            toggleRequested();
            event.accepted = true;
            break;
        }
    }

    FocusRing {
        id: labelRing
        anchors.fill: headerHit
        radius: headerHit.radius + Style.focusRingOffset
        visible: root.activeFocus && !root.pointerFocused && root.collapsible
    }

    signal toggleRequested

    width: parent?.width ?? 0
    height: Math.max(label.implicitHeight, actionsRow.implicitHeight, collapsible ? caret.height : 0) + topGap + bottomGap

    StyledText {
        id: label
        anchors.left: parent.left
        anchors.leftMargin: Style.spacingS
        anchors.right: actionsRow.left
        anchors.rightMargin: Style.spacingS
        anchors.verticalCenter: parent.verticalCenter
        anchors.verticalCenterOffset: (root.topGap - root.bottomGap) / 2
        text: root.text
        font.pixelSize: !root.cf ? Style.fontSizeMedium : (Shell.Form.reaver ? 13 : 11)
        font.weight: root.cf && !Shell.Form.reaver ? Font.DemiBold : Style.fontWeightMedium
        font.family: !root.cf || Shell.Form.reaver ? label.resolvedFontFamily : (Shell.Form.khaslana ? "Cinzel" : "Chakra Petch")
        font.letterSpacing: !root.cf || Shell.Form.reaver ? 0 : (Shell.Form.khaslana ? 2.2 : 1.76)
        font.capitalization: !root.cf ? Font.MixedCase : (Shell.Form.reaver ? Font.AllLowercase : Font.AllUppercase)
        color: !root.cf ? Style.primary : (Shell.Form.phainon ? "#8A6418" : (Shell.Form.khaslana ? "#E0B04A" : "#6E6A84"))
        wrapMode: Text.WordWrap
        horizontalAlignment: Text.AlignLeft
    }

    Row {
        id: actionsRow
        anchors.right: root.collapsible ? caret.left : parent.right
        anchors.rightMargin: Style.spacingS
        anchors.verticalCenter: label.verticalCenter
        spacing: Style.spacingXS
    }

    DIcon {
        id: caret
        anchors.right: parent.right
        anchors.rightMargin: Style.spacingS
        anchors.verticalCenter: label.verticalCenter
        name: "expand_more"
        size: Style.iconSize
        color: Style.surfaceVariantText
        visible: root.collapsible
        rotation: root.expanded ? 180 : 0

        Behavior on rotation {
            NumberAnimation {
                duration: Style.expressiveDurations.expressiveDefaultSpatial
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Style.expressiveCurves.expressiveDefaultSpatial
            }
        }
    }

    Rectangle {
        id: headerHit
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.bottom: parent.bottom
        anchors.topMargin: root.topGap - Style.spacingXS
        anchors.bottomMargin: root.bottomGap - Style.spacingXS
        radius: Style.cornerRadiusS
        color: "transparent"
        visible: root.collapsible
        z: -1

        StateLayer {
            stateColor: Style.primary
            cornerRadius: parent.radius
            focused: labelRing.visible
            onClicked: {
                root.pointerFocused = true;
                root.forceActiveFocus(Qt.MouseFocusReason);
                root.toggleRequested();
            }
        }
    }
}
