import QtQuick
import QtQuick.Controls
import Quickshell
import qs.Common
import qs.Services
import qs.DCommon.Widgets
import qs.Modals.Common
import qs.Widgets as Cf

Popup {
    id: processContextMenu

    property var processData: null
    property int selectedIndex: -1
    property bool keyboardNavigation: false
    property var parentFocusItem: null
    property var transientSurfaceTracker: null

    readonly property bool confirmationOpen: confirmation.opened
    // Coreflame: the form's menu plate, a title row naming the process, the form's ink.
    readonly property bool cfPlate: Form.active

    signal menuClosed
    signal processKilled

    onVisibleChanged: transientSurfaceTracker?.setActive(processContextMenu, visible || confirmationOpen, null)
    onConfirmationOpenChanged: transientSurfaceTracker?.setActive(processContextMenu, visible || confirmationOpen, null)
    Component.onDestruction: transientSurfaceTracker?.unregister(processContextMenu)

    Connections {
        target: processContextMenu.transientSurfaceTracker
        ignoreUnknownSignals: true

        function onCloseRequested() {
            processContextMenu.dismiss();
        }
    }

    property string submenu: ""
    readonly property string endTitle: ProcessActions.restartKind(processData) === "reload" ? I18n.tr("Quit or reload", "process menu: opens the quit, force quit, end tree and reload actions") : I18n.tr("Quit or restart", "process menu: opens the quit, force quit, end tree and restart actions")

    readonly property var mainItems: [
        {
            text: I18n.tr("Copy PID"),
            icon: "tag",
            action: copyPid,
            enabled: true
        },
        {
            text: I18n.tr("Copy Name"),
            icon: "content_copy",
            action: copyName,
            enabled: true
        },
        {
            text: I18n.tr("Copy Full Command"),
            icon: "code",
            action: copyFullCommand,
            enabled: true
        },
        {
            type: "separator"
        }
    ].concat(ProcessActions.canPause(processData) ? [
        {
            text: ProcessActions.isPaused(processData) ? I18n.tr("Resume", "process action: continue a paused process (SIGCONT)") : I18n.tr("Pause", "process action: freeze the process and everything it started (SIGSTOP)"),
            icon: ProcessActions.isPaused(processData) ? "play_arrow" : "pause",
            action: () => closeAndRun(process => ProcessActions.setPaused(process, !ProcessActions.isPaused(process))),
            enabled: true
        }
    ] : []).concat(ProcessActions.canSetPriority(processData) ? [
        {
            text: I18n.tr("Priority", "process action: opens the priority presets"),
            icon: "speed",
            action: () => Qt.callLater(setSubmenu, "priority"),
            enabled: true,
            submenu: "priority"
        }
    ] : []).concat([
        {
            text: endTitle,
            icon: "power_settings_new",
            action: () => Qt.callLater(setSubmenu, "end"),
            enabled: ProcessActions.canEnd(processData) || ProcessActions.canRestart(processData),
            submenu: "end"
        }
    ])

    readonly property var backItems: [
        {
            text: I18n.tr("Back"),
            icon: "arrow_back",
            action: () => Qt.callLater(setSubmenu, ""),
            enabled: true
        },
        {
            type: "separator"
        }
    ]

    readonly property var endItems: backItems.concat([
        {
            text: I18n.tr("Quit", "process action: ask the process to exit (SIGTERM)"),
            icon: "close",
            action: () => requestAction("quit"),
            enabled: ProcessActions.canEnd(processData),
            dangerous: true
        },
        {
            text: I18n.tr("Force quit", "process action: kill the process immediately (SIGKILL)"),
            icon: "dangerous",
            action: () => requestAction("force"),
            enabled: ProcessActions.canEnd(processData),
            dangerous: true
        },
        {
            text: I18n.tr("End process tree", "process action: quit the process and every process it started"),
            icon: "account_tree",
            action: () => requestAction("tree"),
            enabled: ProcessActions.canEnd(processData),
            dangerous: true
        },
        {
            text: ProcessActions.title("restart", processData),
            icon: "restart_alt",
            action: () => requestAction("restart"),
            enabled: ProcessActions.canRestart(processData)
        }
    ])

    readonly property var priorityItems: backItems.concat(ProcessActions.priorities.map(preset => ({
                text: preset.label,
                icon: preset === ProcessActions.priorityPreset(processData?.nice) ? "check" : "",
                action: () => closeAndRun(process => ProcessActions.setPriority(process, preset.nice)),
                enabled: true
            })))

    readonly property var menuItems: submenu === "end" ? endItems : submenu === "priority" ? priorityItems : mainItems

    function setSubmenu(name) {
        const from = submenu;
        submenu = name;
        selectedIndex = !keyboardNavigation ? -1 : name ? 2 : Math.max(0, mainItems.findIndex(item => item.submenu === from));
    }

    // The submenus can be taller than the main list; keep them inside the parent.
    onHeightChanged: {
        if (visible && parent)
            y = Math.max(0, Math.min(y, parent.height - height));
    }

    readonly property int visibleItemCount: {
        let count = 0;
        for (let i = 0; i < menuItems.length; i++) {
            if (menuItems[i].type !== "separator")
                count++;
        }
        return count;
    }

    function show(x, y, fromKeyboard) {
        let finalX = x;
        let finalY = y;

        if (processContextMenu.parent) {
            const parentWidth = processContextMenu.parent.width;
            const parentHeight = processContextMenu.parent.height;
            const menuWidth = processContextMenu.width;
            const menuHeight = processContextMenu.height;

            if (finalX + menuWidth > parentWidth)
                finalX = Math.max(0, parentWidth - menuWidth);
            if (finalY + menuHeight > parentHeight)
                finalY = Math.max(0, parentHeight - menuHeight);
        }

        processContextMenu.x = finalX;
        processContextMenu.y = finalY;
        submenu = "";
        keyboardNavigation = fromKeyboard || false;
        selectedIndex = fromKeyboard ? 0 : -1;
        open();
    }

    function selectNext() {
        if (visibleItemCount === 0)
            return;
        let current = selectedIndex;
        let next = current;
        do {
            next = (next + 1) % menuItems.length;
        } while (menuItems[next].type === "separator" && next !== current)
        selectedIndex = next;
    }

    function selectPrevious() {
        if (visibleItemCount === 0)
            return;
        let current = selectedIndex;
        let prev = current;
        do {
            prev = (prev - 1 + menuItems.length) % menuItems.length;
        } while (menuItems[prev].type === "separator" && prev !== current)
        selectedIndex = prev;
    }

    function activateSelected() {
        if (selectedIndex < 0 || selectedIndex >= menuItems.length)
            return;
        const item = menuItems[selectedIndex];
        if (item.type === "separator" || !item.enabled)
            return;
        item.action();
    }

    function copyPid() {
        if (processData)
            Quickshell.execDetached(["dms", "cl", "copy", "--", processData.pid.toString()]);
        close();
    }

    function copyName() {
        if (processData) {
            const name = processData.command || "";
            Quickshell.execDetached(["dms", "cl", "copy", "--", name]);
        }
        close();
    }

    function copyFullCommand() {
        if (processData) {
            const fullCmd = processData.fullCommand || processData.command || "";
            Quickshell.execDetached(["dms", "cl", "copy", "--", fullCmd]);
        }
        close();
    }

    function requestAction(action) {
        if (!processData || !(action === "restart" ? ProcessActions.canRestart(processData) : ProcessActions.canEnd(processData)))
            return;
        const process = Object.assign({}, processData);
        close();
        confirmation.open(process, action, action !== "restart" && ProcessActions.isCritical(process));
    }

    function closeAndRun(action) {
        if (!processData)
            return;
        const process = Object.assign({}, processData);
        close();
        action(process);
    }

    function dismiss() {
        close();
        confirmation.close();
    }

    ProcessActionDialog {
        id: confirmation
        parent: processContextMenu.parent
        onChosen: (action, process) => {
            if ((process?.pid ?? 0) <= 0)
                return;
            ProcessActions.run(action, process);
            processContextMenu.processKilled();
        }
        onOpenedChanged: {
            if (!opened)
                focusRestore.restart();
        }
    }

    DeferredAction {
        id: focusRestore
        onTriggered: {
            if (!processContextMenu.confirmationOpen && processContextMenu.parentFocusItem?.visible)
                processContextMenu.parentFocusItem.forceActiveFocus();
        }
    }

    width: ProcessListMetrics.menuWidth
    height: menuColumn.implicitHeight
    padding: 0
    // Modal so the click that closes the menu doesn't also act on the row under it.
    modal: true
    dim: false
    closePolicy: Popup.CloseOnEscape

    onClosed: {
        closePolicy = Popup.CloseOnEscape;
        submenu = "";
        keyboardNavigation = false;
        selectedIndex = -1;
        menuClosed();
        focusRestore.restart();
    }

    onOpened: {
        outsideClickTimer.start();
        if (keyboardNavigation)
            Qt.callLater(() => keyboardHandler.forceActiveFocus());
    }

    Timer {
        id: outsideClickTimer
        interval: 100
        onTriggered: processContextMenu.closePolicy = Popup.CloseOnEscape | Popup.CloseOnPressOutside
    }

    background: Rectangle {
        color: "transparent"
    }

    // Groups split at separators; each is its own card, so the end actions stand apart from the copy actions.
    readonly property var groups: {
        const out = [[]];
        menuItems.forEach((entry, index) => {
            if (entry.type === "separator")
                out.push([]);
            else
                out[out.length - 1].push({
                    "entry": entry,
                    "index": index
                });
        });
        return out.filter(g => g.length > 0);
    }

    contentItem: Item {
        Loader {
            anchors.fill: parent
            active: processContextMenu.cfPlate
            sourceComponent: Cf.CfMenuPlate {}
        }

        Cf.CfInk {
            id: ink
        }

        Item {
            id: keyboardHandler
            anchors.fill: parent
            focus: keyboardNavigation

            Keys.onPressed: event => {
                switch (event.key) {
                case Qt.Key_Down:
                case Qt.Key_J:
                    keyboardNavigation = true;
                    selectNext();
                    event.accepted = true;
                    return;
                case Qt.Key_Up:
                case Qt.Key_K:
                    keyboardNavigation = true;
                    selectPrevious();
                    event.accepted = true;
                    return;
                case Qt.Key_Return:
                case Qt.Key_Enter:
                case Qt.Key_Space:
                    activateSelected();
                    event.accepted = true;
                    return;
                case Qt.Key_Right:
                case Qt.Key_L:
                    if (menuItems[selectedIndex]?.submenu && menuItems[selectedIndex].enabled)
                        setSubmenu(menuItems[selectedIndex].submenu);
                    event.accepted = true;
                    return;
                case Qt.Key_Escape:
                case Qt.Key_Left:
                case Qt.Key_H:
                    if (submenu)
                        setSubmenu("");
                    else
                        close();
                    event.accepted = true;
                    return;
                }
            }
        }

        Column {
            id: menuColumn
            anchors.left: parent.left
            anchors.right: parent.right
            spacing: Theme.spacingXS

            StyledText {
                visible: processContextMenu.cfPlate && !!processContextMenu.processData
                width: parent.width
                height: 26
                leftPadding: 12
                rightPadding: 12
                verticalAlignment: Text.AlignVCenter
                text: ink.header((processContextMenu.processData?.command ?? "") + " · PID " + (processContextMenu.processData?.pid ?? ""))
                color: ink.head
                font.family: ink.headFont
                font.pixelSize: ink.headSize
                font.weight: Font.DemiBold
                font.letterSpacing: ink.headSpacing
                elide: Text.ElideRight
            }

            Repeater {
                model: processContextMenu.groups

                Rectangle {
                    id: groupCard
                    required property var modelData
                    required property int index
                    width: menuColumn.width
                    height: groupColumn.implicitHeight + ProcessListMetrics.menuPadding * 2
                    color: processContextMenu.cfPlate ? "transparent" : Theme.foregroundColor(Theme.chipSurfaceNested, Theme.isFloatingWindow(processContextMenu))
                    radius: Theme.windowRadius
                    border.color: Theme.outlineMedium
                    border.width: processContextMenu.cfPlate ? 0 : Theme.layerOutlineWidth

                    // Coreflame: on the plate the groups are one menu, split by a rule in the form's ink
                    Rectangle {
                        visible: processContextMenu.cfPlate && groupCard.index > 0
                        width: parent.width - Theme.spacingS * 2
                        height: 1
                        anchors.horizontalCenter: parent.horizontalCenter
                        y: -Math.round(menuColumn.spacing / 2) - 1
                        color: ink.rule
                    }

                    Column {
                        id: groupColumn
                        anchors.fill: parent
                        anchors.margins: ProcessListMetrics.menuPadding
                        spacing: Theme.groupedListGap

                        Repeater {
                            model: groupCard.modelData

                            Item {
                                id: row
                                required property var modelData
                                readonly property var entry: modelData.entry
                                readonly property int itemIndex: modelData.index
                                width: groupColumn.width
                                height: ProcessListMetrics.menuRowHeight

                                Rectangle {
                                    id: menuItem
                                    width: parent.width
                                    height: ProcessListMetrics.menuRowHeight
                                    radius: processContextMenu.cfPlate ? (Form.phainon ? height / 2 : 0) : Theme.cornerRadiusM
                                    readonly property bool lit: row.entry.enabled && ((keyboardNavigation && selectedIndex === row.itemIndex) || menuItemArea.containsMouse)
                                    // Coreflame: danger rows always carry the danger ink, as in the mockup
                                    readonly property color cfInk: !row.entry.enabled ? Theme.withAlpha(ink.muted, 0.5) : row.entry.dangerous ? ink.danger : lit ? ink.selText : ink.text
                                    color: {
                                        if (processContextMenu.cfPlate)
                                            return "transparent";
                                        if (!row.entry.enabled)
                                            return "transparent";
                                        const isSelected = keyboardNavigation && selectedIndex === row.itemIndex;
                                        if (row.entry.dangerous) {
                                            if (isSelected)
                                                return Theme.errorPressed;
                                            return menuItemArea.containsMouse ? Theme.errorHover : Theme.withAlpha(Theme.errorHover, 0);
                                        }
                                        if (isSelected)
                                            return Theme.selectedContainer;
                                        return menuItemArea.pressed ? Theme.withAlpha(Theme.onSurface, Theme.stateLayerPressed) : menuItemArea.containsMouse ? Theme.withAlpha(Theme.onSurface, Theme.stateLayerHover) : "transparent";
                                    }

                                    Cf.CfPick {
                                        anchors.fill: parent
                                        visible: processContextMenu.cfPlate && menuItem.lit
                                    }

                                    Row {
                                        anchors.left: parent.left
                                        anchors.leftMargin: Theme.spacingS
                                        anchors.right: parent.right
                                        anchors.rightMargin: Theme.spacingS
                                        anchors.verticalCenter: parent.verticalCenter
                                        spacing: Theme.spacingS

                                        DIcon {
                                            name: row.entry.icon || ""
                                            size: Theme.iconSizeSmall
                                            color: {
                                                if (processContextMenu.cfPlate)
                                                    return row.entry.dangerous || !row.entry.enabled ? menuItem.cfInk : menuItem.lit ? ink.selIcon : ink.icon;
                                                if (!row.entry.enabled)
                                                    return Theme.onSurface_38;
                                                const isSelected = keyboardNavigation && selectedIndex === row.itemIndex;
                                                if (row.entry.dangerous && (menuItemArea.containsMouse || isSelected))
                                                    return Theme.error;
                                                return Theme.surfaceText;
                                            }
                                            anchors.verticalCenter: parent.verticalCenter
                                        }

                                        StyledText {
                                            text: processContextMenu.cfPlate ? ink.tx(row.entry.text || "") : (row.entry.text || "")
                                            font.pixelSize: processContextMenu.cfPlate ? 14 : Theme.fontSizeSmall
                                            font.family: processContextMenu.cfPlate ? ink.font : resolvedFontFamily
                                            font.weight: Theme.fontWeight
                                            color: {
                                                if (processContextMenu.cfPlate)
                                                    return menuItem.cfInk;
                                                if (!row.entry.enabled)
                                                    return Theme.onSurface_38;
                                                const isSelected = keyboardNavigation && selectedIndex === row.itemIndex;
                                                if (row.entry.dangerous && (menuItemArea.containsMouse || isSelected))
                                                    return Theme.error;
                                                return Theme.surfaceText;
                                            }
                                            anchors.verticalCenter: parent.verticalCenter
                                            elide: Text.ElideRight
                                            width: parent.width - Theme.iconSizeSmall * (row.entry.submenu ? 2 : 1) - Theme.spacingS * (row.entry.submenu ? 2 : 1)
                                        }

                                        DIcon {
                                            visible: !!row.entry.submenu
                                            name: "chevron_right"
                                            size: Theme.iconSizeSmall - 2
                                            color: processContextMenu.cfPlate ? menuItem.cfInk : (row.entry.enabled ? Theme.surfaceText : Theme.onSurface_38)
                                            anchors.verticalCenter: parent.verticalCenter
                                        }
                                    }

                                    DRipple {
                                        id: menuItemRipple
                                        rippleColor: row.entry.dangerous ? Theme.error : Theme.surfaceText
                                        cornerRadius: menuItem.radius
                                    }

                                    MouseArea {
                                        id: menuItemArea
                                        anchors.fill: parent
                                        hoverEnabled: true
                                        cursorShape: row.entry.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
                                        enabled: row.entry.enabled ?? false
                                        onEntered: {
                                            keyboardNavigation = false;
                                            selectedIndex = row.itemIndex;
                                        }
                                        onPressed: mouse => menuItemRipple.trigger(mouse.x, mouse.y)
                                        onClicked: row.entry.action()
                                    }
                                }
                            }
                        }
                    }
                }
            }
        }
    }
}
