import QtQuick
import qs.DCommon.Common
import qs.Common as Shell
import qs.Widgets as Cf

Item {
    id: root

    // Set by the menu when this separates nothing, e.g. it ends the menu.
    property bool collapsed: false

    readonly property FileMenuRows rowContainer: {
        for (let item = parent; item; item = item.parent) {
            if (item instanceof FileMenuRows)
                return item;
        }
        return null;
    }
    readonly property bool segmented: rowContainer?.segmented ?? false

    width: parent?.width ?? 0
    height: {
        if (collapsed)
            return 0;
        // The cards end an inset past the rows on both sides
        return segmented ? Style.groupedListGap + rowContainer.inset * 2 : FileBrowserMetrics.menuDividerHeight;
    }

    onRowContainerChanged: rowContainer?.scheduleEdges()
    onVisibleChanged: rowContainer?.scheduleEdges()

    Rectangle {
        anchors.centerIn: parent
        visible: !root.collapsed && (Shell.Form.active || !root.segmented)
        width: parent.width - (Shell.Form.active ? 16 : Style.spacingM * 2)
        height: Shell.Form.active ? 1 : Style.dividerWidth
        color: Shell.Form.active ? ink.rule : Style.outlineVariant
    }

    Cf.CfInk {
        id: ink
    }
}
