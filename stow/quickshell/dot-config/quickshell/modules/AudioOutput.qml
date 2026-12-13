import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Hyprland
import Quickshell.Wayland
import Quickshell.Services.Pipewire
import Quickshell.Io
import ".." as Config

// HUD-style audio output interface, themed to match the power menu.
PanelWindow {
    id: root

    anchors {
        top: true
        right: true
    }

    implicitWidth: 1
    implicitHeight: 1
    color: "transparent"

    // Track the current output sink.
    PwObjectTracker {
        objects: Pipewire.defaultAudioSink
            ? [Pipewire.defaultAudioSink]
            : []
    }

    Connections {
        target: Pipewire

        function onDefaultAudioSinkChanged() {
            console.log(
                "[AudioOutput] Active sink:",
                Pipewire.defaultAudioSink
                    ? Pipewire.defaultAudioSink.description
                    : "null"
            )
        }

        function onDefaultConfiguredAudioSinkChanged() {
            console.log(
                "[AudioOutput] Preferred sink:",
                Pipewire.preferredDefaultAudioSink
                    ? Pipewire.preferredDefaultAudioSink.description
                    : "null"
            )
        }
    }

    readonly property QtObject theme: Config.Theme.active

    // Layout
    readonly property int popupWidth: 440
    readonly property int popupOffset: 14
    readonly property int headerHeight: 52
    readonly property int rowHeight: 54
    readonly property int volumeHeight: 56
    readonly property int itemSpacing: 14

    // PipeWire service status shown in the header.
    readonly property bool pipewireReady: Pipewire.ready
    readonly property string pipewireStatus: pipewireReady
        ? "READY"
        : "OFFLINE"
    readonly property color pipewireStatusColor: pipewireReady
        ? root.theme.green
        : root.theme.red

    // Available audio output devices (sorted A-Z)
    property var audioDevices: Pipewire.nodes.values
        .filter(node =>
            node.isSink &&
            !node.isStream &&
            node.audio !== null
        )
        .sort((a, b) => {
            const nameA = (
                a.description ||
                a.name ||
                "Unknown device"
            )

            const nameB = (
                b.description ||
                b.name ||
                "Unknown device"
            )

            return nameA.localeCompare(
                nameB,
                undefined,
                {
                    sensitivity: "base",
                    numeric: true
                }
            )
        })

    // Last selected output device, persisted across restarts.
    readonly property string sinkStatePath:
        Quickshell.statePath("audio-output.json")

    readonly property string savedSinkName:
        sinkFile.adapter
            ? sinkFile.adapter.sinkName
            : ""

    // Saved sink restore runs once, briefly after startup.
    property bool savedSinkRestored: false
    property bool userPickedSink: false
    property int restoreAttempts: 0

    function tryRestoreSavedSink() {
        if (root.savedSinkRestored || root.userPickedSink)
            return

        const name = root.savedSinkName

        if (!name || !Pipewire.ready)
            return

        const match = root.audioDevices.find(
            device => device.name === name
        )

        // The device may still be enumerating; the retry timer will
        // try again until the restore window closes.
        if (!match)
            return

        root.savedSinkRestored = true
        restoreTimer.stop()

        const current = Pipewire.preferredDefaultAudioSink

        if (!current || current.name !== match.name)
            Pipewire.preferredDefaultAudioSink = match
    }

    function rememberSelectedSink(node) {
        if (!node || !node.name)
            return

        root.userPickedSink = true
        sinkFile.adapter.sinkName = node.name
        sinkFile.writeAdapter()
    }

    FileView {
        id: sinkFile

        path: root.sinkStatePath
        printErrors: false
        preload: true

        onLoaded: root.tryRestoreSavedSink()

        JsonAdapter {
            property string sinkName: ""
        }
    }

    Timer {
        id: restoreTimer

        // Give late-appearing sinks (USB/Bluetooth) a grace period.
        interval: 1000
        repeat: true
        running: !root.savedSinkRestored
            && !root.userPickedSink
            && root.savedSinkName.length > 0
            && Pipewire.ready
            && root.restoreAttempts < 30

        onTriggered: {
            root.restoreAttempts += 1
            root.tryRestoreSavedSink()
        }
    }

    Component.onCompleted: root.tryRestoreSavedSink()

    readonly property bool sinkReady:
        Pipewire.defaultAudioSink !== null &&
        Pipewire.defaultAudioSink.audio !== null

    readonly property real volumeLevel: sinkReady
        ? Pipewire.defaultAudioSink.audio.volume
        : 0

    readonly property bool muted: sinkReady
        ? Pipewire.defaultAudioSink.audio.muted
        : false

    readonly property string volumeIcon: {
        if (!root.sinkReady || root.muted || root.volumeLevel <= 0)
            return "󰝑" // nf-md-volume_off

        if (root.volumeLevel < 0.5)
            return "󰖀" // nf-md-volume_low

        return "󰕾" // nf-md-volume_high
    }

    // IPC controls
    IpcHandler {
        target: "audioOutput"

        function toggle(): void {
            popup.visible = !popup.visible
        }

        function open(): void {
            popup.visible = true
        }

        function close(): void {
            popup.visible = false
        }
    }

    // Audio output popup
    PopupWindow {
        id: popup

        anchor.window: root
        anchor.rect.x: root.width - width - root.popupOffset
        anchor.rect.y: root.popupOffset

        implicitWidth: root.popupWidth
        implicitHeight: layout.implicitHeight

        visible: false
        grabFocus: true
        color: "transparent"

        Rectangle {
            id: surface

            anchors.fill: parent

            color: root.theme.background
            radius: root.theme.radius
            clip: true

            // Section backgrounds: body darkest, header one step lighter.
            Rectangle {
                id: bodyBlock

                anchors.fill: parent
                color: root.theme.background
            }

            Rectangle {
                id: headerBlock

                anchors {
                    top: parent.top
                    left: parent.left
                    right: parent.right
                }
                height: root.headerHeight
                color: root.theme.surface
            }

            Item {
                id: layout

                anchors {
                    top: parent.top
                    left: parent.left
                    right: parent.right
                }

                implicitHeight: header.height
                    + separator.height
                    + body.implicitHeight

                // Header bar.
                Item {
                    id: header

                    width: layout.width
                    height: root.headerHeight

                    Row {
                        anchors {
                            left: parent.left
                            leftMargin: 24
                            verticalCenter: parent.verticalCenter
                        }
                        spacing: 10

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "󰓃" // nf-md-speaker
                            color: root.theme.accent

                            font.family: root.theme.fontFamily
                            font.pixelSize: 24
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "AUDIO MENU"
                            color: root.theme.text
                            font.family: root.theme.fontFamily
                            font.pixelSize: 21
                            font.bold: true
                            font.letterSpacing: 1.4
                        }
                    }

                    Row {
                        anchors {
                            right: parent.right
                            rightMargin: 24
                            verticalCenter: parent.verticalCenter
                        }
                        spacing: 8

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: "PIPEWIRE -"
                            color: root.theme.accent

                            font.family: root.theme.fontFamily
                            font.pixelSize: 10
                            font.bold: true
                            font.letterSpacing: 1.5
                        }

                        // Animated status dot.
                        Item {
                            id: statusIndicator

                            anchors.verticalCenter: parent.verticalCenter
                            width: 8
                            height: 8

                            // Pulsing halo.
                            Rectangle {
                                id: statusPulse

                                anchors.centerIn: parent
                                width: 8
                                height: 8
                                radius: width / 2

                                color: root.pipewireStatusColor
                                opacity: 0

                                SequentialAnimation {
                                    running: popup.visible
                                    loops: Animation.Infinite

                                    ParallelAnimation {
                                        NumberAnimation {
                                            target: statusPulse
                                            property: "scale"
                                            from: 1
                                            to: 2.6
                                            duration: 1200
                                            easing.type: Easing.OutCubic
                                        }

                                        NumberAnimation {
                                            target: statusPulse
                                            property: "opacity"
                                            from: 0.3
                                            to: 0
                                            duration: 1200
                                            easing.type: Easing.OutCubic
                                        }
                                    }

                                    PauseAnimation {
                                        duration: 300
                                    }

                                    PropertyAction {
                                        target: statusPulse
                                        property: "scale"
                                        value: 1
                                    }

                                    PropertyAction {
                                        target: statusPulse
                                        property: "opacity"
                                        value: 0.3
                                    }
                                }
                            }

                            // Steady core.
                            Rectangle {
                                id: statusDot

                                anchors.centerIn: parent
                                width: 6
                                height: 6
                                radius: width / 2

                                color: root.pipewireStatusColor

                                SequentialAnimation on opacity {
                                    running: popup.visible
                                    loops: Animation.Infinite

                                    NumberAnimation {
                                        from: 1
                                        to: 0.45
                                        duration: 700
                                        easing.type: Easing.InOutQuad
                                    }

                                    NumberAnimation {
                                        from: 0.45
                                        to: 1
                                        duration: 700
                                        easing.type: Easing.InOutQuad
                                    }
                                }
                            }
                        }

                        Text {
                            anchors.verticalCenter: parent.verticalCenter
                            text: root.pipewireStatus
                            color: root.pipewireStatusColor

                            font.family: root.theme.fontFamily
                            font.pixelSize: 10
                            font.bold: true
                            font.letterSpacing: 1.5
                        }
                    }
                }

                // Header/body separation line.
                Item {
                    id: separator

                    anchors.top: header.bottom
                    width: layout.width
                    height: 2

                    Rectangle {
                        anchors.fill: parent
                        color: root.theme.accent
                        opacity: 1.0
                    }
                }

                // Dialog body
                Column {
                    id: body

                    anchors {
                        top: separator.bottom
                        left: parent.left
                        right: parent.right
                        leftMargin: 24
                        rightMargin: 24
                    }

                    topPadding: 16
                    bottomPadding: 24
                    spacing: root.itemSpacing

                    // Master volume block.
                    Rectangle {
                        id: volumeBlock

                        width: body.width
                        height: root.volumeHeight

                        radius: root.theme.radius
                        color: "transparent"

                        // Subtle accent wash from top to bottom.
                        gradient: Gradient {
                            GradientStop {
                                position: 0.0
                                color: Qt.rgba(
                                    root.theme.accent.r,
                                    root.theme.accent.g,
                                    root.theme.accent.b,
                                    0.07
                                )
                            }

                            GradientStop {
                                position: 1.0
                                color: Qt.rgba(1, 1, 1, 0.01)
                            }
                        }

                        Row {
                            anchors {
                                fill: parent
                                leftMargin: 16
                                rightMargin: 16
                            }
                            spacing: 14

                            Text {
                                width: 24
                                height: parent.height

                                text: root.volumeIcon
                                color: root.theme.accent
                                opacity: 0.9
                                verticalAlignment: Text.AlignVCenter
                                horizontalAlignment: Text.AlignHCenter

                                font.pixelSize: 20
                                font.family: root.theme.fontFamily

                                Behavior on color {
                                    ColorAnimation {
                                        duration: 120
                                    }
                                }
                            }

                            Slider {
                                id: volumeSlider

                                width: parent.width - 24 - 52 - 28
                                height: parent.height

                                from: 0.0
                                to: 1.0
                                stepSize: 0.01

                                enabled: root.sinkReady

                                value: enabled
                                    ? Pipewire.defaultAudioSink.audio.volume
                                    : 0

                                onMoved: {
                                    const sink = Pipewire.defaultAudioSink

                                    if (sink && sink.audio)
                                        sink.audio.volume = value
                                }

                                WheelHandler {
                                    acceptedDevices:
                                        PointerDevice.Mouse |
                                        PointerDevice.TouchPad

                                    target: null

                                    onWheel: function(event) {
                                        if (!volumeSlider.enabled)
                                            return

                                        const delta = event.angleDelta.y

                                        if (delta === 0)
                                            return

                                        const step = volumeSlider.stepSize
                                        const newValue = volumeSlider.value
                                            + (delta > 0 ? step : -step)

                                        volumeSlider.value = Math.max(
                                            volumeSlider.from,
                                            Math.min(
                                                volumeSlider.to,
                                                newValue
                                            )
                                        )

                                        const sink =
                                            Pipewire.defaultAudioSink

                                        if (sink && sink.audio)
                                            sink.audio.volume =
                                                volumeSlider.value

                                        event.accepted = true
                                    }
                                }

                                // Themed slider background
                                background: Rectangle {
                                    x: volumeSlider.leftPadding
                                    y: volumeSlider.topPadding
                                        + volumeSlider.availableHeight / 2
                                        - height / 2

                                    width: volumeSlider.availableWidth
                                    height: root.theme.sliderThickness
                                    radius: root.theme.radius
                                    color: root.theme.surfaceHover

                                    Rectangle {
                                        width: volumeSlider.visualPosition
                                            * parent.width
                                        height: parent.height
                                        radius: root.theme.radius
                                        color: root.theme.accent
                                    }
                                }

                                // Themed slider handle
                                handle: Rectangle {
                                    x: volumeSlider.leftPadding
                                        + volumeSlider.visualPosition
                                        * (volumeSlider.availableWidth
                                            - width)
                                    y: volumeSlider.topPadding
                                        + volumeSlider.availableHeight / 2
                                        - height / 2

                                    width: root.theme.sliderHandleSize
                                    height: root.theme.sliderHandleSize
                                    radius: root.theme.radius
                                    color: root.theme.background
                                    border.width: 2
                                    border.color: root.theme.accent
                                }
                            }

                            Text {
                                width: 52
                                height: parent.height

                                text: root.muted
                                    ? "MUTE"
                                    : Math.round(volumeSlider.value * 100)
                                        + "%"

                                color: root.theme.accent
                                opacity: volumeSlider.enabled ? 1 : 0.4

                                horizontalAlignment: Text.AlignRight
                                verticalAlignment: Text.AlignVCenter

                                font.pixelSize: 16
                                font.bold: true
                                font.family: root.theme.fontFamily
                                font.letterSpacing: 1.0
                            }
                        }
                    }

                    // Output device section label.
                    Item {
                        id: sectionLabel

                        width: body.width
                        height: 16

                        Text {
                            id: sectionLabelText

                            anchors.verticalCenter: parent.verticalCenter

                            text: "OUTPUT DEVICES"
                            color: root.theme.textSubtle
                            opacity: 0.55

                            font.family: root.theme.fontFamily
                            font.pixelSize: 9
                            font.bold: true
                            font.letterSpacing: 1.6
                        }

                        Rectangle {
                            anchors {
                                left: sectionLabelText.right
                                leftMargin: 12
                                right: parent.right
                                verticalCenter: parent.verticalCenter
                            }
                            height: 1

                            color: root.theme.accent
                            opacity: 0.18
                        }
                    }

                    // Output device list
                    Repeater {
                        id: deviceRepeater

                        model: popup.visible ? root.audioDevices : []

                        delegate: Rectangle {
                            id: deviceRow

                            required property int index
                            required property var modelData

                            readonly property bool isSelected:
                                Pipewire.defaultAudioSink === modelData

                            property bool isHovered: false

                            readonly property bool highlighted:
                                isSelected || isHovered

                            // Device icon selection
                            readonly property string deviceIcon: {
                                const name = (
                                    (modelData.description || "") + " " +
                                    (modelData.name || "")
                                ).toLowerCase()

                                if (name.includes("headphone") ||
                                    name.includes("headset") ||
                                    name.includes("earbud") ||
                                    name.includes("earphone")) {
                                    return "󰋋" // nf-md-headphones
                                }

                                if (name.includes("usb")) {
                                    return "󰋋" // nf-md-headphones
                                }

                                if (name.includes("bluetooth") ||
                                    name.includes("bluez")) {
                                    return "󰂯" // nf-md-bluetooth
                                }

                                if (name.includes("hdmi") ||
                                    name.includes("displayport") ||
                                    name.includes("display port")) {
                                    return "󰡁" // nf-md-monitor_speaker
                                }

                                if (name.includes("speaker") ||
                                    name.includes("analog") ||
                                    name.includes("built-in") ||
                                    name.includes("built in")) {
                                    return "󰓃" // nf-md-speaker
                                }

                                return "󰓃" // nf-md-speaker
                            }

                            width: body.width
                            height: root.rowHeight

                            radius: root.theme.radius
                            color: highlighted
                                ? Qt.rgba(
                                    root.theme.accent.r,
                                    root.theme.accent.g,
                                    root.theme.accent.b,
                                    0.10
                                )
                                : Qt.rgba(1, 1, 1, 0.015)
                            border.width: 2
                            border.color: highlighted
                                ? root.theme.accent
                                : Qt.rgba(
                                    root.theme.accent.r,
                                    root.theme.accent.g,
                                    root.theme.accent.b,
                                    0.16
                                )

                            Behavior on color {
                                ColorAnimation {
                                    duration: 120
                                }
                            }

                            Behavior on border.color {
                                ColorAnimation {
                                    duration: 120
                                }
                            }

                            MouseArea {
                                id: hoverArea

                                anchors.fill: parent
                                hoverEnabled: true
                                cursorShape: Qt.PointingHandCursor

                                onEntered: deviceRow.isHovered = true
                                onExited: deviceRow.isHovered = false

                                onClicked: {
                                    deviceRow.isHovered = false
                                    Pipewire.preferredDefaultAudioSink =
                                        modelData
                                    root.rememberSelectedSink(modelData)
                                    popup.visible = false
                                }
                            }

                            // Highlighted top edge.
                            Rectangle {
                                anchors {
                                    top: parent.top
                                    left: parent.left
                                    right: parent.right
                                }
                                height: 2

                                color: root.theme.accent
                                opacity: deviceRow.highlighted ? 1 : 0

                                Behavior on opacity {
                                    NumberAnimation {
                                        duration: 120
                                    }
                                }
                            }

                            // Index tag.
                            Text {
                                id: indexTag

                                anchors {
                                    left: parent.left
                                    verticalCenter: parent.verticalCenter
                                    leftMargin: 16
                                }

                                text: "0" + (deviceRow.index + 1)
                                color: deviceRow.highlighted
                                    ? root.theme.accent
                                    : root.theme.textSubtle
                                opacity: deviceRow.highlighted ? 0.9 : 0.3

                                font.family: root.theme.fontFamily
                                font.pixelSize: 10
                                font.letterSpacing: 1.2
                            }

                            // Device icon.
                            Text {
                                id: deviceIconText

                                anchors {
                                    left: indexTag.right
                                    leftMargin: 12
                                    verticalCenter: parent.verticalCenter
                                }

                                width: 24

                                text: deviceRow.deviceIcon
                                color: root.theme.accent
                                opacity: deviceRow.highlighted ? 1 : 0.75

                                horizontalAlignment: Text.AlignHCenter
                                verticalAlignment: Text.AlignVCenter

                                font.pixelSize: 19
                                font.family: root.theme.fontFamily

                                Behavior on opacity {
                                    NumberAnimation {
                                        duration: 120
                                    }
                                }
                            }

                            // Active badge / status marker.
                            Item {
                                id: rowStatus

                                anchors {
                                    right: parent.right
                                    verticalCenter: parent.verticalCenter
                                    rightMargin: 16
                                }

                                width: deviceRow.isSelected ? 54 : 6
                                height: 18

                                Rectangle {
                                    id: activeBadge

                                    anchors.fill: parent
                                    visible: deviceRow.isSelected

                                    radius: root.theme.radius
                                    color: Qt.rgba(
                                        root.theme.accent.r,
                                        root.theme.accent.g,
                                        root.theme.accent.b,
                                        0.12
                                    )
                                    border.width: 1
                                    border.color: root.theme.accent

                                    Text {
                                        anchors.centerIn: parent

                                        text: "ACTIVE"
                                        color: root.theme.accent

                                        font.family: root.theme.fontFamily
                                        font.pixelSize: 8
                                        font.bold: true
                                        font.letterSpacing: 1.2
                                    }
                                }

                                Rectangle {
                                    id: statusSquare

                                    visible: !deviceRow.isSelected

                                    anchors {
                                        right: parent.right
                                        verticalCenter: parent.verticalCenter
                                    }

                                    width: 6
                                    height: 6

                                    color: deviceRow.highlighted
                                        ? root.theme.accent
                                        : "transparent"
                                    border.width: 1
                                    border.color: deviceRow.highlighted
                                        ? root.theme.accent
                                        : Qt.rgba(
                                            root.theme.accent.r,
                                            root.theme.accent.g,
                                            root.theme.accent.b,
                                            0.3
                                        )

                                    Behavior on color {
                                        ColorAnimation {
                                            duration: 120
                                        }
                                    }

                                    Behavior on border.color {
                                        ColorAnimation {
                                            duration: 120
                                        }
                                    }
                                }
                            }

                            // Device name.
                            Text {
                                anchors {
                                    left: deviceIconText.right
                                    leftMargin: 12
                                    right: rowStatus.left
                                    rightMargin: 12
                                    verticalCenter: parent.verticalCenter
                                }

                                text: deviceRow.modelData.description
                                    || deviceRow.modelData.name
                                    || "Unknown device"

                                color: deviceRow.highlighted
                                    ? root.theme.text
                                    : root.theme.textMuted
                                elide: Text.ElideRight

                                font.pixelSize: 13
                                font.family: root.theme.fontFamily
                                font.bold: deviceRow.isSelected
                                font.letterSpacing: 0.3

                                Behavior on color {
                                    ColorAnimation {
                                        duration: 120
                                    }
                                }
                            }
                        }
                    }

                    // Empty state.
                    Text {
                        width: body.width
                        height: 40

                        text: "NO OUTPUT DEVICES"
                        color: root.theme.textSubtle
                        opacity: 0.4
                        visible: deviceRepeater.count === 0

                        horizontalAlignment: Text.AlignHCenter
                        verticalAlignment: Text.AlignVCenter

                        font.family: root.theme.fontFamily
                        font.pixelSize: 10
                        font.bold: true
                        font.letterSpacing: 1.5
                    }

                }
            }

            // Crisp frame drawn above the section backgrounds.
            Rectangle {
                id: frame

                anchors.fill: parent
                color: "transparent"
                radius: root.theme.radius
                border.width: 2
                border.color: root.theme.accent
            }
        }

        // Keyboard handling.
        Item {
            anchors.fill: parent
            focus: true

            Keys.onPressed: function(event) {
                if (event.key === Qt.Key_Escape) {
                    popup.visible = false
                    event.accepted = true
                }
            }
        }
    }
}
