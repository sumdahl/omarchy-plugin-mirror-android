import QtQuick
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Ui

Panel {
  id: root
  moduleName: "sumiran.mirror-android"
  ipcTarget: "sumiran.mirror-android"
  manageIpc: false

  property var anchorItem: null
  property var hostWidget: null
  readonly property var barIdentity: hostWidget || root

  readonly property string script: Qt.resolvedUrl("bin/mirror-phone").toString().replace(/^file:\/\//, "")

  property string view: "main"   // main | wireless | settings

  property string usbSerial: ""
  property string wifiSerial: ""
  property string connState: "none"   // none | ok | unauthorized | offline
  property bool busy: false
  property string errorText: ""
  property string infoText: ""

  property string pairAddr: ""
  property string pairCode: ""
  property string connectAddr: setting("lastWifiAddr", "")

  function open() {
    root.controller.show()
    refreshStatus()
  }

  function openFromHotkey() {
    root.controller.show()
    refreshStatus()
  }

  function close() {
    root.controller.hide()
  }

  function toggle() {
    if (root.opened) root.close()
    else root.open()
  }

  function switchPanel(direction) {
    if (root.bar && typeof root.bar.switchPanelFrom === "function")
      return root.bar.switchPanelFrom(root.barIdentity, direction)
    return false
  }

  function persistSetting(key, value) {
    if (!root.bar || !root.bar.shell || typeof root.bar.shell.updateEntryInline !== "function") return
    var entry = { id: root.moduleName }
    for (var k in settings) if (k !== "id") entry[k] = settings[k]
    entry[key] = value
    root.bar.shell.updateEntryInline(root.moduleName, entry)
  }

  function refreshStatus() {
    if (statusProc.running) statusProc.running = false
    statusProc.command = ["bash", root.script, "status"]
    statusProc.running = true
  }

  function mirror(profile) {
    if (root.busy) return
    root.busy = true
    root.errorText = ""
    var quality = setting("quality", "balanced")
    var audio = setting("audioEnabled", false) ? "on" : "off"
    var screenoff = setting("turnScreenOff", false) ? "on" : "off"
    applyProc.profile = profile
    applyProc.command = ["bash", root.script, profile,
      "--quality=" + quality, "--audio=" + audio, "--screenoff=" + screenoff]
    applyProc.running = true
  }

  function pair() {
    if (root.busy || !root.pairAddr || !root.pairCode) return
    root.busy = true
    root.errorText = ""
    root.infoText = ""
    wirelessProc.kind = "pair"
    wirelessProc.command = ["bash", root.script, "pair", root.pairAddr, root.pairCode]
    wirelessProc.running = true
  }

  function connect() {
    if (root.busy || !root.connectAddr) return
    root.busy = true
    root.errorText = ""
    root.infoText = ""
    wirelessProc.kind = "connect"
    wirelessProc.command = ["bash", root.script, "connect", root.connectAddr]
    wirelessProc.running = true
  }

  Process {
    id: statusProc
    stdout: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        var line = String(text || "").trim()
        var usb = line.match(/usb=(\S+)/)
        var wifi = line.match(/wifi=(\S+)/)
        var state = line.match(/state=(\S+)/)
        root.usbSerial = usb && usb[1] !== "none" ? usb[1] : ""
        root.wifiSerial = wifi && wifi[1] !== "none" ? wifi[1] : ""
        root.connState = state ? state[1] : "none"
      }
    }
  }

  Process {
    id: applyProc
    property string profile: ""
    stdout: StdioCollector { waitForEnd: true }
    stderr: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        var err = String(text || "").trim()
        if (err) root.errorText = err
      }
    }
    onExited: function(exitCode) {
      root.busy = false
      if (exitCode === 0 && !root.errorText) root.close()
      root.refreshStatus()
    }
  }

  Process {
    id: wirelessProc
    property string kind: ""
    stdout: StdioCollector { waitForEnd: true }
    stderr: StdioCollector {
      waitForEnd: true
      onStreamFinished: {
        var err = String(text || "").trim()
        if (err) root.errorText = err
      }
    }
    onExited: function(exitCode) {
      root.busy = false
      if (exitCode === 0 && !root.errorText) {
        if (wirelessProc.kind === "pair") {
          root.infoText = "Paired. Now enter the Connect address below."
        } else if (wirelessProc.kind === "connect") {
          root.infoText = "Connected."
          root.persistSetting("lastWifiAddr", root.connectAddr)
          root.view = "main"
        }
      }
      root.refreshStatus()
    }
  }

  Timer {
    interval: 2000
    running: root.opened
    repeat: true
    onTriggered: root.refreshStatus()
  }

  KeyboardPanel {
    id: panel
    anchorItem: root.anchorItem
    owner: root.barIdentity
    bar: root.bar
    open: root.opened
    focusTarget: keyCatcher
    contentWidth: panel.fittedContentWidth(Style.space(360))
    contentHeight: panel.fittedContentHeight(layoutColumn.implicitHeight)

    PanelKeyCatcher {
      id: keyCatcher
      anchors.fill: parent
      blocked: pairAddrField.activeFocus || pairCodeField.activeFocus || connectAddrField.activeFocus
      onCloseRequested: root.close()
      onTabRequested: function(direction) { root.switchPanel(direction) }

      Column {
        id: layoutColumn
        width: parent.width
        spacing: Style.space(14)
        topPadding: Style.space(16)
        bottomPadding: Style.space(16)
        leftPadding: Style.space(16)
        rightPadding: Style.space(16)

        Row {
          width: parent.width - layoutColumn.leftPadding - layoutColumn.rightPadding
          spacing: Style.space(8)

          Text {
            text: "Mirror Android"
            color: root.bar.foreground
            font.family: root.bar.fontFamily
            font.pixelSize: Style.font.title
            font.bold: true
            elide: Text.ElideRight
            width: parent.width - navRow.implicitWidth - Style.space(8)
          }

          Row {
            id: navRow
            spacing: Style.space(4)

            NavButton {
              label: "Mirror"
              active: root.view === "main"
              onClicked: root.view = "main"
            }

            NavButton {
              label: "Wireless"
              active: root.view === "wireless"
              onClicked: root.view = "wireless"
            }

            NavButton {
              label: "Settings"
              active: root.view === "settings"
              onClicked: root.view = "settings"
            }
          }
        }

        Text {
          text: root.connState === "ok"
            ? (root.usbSerial ? ("USB device connected (" + root.usbSerial + ")") : "")
              + (root.usbSerial && root.wifiSerial ? " · " : "")
              + (root.wifiSerial ? ("WiFi device connected (" + root.wifiSerial + ")") : "")
            : root.connState === "unauthorized" ? "Device found but unauthorized — check the phone screen"
            : root.connState === "offline" ? "Device offline"
            : "No device detected"
          color: Qt.darker(root.bar.foreground, 1.4)
          font.family: root.bar.fontFamily
          font.pixelSize: Style.font.bodySmall
          wrapMode: Text.WordWrap
          textFormat: Text.PlainText
          width: parent.width - layoutColumn.leftPadding - layoutColumn.rightPadding
        }

        // ---- Main view: the three mirror actions ----
        Column {
          visible: root.view === "main"
          width: parent.width - layoutColumn.leftPadding - layoutColumn.rightPadding
          spacing: Style.space(8)

          MirrorButton {
            width: parent.width
            label: root.busy && applyProc.profile === "usb-phone" ? "Launching…" : "Mirror (USB)"
            enabled: !root.busy && root.usbSerial !== ""
            onClicked: root.mirror("usb-phone")
          }

          MirrorButton {
            width: parent.width
            label: root.busy && applyProc.profile === "usb-tablet" ? "Launching…" : "Mirror (Tablet)"
            enabled: !root.busy && root.usbSerial !== ""
            onClicked: root.mirror("usb-tablet")
          }

          MirrorButton {
            width: parent.width
            label: root.busy && applyProc.profile === "wifi" ? "Launching…" : "Mirror (WiFi)"
            enabled: !root.busy && root.wifiSerial !== ""
            onClicked: root.mirror("wifi")
          }

          Text {
            text: "Tip: press F11 inside the mirrored window to toggle fullscreen."
            color: Qt.darker(root.bar.foreground, 1.6)
            font.family: root.bar.fontFamily
            font.pixelSize: Style.font.bodySmall
            wrapMode: Text.WordWrap
            textFormat: Text.PlainText
            width: parent.width
            topPadding: Style.space(4)
          }
        }

        // ---- Wireless view: pair + connect, no terminal needed ----
        Column {
          visible: root.view === "wireless"
          width: parent.width - layoutColumn.leftPadding - layoutColumn.rightPadding
          spacing: Style.space(10)

          Text {
            visible: root.wifiSerial !== ""
            text: "Already connected via WiFi (" + root.wifiSerial + "). Pair/Connect are only needed again after this disconnects or the phone reboots."
            color: "#98c379"
            font.family: root.bar.fontFamily
            font.pixelSize: Style.font.bodySmall
            wrapMode: Text.WordWrap
            textFormat: Text.PlainText
            width: parent.width
          }

          Text {
            text: "Pair (Settings → Developer options → Wireless debugging → Pair device with pairing code)"
            color: Qt.darker(root.bar.foreground, 1.4)
            font.family: root.bar.fontFamily
            font.pixelSize: Style.font.bodySmall
            wrapMode: Text.WordWrap
            textFormat: Text.PlainText
            width: parent.width
          }

          TextField {
            id: pairAddrField
            width: parent.width
            placeholderText: "Pairing address, e.g. 192.168.1.20:41234"
            font.pixelSize: Style.font.bodySmall
            onTextChanged: root.pairAddr = text
          }

          Text {
            text: "This address is different from Connect below — it only appears on the \"Pair device with pairing code\" screen and changes every time you open it."
            color: Qt.darker(root.bar.foreground, 1.7)
            font.family: root.bar.fontFamily
            font.pixelSize: Style.font.bodySmall
            wrapMode: Text.WordWrap
            textFormat: Text.PlainText
            width: parent.width
          }

          TextField {
            id: pairCodeField
            width: parent.width
            placeholderText: "6-digit pairing code"
            font.pixelSize: Style.font.bodySmall
            onTextChanged: root.pairCode = text
            Keys.onReturnPressed: function(event) { root.pair(); event.accepted = true }
          }

          MirrorButton {
            width: parent.width
            label: root.busy && wirelessProc.kind === "pair" ? "Pairing…" : "Pair"
            enabled: !root.busy && root.pairAddr !== "" && root.pairCode !== ""
            onClicked: root.pair()
          }

          Rectangle {
            width: parent.width
            height: Style.spacing.hairline
            color: root.bar.foreground
            opacity: 0.12
          }

          Text {
            text: "Connect (address shown at the top of the Wireless debugging screen)"
            color: Qt.darker(root.bar.foreground, 1.4)
            font.family: root.bar.fontFamily
            font.pixelSize: Style.font.bodySmall
            wrapMode: Text.WordWrap
            textFormat: Text.PlainText
            width: parent.width
          }

          TextField {
            id: connectAddrField
            width: parent.width
            text: root.connectAddr
            placeholderText: "Connect address, e.g. 192.168.1.20:44321"
            font.pixelSize: Style.font.bodySmall
            onTextChanged: root.connectAddr = text
            Keys.onReturnPressed: function(event) { root.connect(); event.accepted = true }
          }

          MirrorButton {
            width: parent.width
            label: root.busy && wirelessProc.kind === "connect" ? "Connecting…" : "Connect"
            enabled: !root.busy && root.connectAddr !== ""
            onClicked: root.connect()
          }

          Text {
            visible: root.infoText !== ""
            text: root.infoText
            color: "#98c379"
            font.family: root.bar.fontFamily
            font.pixelSize: Style.font.bodySmall
            wrapMode: Text.WordWrap
            textFormat: Text.PlainText
            width: parent.width
          }
        }

        // ---- Settings view: quality preset, audio, screen-off ----
        Column {
          visible: root.view === "settings"
          width: parent.width - layoutColumn.leftPadding - layoutColumn.rightPadding
          spacing: Style.space(10)

          Text {
            text: "Quality"
            color: root.bar.foreground
            font.family: root.bar.fontFamily
            font.pixelSize: Style.font.body
          }

          Row {
            id: qualityRow
            width: parent.width
            spacing: Style.space(6)

            NavButton {
              label: "Battery"
              active: setting("quality", "balanced") === "battery"
              width: (qualityRow.width - Style.space(12)) / 3
              onClicked: root.persistSetting("quality", "battery")
            }
            NavButton {
              label: "Balanced"
              active: setting("quality", "balanced") === "balanced"
              width: (qualityRow.width - Style.space(12)) / 3
              onClicked: root.persistSetting("quality", "balanced")
            }
            NavButton {
              label: "High"
              active: setting("quality", "balanced") === "high"
              width: (qualityRow.width - Style.space(12)) / 3
              onClicked: root.persistSetting("quality", "high")
            }
          }

          MirrorButton {
            width: parent.width
            label: "Audio: " + (setting("audioEnabled", false) ? "On" : "Off")
            enabled: true
            onClicked: root.persistSetting("audioEnabled", !setting("audioEnabled", false))
          }

          MirrorButton {
            width: parent.width
            label: "Turn screen off while mirroring: " + (setting("turnScreenOff", false) ? "On" : "Off")
            enabled: true
            onClicked: root.persistSetting("turnScreenOff", !setting("turnScreenOff", false))
          }
        }

        Text {
          visible: root.errorText !== ""
          text: root.errorText
          color: "#e06c75"
          font.family: root.bar.fontFamily
          font.pixelSize: Style.font.bodySmall
          wrapMode: Text.WordWrap
          textFormat: Text.PlainText
          width: parent.width - layoutColumn.leftPadding - layoutColumn.rightPadding
        }
      }
    }
  }

  component MirrorButton: Rectangle {
    id: btn
    property string label: ""
    property bool enabled: true
    signal clicked()

    height: Style.space(38)
    radius: Style.cornerRadius
    color: mouseArea.containsMouse && btn.enabled ? Qt.darker(root.bar.foreground, 6) : "transparent"
    border.width: 1
    border.color: Qt.alpha(root.bar.foreground, 0.18)
    opacity: btn.enabled ? 1 : 0.4

    Text {
      anchors.centerIn: parent
      text: btn.label
      color: root.bar.foreground
      font.family: root.bar.fontFamily
      font.pixelSize: Style.font.body
    }

    MouseArea {
      id: mouseArea
      anchors.fill: parent
      hoverEnabled: true
      enabled: btn.enabled
      cursorShape: btn.enabled ? Qt.PointingHandCursor : Qt.ArrowCursor
      onClicked: btn.clicked()
    }
  }

  component NavButton: Rectangle {
    id: navBtn
    property string label: ""
    property bool active: false
    signal clicked()

    width: navText.implicitWidth + Style.space(16)
    height: Style.space(28)
    radius: Style.cornerRadius
    color: navBtn.active ? Style.hoverFillFor(root.bar.foreground, Color.accent)
      : (navMouse.containsMouse ? Qt.darker(root.bar.foreground, 6) : "transparent")
    border.width: 1
    border.color: navBtn.active ? Color.accent : Qt.alpha(root.bar.foreground, 0.18)

    Text {
      id: navText
      anchors.centerIn: parent
      text: navBtn.label
      color: navBtn.active ? Style.hoverStateColor(root.bar.foreground, Color.accent) : root.bar.foreground
      font.family: root.bar.fontFamily
      font.pixelSize: Style.font.bodySmall
    }

    MouseArea {
      id: navMouse
      anchors.fill: parent
      hoverEnabled: true
      cursorShape: Qt.PointingHandCursor
      onClicked: navBtn.clicked()
    }
  }
}
