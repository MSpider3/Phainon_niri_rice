pragma ComponentBehavior: Bound

import QtQuick
import qs.DCommon.Common
import qs.DCommon.Widgets
import qs.Common as Shell
import qs.Widgets as Cf

StyledButton {
    id: root

    property string iconName: ""
    property string appIcon: ""
    property bool submenu: false
    property bool danger: false
    property bool highlighted: false
    property string shortcutText: ""
    // whether each edge ends the menu, ends a section or meets another row
    property int topEdge: FileMenuRows.Inner
    property int bottomEdge: FileMenuRows.Inner
    property real topRadius: rowContainer?.radiusFor(topEdge) ?? Style.cornerRadiusS
    property real bottomRadius: rowContainer?.radiusFor(bottomEdge) ?? Style.cornerRadiusS

    readonly property bool hasLeadingIcon: appIcon !== "" || iconName !== ""

    readonly property FileMenuRows rowContainer: {
        for (let item = parent; item; item = item.parent) {
            if (item instanceof FileMenuRows)
                return item;
        }
        return null;
    }

    // Coreflame: the form's ink and picked row
    readonly property bool cf: Shell.Form.active
    readonly property bool lit: enabled && (hovered || highlighted)
    readonly property real cfRadius: Shell.Form.phainon ? height / 2 : 0
    readonly property color contentColor: {
        if (!enabled)
            return cf ? Shell.Theme.withAlpha(ink.muted, 0.5) : Style.onSurface_38;
        if (cf)
            return danger ? ink.danger : lit ? ink.selText : ink.text;
        return danger ? Style.error : Style.surfaceText;
    }
    readonly property color iconColor: {
        if (cf && enabled && !danger)
            return lit ? ink.selIcon : ink.icon;
        if (cf)
            return contentColor;
        if (!enabled)
            return Style.onSurface_38;
        return danger ? Style.error : Style.surfaceVariantText;
    }

    Cf.CfInk {
        id: ink
    }

    width: parent?.width ?? 0
    implicitHeight: Style.menuRowHeight
    topLeftRadius: cf ? cfRadius : topRadius
    topRightRadius: cf ? cfRadius : topRadius
    bottomLeftRadius: cf ? cfRadius : bottomRadius
    bottomRightRadius: cf ? cfRadius : bottomRadius
    color: "transparent"

    onRowContainerChanged: rowContainer?.scheduleEdges()
    onVisibleChanged: rowContainer?.scheduleEdges()

    Cf.CfPick {
        anchors.fill: parent
        visible: root.cf && root.lit
    }

    StateLayer {
        control: root
        disabled: !root.enabled
        hovered: root.hovered || root.highlighted
        stateColor: root.cf ? "transparent" : root.contentColor
    }

    FocusRing {
        visible: root.visualFocus
        anchors.margins: Style.focusRingWidth / 2
        topLeftRadius: Math.max(0, root.topRadius - Style.focusRingWidth / 2)
        topRightRadius: Math.max(0, root.topRadius - Style.focusRingWidth / 2)
        bottomLeftRadius: Math.max(0, root.bottomRadius - Style.focusRingWidth / 2)
        bottomRightRadius: Math.max(0, root.bottomRadius - Style.focusRingWidth / 2)
    }

    Row {
        anchors.fill: parent
        anchors.leftMargin: Style.spacingM
        anchors.rightMargin: Style.spacingM
        spacing: Style.spacingM

        Loader {
            anchors.verticalCenter: parent.verticalCenter
            width: Style.menuItemIconSize
            height: Style.menuItemIconSize
            active: root.appIcon !== ""
            visible: active
            sourceComponent: AppIconRenderer {
                iconValue: root.appIcon
                iconSize: Style.menuItemIconSize
                iconColor: root.iconColor
                fallbackText: root.text.charAt(0).toUpperCase()
            }
        }

        DIcon {
            anchors.verticalCenter: parent.verticalCenter
            visible: root.appIcon === "" && root.iconName !== ""
            name: root.iconName
            size: Style.menuItemIconSize
            color: root.iconColor
        }

        StyledText {
            anchors.verticalCenter: parent.verticalCenter
            width: parent.width - (root.hasLeadingIcon ? Style.menuItemIconSize + parent.spacing : 0) - (root.submenu || root.checked ? Style.menuItemIconSize + Style.spacingM : 0) - (hint.visible ? hint.implicitWidth + Style.spacingM : 0)
            text: root.cf ? ink.tx(root.text) : root.text
            color: root.contentColor
            font.family: root.cf ? ink.font : resolvedFontFamily
            font.pixelSize: root.cf ? 14 : Style.fontSizeMedium
            horizontalAlignment: Text.AlignLeft
            wrapMode: Text.NoWrap
            elide: Text.ElideRight
        }
    }

    StyledText {
        id: hint

        anchors.right: parent.right
        anchors.rightMargin: Style.spacingM + (root.submenu || root.checked ? Style.menuItemIconSize + Style.spacingM : 0)
        anchors.verticalCenter: parent.verticalCenter
        visible: root.shortcutText !== ""
        text: root.shortcutText
        color: root.iconColor
        font.pixelSize: Style.fontSizeSmall
        wrapMode: Text.NoWrap
    }

    DIcon {
        anchors.right: parent.right
        anchors.rightMargin: Style.spacingM
        anchors.verticalCenter: parent.verticalCenter
        visible: root.submenu || root.checked
        name: root.submenu ? "chevron_right" : "check"
        size: Style.menuItemIconSize
        color: root.cf ? root.iconColor : root.submenu ? Style.surfaceVariantText : Style.primary
    }
}
