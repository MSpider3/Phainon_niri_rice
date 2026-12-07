pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import qs.DCommon.Common
import qs.DCommon.Widgets
import qs.Common as Shell
import qs.Widgets as Cf

StyledButton {
    id: row

    property string label: ""
    property string subtitle: ""
    property string tooltipText: ""
    property string iconName: ""
    property string glyph: ""
    property string path: ""
    property string actionIcon: ""
    property string actionTooltip: ""
    property real ringValue: -1
    property bool busy: false
    property bool selected: false
    property bool expandable: false
    property bool expanded: false
    // Coreflame: the row's place in the list, written as a Roman numeral by Khaslana (0: none)
    property int number: 0
    readonly property bool cf: Shell.Form.active
    readonly property string numeral: number > 0 && number <= 12 ? ["I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X", "XI", "XII"][number - 1] : ""

    property string dropPath: ""
    property bool springLoad: true

    signal actionTriggered
    signal dropped(var drop)
    signal springLoaded
    signal middleClicked

    readonly property bool iconOnly: width < FileBrowserMetrics.sidebarIconOnlyBelow
    readonly property bool showAction: actionIcon !== "" && !iconOnly && (hovered || actionArea.containsMouse)
    readonly property var look: row.path !== "" && Host.appearance ? Host.appearance.lookup(row.path) : null
    readonly property color contentColor: {
        if (!enabled)
            return Style.onSurface_38;
        if (cf)
            return selected ? ink.selText : ink.text;
        return selected ? Style.onSelectedContainer : Style.surfaceText;
    }
    readonly property color cfIconColor: Shell.Form.phainon ? "#334786" : selected ? ink.selIcon : ink.icon

    Cf.CfInk {
        id: ink
    }

    component RevealText: Item {
        id: reveal

        property alias text: content.text
        property alias color: content.color
        property alias font: content.font
        property real shift: 0
        // Coreflame: the form's face, or the shell's when empty
        property string family: ""

        readonly property real overflow: Math.max(0, content.implicitWidth - width)
        readonly property bool active: overflow > 0 && (row.hovered || row.visualFocus) && FileBrowserMetrics.animationsEnabled

        implicitHeight: content.implicitHeight
        clip: true
        onActiveChanged: {
            slide.stop();
            shift = 0;
            if (active)
                slide.start();
        }

        StyledText {
            id: content

            anchors.left: parent.left
            anchors.leftMargin: -reveal.shift
            width: reveal.active ? implicitWidth : reveal.width
            font.family: reveal.family || resolvedFontFamily
            wrapMode: Text.NoWrap
            elide: reveal.active ? Text.ElideNone : Text.ElideMiddle
        }

        SequentialAnimation {
            id: slide

            PauseAnimation {
                duration: FileBrowserMetrics.labelRevealDelay
            }

            NumberAnimation {
                target: reveal
                property: "shift"
                to: reveal.overflow
                duration: reveal.overflow / FileBrowserMetrics.labelRevealSpeed * 1000
            }
        }
    }

    focusPolicy: Qt.TabFocus
    width: parent?.width ?? 0
    implicitHeight: Math.max(FileBrowserMetrics.sidebarRowHeight, labels.implicitHeight + Style.spacingM)
    radius: cf ? (Shell.Form.phainon ? height / 2 : 0) : FileBrowserMetrics.sidebarRowRadius
    color: dropZone.containsDrag ? Style.primaryContainer : selected && !cf ? Style.selectedColor(Style.isFloatingWindow(row)) : "transparent"
    Accessible.name: label
    Accessible.description: tooltipText

    Cf.CfPick {
        anchors.fill: parent
        visible: row.cf && row.selected && !dropZone.containsDrag
        kind: "side"
    }

    FileDropArea {
        id: dropZone

        anchors.fill: parent
        dropPath: row.dropPath
        enabled: row.dropPath !== ""
        springLoad: row.springLoad && !row.selected
        onDropped: drop => row.dropped(drop)
        onSpringLoaded: row.springLoaded()
    }

    TapHandler {
        acceptedButtons: Qt.MiddleButton
        onTapped: row.middleClicked()
    }

    StateLayer {
        control: row
        tooltipText: {
            if (actionArea.containsMouse && row.actionTooltip !== "")
                return "";
            return row.iconOnly ? [row.label, row.tooltipText].filter(text => text !== "").join("\n") : row.tooltipText;
        }
        tooltipMultiline: true
        stateColor: row.contentColor
    }

    FocusRing {
        visible: row.visualFocus
        anchors.margins: Style.focusRingWidth / 2
        radius: Math.max(0, row.radius - Style.focusRingWidth / 2)
    }

    RowLayout {
        anchors.fill: parent
        anchors.leftMargin: FileBrowserMetrics.sidebarRowInset
        anchors.rightMargin: row.iconOnly ? FileBrowserMetrics.sidebarRowInset : Style.spacingM
        spacing: Style.spacingM

        StyledText {
            visible: row.cf && Shell.Form.khaslana && row.numeral !== ""
            Layout.preferredWidth: 26
            horizontalAlignment: Text.AlignRight
            text: row.numeral
            color: row.selected ? "#F5D27A" : "#B0824A"
            font.family: "Cinzel"
            font.pixelSize: 11
            font.weight: Font.DemiBold
        }

        DRingGauge {
            Layout.preferredWidth: FileBrowserMetrics.sidebarIconSize
            Layout.preferredHeight: FileBrowserMetrics.sidebarIconSize
            value: row.ringValue
            strokeWidth: Style.spinnerStrokeWidth
            ringColor: row.ringValue >= FileBrowserMetrics.usageWarnRatio ? Style.error : Style.primary
            trackColor: Style.onSurface_12

            Rectangle {
                anchors.fill: parent
                radius: row.ringValue >= 0 ? width / 2 : Style.fullRadius(width, height)
                color: row.showAction ? Style.primaryContainer : row.cf ? "transparent" : row.ringValue >= 0 ? Style.withAlpha(Style.primary, Style.tonalTintAlpha) : "transparent"

                DSpinner {
                    anchors.centerIn: parent
                    visible: row.busy
                    size: FileBrowserMetrics.sidebarGlyphSize
                    color: Style.primary
                }

                FileIcon {
                    id: placeIcon

                    anchors.centerIn: parent
                    visible: !row.busy && !row.showAction
                    iconName: row.iconName
                    iconOverride: row.look?.icon ?? ""
                    glyph: row.glyph
                    size: FileBrowserMetrics.sidebarGlyphSize
                    color: row.cf ? row.cfIconColor : Style.primary
                    tint: row.look?.color || "transparent"
                }

                Loader {
                    anchors.right: placeIcon.right
                    anchors.bottom: placeIcon.bottom
                    visible: !row.busy && !row.showAction
                    active: (row.look?.emblem ?? "") !== ""
                    sourceComponent: Rectangle {
                        width: FileBrowserMetrics.emblemMinSize
                        height: width
                        radius: Style.fullRadius(width, height)
                        color: Style.surfaceContainerLowest

                        DSVGIcon {
                            anchors.centerIn: parent
                            source: Paths.resolveIconPath(row.look?.emblem ?? "")
                            size: parent.width - Style.spacingXS
                        }
                    }
                }

                DIcon {
                    anchors.centerIn: parent
                    visible: !row.busy && row.showAction
                    name: row.actionIcon
                    size: FileBrowserMetrics.sidebarGlyphSize
                    color: Style.onPrimaryContainer
                }

                DTooltipHost {
                    text: row.actionTooltip
                    target: actionArea
                    hoverArea: actionArea
                    enabled: actionArea.enabled
                }

                MouseArea {
                    id: actionArea

                    anchors.fill: parent
                    enabled: row.actionIcon !== "" && !row.busy && !row.iconOnly
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: row.actionTriggered()
                }
            }
        }

        ColumnLayout {
            id: labels

            visible: !row.iconOnly
            Layout.fillWidth: true
            spacing: Style.spacingXS

            RevealText {
                Layout.fillWidth: true
                text: row.cf ? ink.tx(row.label) : row.label
                color: row.contentColor
                family: row.cf ? ink.font : ""
                font.pixelSize: row.cf ? 15 : Style.fontSizeMedium
            }

            RevealText {
                Layout.fillWidth: true
                visible: row.subtitle !== ""
                text: row.subtitle
                color: row.selected || !row.enabled ? row.contentColor : Style.onSurfaceVariant
                font.pixelSize: Style.fontSizeSmall
            }
        }

        DIcon {
            visible: row.expandable && !row.iconOnly
            name: "expand_more"
            size: FileBrowserMetrics.sidebarGlyphSize
            color: row.contentColor
            rotation: row.expanded ? 180 : 0

            Behavior on rotation {
                enabled: FileBrowserMetrics.animationsEnabled
                DAnim {
                    duration: Style.expressiveDurations.expressiveDefaultSpatial
                    easing.bezierCurve: Style.expressiveCurves.expressiveDefaultSpatial
                }
            }
        }
    }
}
