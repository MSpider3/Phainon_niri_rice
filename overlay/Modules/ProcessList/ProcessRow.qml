import QtQuick
import qs.Common
import qs.Services
import qs.DCommon.Widgets
import Quickshell.Widgets
import "ProcessColumns.js" as ProcessColumns
import "../../Services/ProcessSort.js" as ProcessSort

DListItem {
    id: root

    required property var process
    property real rowHeight: ProcessListMetrics.rowHeight
    property bool isExpanded: false
    property bool groupOpen: false
    readonly property string command: process?.command ?? ""
    readonly property string fullCommand: process?.fullCommand ?? command

    property var columns: ProcessColumns.DEFAULT_COLUMNS
    readonly property int childCount: process?.childCount ?? 0
    readonly property bool member: process?.memberOf !== undefined
    readonly property var appEntry: ProcessListMetrics.appEntry(process)
    readonly property string displayName: ProcessListMetrics.displayName(process, appEntry)

    // Coreflame: a ruled table row in each form's ink (the v3 mockup), the picked row lit per form
    readonly property color ink: !Form.active ? contentColor : (Form.phainon ? "#1E2752" : (Form.khaslana ? (isSelected ? "#F5D27A" : "#F3E6CC") : "#E9E7F2"))
    readonly property color mutedInk: !Form.active ? supportingContentColor : (isSelected && !Form.phainon ? ink : (Form.phainon ? "#4A5484" : (Form.khaslana ? "#C9B89E" : "#A8A4BC")))

    function tx(text) {
        return Form.reaver ? text.toLowerCase() : text;
    }

    // The part of a sideways-scrolling table that is on screen; the details stay inside it.
    property real detailX: 0
    property real detailWidth: -1

    signal actionRequested(string action)
    signal groupToggled
    signal expansionSettled

    readonly property real leadWidth: ProcessListMetrics.expanderWidth + (member ? ProcessListMetrics.appIconSize : 0) + ProcessListMetrics.appIconSize + Theme.spacingS
    readonly property real cellsWidth: columns.reduce((sum, id) => sum + cellWidth(id) + Theme.spacingXS, 0)
    readonly property bool paused: ProcessActions.isPaused(process)
    readonly property real nameWidth: Math.max(0, cells.width - leadWidth - Theme.spacingXS - cellsWidth - (paused ? Theme.iconSizeSmall + cells.spacing : 0))

    function cellWidth(id) {
        return Theme.fontSizeSmall * (ProcessColumns.COLUMNS.find(c => c.id === id)?.width ?? 6);
    }

    listView: null
    color: surfaceColor

    Binding {
        target: root.background
        property: "color"
        value: "transparent"
        when: Form.active
    }

    Binding {
        target: root.border
        property: "width"
        value: 0
        when: Form.active
    }

    Rectangle {
        visible: Form.active && root.isSelected
        anchors.fill: parent
        radius: Form.phainon ? 12 : 0
        color: Form.phainon ? "#4DF1DA4F" : (Form.reaver ? "#2E2650" : "transparent")
        border.width: Form.reaver ? 1 : 0
        border.color: "#B9A8FF"
        gradient: Form.khaslana ? bleed : null

        Gradient {
            id: bleed
            orientation: Gradient.Horizontal
            GradientStop {
                position: 0
                color: "#8E1424"
            }
            GradientStop {
                position: 0.7
                color: "#3A0A12"
            }
            GradientStop {
                position: 1
                color: "transparent"
            }
        }

        // Khaslana: the gold inset edge
        Rectangle {
            visible: Form.khaslana
            width: 3
            height: parent.height
            color: "#F2C75C"
        }
    }

    Rectangle {
        visible: Form.active
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.bottom: parent.bottom
        height: 1
        color: Form.phainon ? "#ECE3CC" : (Form.khaslana ? "#2E1A1A" : "#2C2840")
    }

    height: root.rowHeight + (isExpanded && details.item ? details.item.implicitHeight + Theme.spacingXS + Theme.spacingS : 0)
    // No clip: a clip rectangle that changes every frame makes the scene graph rebatch the whole strip each frame.
    // The open row draws over the rows sliding out from under its strip instead.
    z: height > rowHeight ? 1 : 0

    // Opening one strip closes another; animating both shows where the selection went.
    Behavior on height {
        NumberAnimation {
            id: heightSlide
            duration: Theme.expressiveDurations.expressiveDefaultSpatial
            easing.type: Easing.BezierSpline
            easing.bezierCurve: Theme.expressiveCurves.expressiveDefaultSpatial
            onRunningChanged: {
                if (running)
                    return;
                Qt.callLater(details.release);
                if (root.isExpanded)
                    root.expansionSettled();
            }
        }
    }

    onIsExpandedChanged: {
        if (isExpanded)
            return;
        details.keepAlive = true;
        Qt.callLater(details.release);
    }
    Accessible.name: paused ? command + ", " + I18n.tr("Paused", "process state: stopped by the user") : command
    Accessible.description: fullCommand

    Rectangle {
        width: parent.width
        height: root.rowHeight
        topLeftRadius: root.topLeftRadius
        topRightRadius: root.topRightRadius
        bottomLeftRadius: root.height > root.rowHeight ? root.radius : root.bottomLeftRadius
        bottomRightRadius: bottomLeftRadius
        color: Theme.selectedContainer
        visible: !Form.active && (root.isSelected || root.visualFocus)
    }

    DActionButton {
        anchors.left: parent.left
        anchors.leftMargin: (Theme.spacingL + ProcessListMetrics.expanderWidth - buttonSize) / 2
        y: (root.rowHeight - height) / 2
        visible: root.childCount > 0 && (root.process?.children?.length ?? 0) > 0
        activeFocusOnTab: false
        buttonSize: Theme.spacingL + Theme.spacingXS
        iconSize: Theme.iconSizeSmall
        iconName: I18n.isRtl ? "chevron_left" : "chevron_right"
        rotation: root.groupOpen ? (I18n.isRtl ? -90 : 90) : 0
        tooltipText: root.groupOpen ? I18n.tr("Collapse") : I18n.tr("Expand")
        onClicked: root.groupToggled()
    }

    Row {
        id: cells
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        anchors.leftMargin: Theme.spacingL
        anchors.rightMargin: Theme.spacingL
        height: root.rowHeight
        spacing: Theme.spacingXS
        opacity: root.paused ? Theme.pendingOpacity : 1

        Item {
            width: root.leadWidth
            height: root.rowHeight

            IconImage {
                id: appIcon
                anchors.right: parent.right
                anchors.rightMargin: Theme.spacingS
                anchors.verticalCenter: parent.verticalCenter
                width: ProcessListMetrics.appIconSize
                height: width
                source: ProcessListMetrics.appIcon(root.process, root.appEntry)
                smooth: true
                asynchronous: true
                visible: status === Image.Ready
            }

            Rectangle {
                anchors.fill: appIcon
                visible: !appIcon.visible
                radius: Theme.cornerRadiusXS
                color: Theme.chipSurfaceNested

                StyledText {
                    anchors.centerIn: parent
                    text: root.command.charAt(0).toUpperCase()
                    font.pixelSize: Theme.fontSizeSmall
                    font.weight: Theme.fontWeightMedium
                    color: Theme.surfaceVariantText
                }
            }
        }

        Loader {
            active: root.paused
            visible: active
            height: root.rowHeight
            sourceComponent: DIcon {
                name: "pause"
                size: Theme.iconSizeSmall
                color: root.mutedInk
                anchors.verticalCenter: parent.verticalCenter
            }
        }

        StyledText {
            id: nameText
            width: root.nameWidth
            height: root.rowHeight
            verticalAlignment: Text.AlignVCenter
            text: root.childCount > 0 ? root.displayName + " (" + (root.childCount + 1) + ")" : root.displayName
            font.pixelSize: Theme.fontSizeMedium
            color: root.ink
            textFormat: Text.PlainText
            maximumLineCount: 1
            elide: Text.ElideRight
        }

        Repeater {
            model: root.columns

            StyledText {
                id: cell

                required property string modelData
                readonly property var col: ProcessColumns.COLUMNS.find(c => c.id === modelData) ?? ({})
                readonly property var raw: ProcessColumns.formatCell(modelData, root.process ?? ({}))
                readonly property bool absent: raw === null
                readonly property bool waiting: absent && DgopService.unlockLoading
                readonly property bool zero: !cell.absent && ProcessSort.rawValue(cell.modelData, root.process ?? ({})) === 0

                width: root.cellWidth(modelData)
                height: root.rowHeight
                rightPadding: Theme.spacingS
                verticalAlignment: Text.AlignVCenter
                horizontalAlignment: Text.AlignRight
                elide: Text.ElideRight
                wrapMode: Text.NoWrap
                maximumLineCount: 1
                font.features: {
                    "tnum": 1
                }
                text: cell.waiting || shareBar.active ? "" : root.tx(cell.absent ? "—" : cell.modelData === "nice" ? ProcessActions.priorityPreset(Number(cell.raw)).label : cell.modelData === "status" ? ProcessListMetrics.statusLabel(cell.raw) : cell.raw)
                font.pixelSize: Theme.fontSizeSmall
                color: cell.absent || cell.zero ? Theme.surfaceVariantText : cell.col.meter ? root.ink : root.mutedInk

                // Coreflame: the CPU column is the process's share, drawn per form, in place of the number
                Loader {
                    id: shareBar
                    anchors.left: parent.left
                    anchors.right: parent.right
                    anchors.rightMargin: Theme.spacingS
                    anchors.verticalCenter: parent.verticalCenter
                    active: Form.active && cell.modelData === "cpu" && !cell.absent
                    sourceComponent: ShareBar {
                        share: (root.process?.cpu ?? 0) / 100
                    }
                }

                Loader {
                    anchors.right: parent.right
                    anchors.rightMargin: Theme.spacingS
                    anchors.verticalCenter: parent.verticalCenter
                    active: cell.waiting
                    sourceComponent: DSpinner {
                        size: Theme.fontSizeSmall
                    }
                }

                MouseArea {
                    id: absentArea
                    anchors.fill: parent
                    enabled: cell.absent
                    hoverEnabled: enabled
                    acceptedButtons: Qt.NoButton
                    cursorShape: Qt.PointingHandCursor
                    onContainsMouseChanged: {
                        if (containsMouse) {
                            const reason = ProcessColumns.absentReason(cell.modelData, root.process);
                            rowTip.text = reason === "unmonitored" ? I18n.tr("Monitoring off", "GPU monitoring is turned off in settings") : reason === "unknown" ? I18n.tr("Unknown", "process network rate that could not be measured") : I18n.tr("Not readable without privileges", "process value that needs root access to read");
                            rowTip.target = cell;
                            rowTip.hoverArea = absentArea;
                        } else if (rowTip.hoverArea === absentArea) {
                            rowTip.hoverArea = null;
                        }
                    }
                }
            }
        }
    }

    // One tooltip per row, created on first hover: building one up front for every row made sorting slow.
    DTooltipHost {
        id: rowTip
        multiline: true
    }

    Loader {
        id: details
        x: root.detailX + Theme.spacingL
        width: (root.detailWidth >= 0 ? root.detailWidth : root.width) - Theme.spacingL * 2
        anchors.top: parent.top
        anchors.topMargin: root.rowHeight + Theme.spacingXS
        // Kept while the row slides closed, released on a later event loop turn: releasing it changes root.height,
        // so a binding that read height or the slide state here looped.
        property bool keepAlive: false
        active: root.isExpanded || keepAlive
        asynchronous: true

        function release() {
            if (!heightSlide.running)
                keepAlive = false;
        }
        opacity: root.isExpanded ? 1 : 0

        Behavior on opacity {
            NumberAnimation {
                duration: Theme.expressiveDurations.expressiveDefaultSpatial
                easing.type: Easing.BezierSpline
                easing.bezierCurve: Theme.expressiveCurves.expressiveDefaultSpatial
            }
        }

        sourceComponent: ProcessDetailStrip {
            process: root.process
            onActionRequested: action => root.actionRequested(action)
        }
    }
}
