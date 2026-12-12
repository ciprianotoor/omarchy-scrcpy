import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui

BarWidget {
  id: root
  moduleName: "cipriano.scrcpy"
  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  property bool popupOpen: false
  property bool settingsOpen: false
  property bool devicesLoaded: false
  property var devices: []
  property string statusKey: ""
  property string statusDetail: ""
  property string selectedDeviceSerial: ""
  property string probingSerial: ""
  property string detectedSerial: ""
  property int detectedWidth: 0
  property int detectedHeight: 0
  property int detectedSmallestWidthDp: 0
  property string detectedFormFactor: ""
  property string recommendedMaxSize: "0"
  property string screenInfoKey: ""
  property string screenInfoDetail: ""
  readonly property color foreground: root.bar ? root.bar.foreground : Commons.Color.foreground
  readonly property string fontFamily: root.bar ? root.bar.fontFamily : Style.font.family
  readonly property string maxSize: settingChoice("maxSize", ["0", "720", "1080", "1440"], "0")
  readonly property string videoBitRate: settingChoice("videoBitRate", ["4M", "8M", "16M", "32M"], "8M")
  readonly property string maxFps: settingChoice("maxFps", ["0", "30", "60", "90", "120"], "0")
  readonly property bool fullscreen: settingBoolean("fullscreen", false)
  readonly property bool stayAwake: settingBoolean("stayAwake", false)
  readonly property bool audioEnabled: settingBoolean("audioEnabled", true)

  function close() {
    popupOpen = false
    settingsOpen = false
  }

  function settingChoice(name, options, fallback) {
    var value = root.settings ? root.settings[name] : undefined
    return options.indexOf(value) >= 0 ? value : fallback
  }

  function settingBoolean(name, fallback) {
    var value = root.settings ? root.settings[name] : undefined
    return typeof value === "boolean" ? value : fallback
  }

  function saveSetting(name, value) {
    var entry = { id: root.moduleName }
    if (root.settings) {
      for (var key in root.settings) {
        if (key !== "id") entry[key] = root.settings[key]
      }
    }
    entry[name] = value
    root.settings = entry
    if (root.bar && root.bar.shell && typeof root.bar.shell.updateEntryInline === "function")
      root.bar.shell.updateEntryInline(root.moduleName, entry)
  }

  function cycleSetting(name, options, current) {
    var index = options.indexOf(current)
    saveSetting(name, options[(index + 1) % options.length])
  }

  function readyDeviceSerials() {
    var serials = []
    for (var i = 0; i < devices.length; i++) {
      if (devices[i].state === "device") serials.push(devices[i].serial)
    }
    return serials
  }

  function openSettings() {
    settingsOpen = true
    var serials = readyDeviceSerials()
    if (serials.indexOf(selectedDeviceSerial) < 0)
      selectedDeviceSerial = serials.length > 0 ? serials[0] : ""
    if (selectedDeviceSerial !== "") detectScreen()
  }

  function cycleDevice() {
    var serials = readyDeviceSerials()
    if (serials.length === 0) {
      selectedDeviceSerial = ""
      screenInfoKey = "detectNoDevice"
      return
    }
    var index = serials.indexOf(selectedDeviceSerial)
    selectedDeviceSerial = serials[(index + 1) % serials.length]
    detectScreen()
  }

  function detectScreen() {
    if (selectedDeviceSerial === "" || screenSizeProbe.running || screenDensityProbe.running) return
    if (!/^[A-Za-z0-9._:-]{1,128}$/.test(selectedDeviceSerial)) return
    probingSerial = selectedDeviceSerial
    detectedSerial = ""
    detectedWidth = 0
    detectedHeight = 0
    screenInfoKey = "detectingScreen"
    screenInfoDetail = ""
    screenSizeProbe.command = ["adb", "-s", probingSerial, "shell", "wm", "size"]
    screenSizeProbe.running = true
  }

  function parseScreenSize(output) {
    if (typeof output !== "string" || output.length > 4096) return null
    var match = output.match(/Physical size:\s*(\d{1,5})x(\d{1,5})/)
      || output.match(/Override size:\s*(\d{1,5})x(\d{1,5})/)
    if (!match) return null
    var width = Number(match[1])
    var height = Number(match[2])
    if (width < 1 || height < 1 || width > 16384 || height > 16384) return null
    return { width: width, height: height }
  }

  function parseScreenDensity(output) {
    if (typeof output !== "string" || output.length > 4096) return 0
    var match = output.match(/Physical density:\s*(\d{1,4})/)
      || output.match(/Override density:\s*(\d{1,4})/)
    if (!match) return 0
    var density = Number(match[1])
    return density >= 72 && density <= 1000 ? density : 0
  }

  function failScreenDetection(errorText) {
    screenInfoKey = "detectFailed"
    screenInfoDetail = String(errorText || "").trim().slice(0, 160)
  }

  function applyScreenRecommendation() {
    if (detectedSerial !== selectedDeviceSerial) return
    saveSetting("maxSize", recommendedMaxSize)
    screenInfoKey = "recommendationApplied"
    screenInfoDetail = ""
  }

  function refreshDevices() {
    if (deviceProbe.running) return
    statusKey = "checking"
    statusDetail = ""
    deviceProbe.running = true
  }

  function endpointIsValid(value) {
    var parts = String(value).trim().split(":")
    if (parts.length !== 2) return false
    var octets = parts[0].split(".")
    if (octets.length !== 4) return false
    for (var i = 0; i < octets.length; i++) {
      if (!/^[0-9]{1,3}$/.test(octets[i]) || Number(octets[i]) > 255) return false
    }
    return /^[0-9]{1,5}$/.test(parts[1])
      && Number(parts[1]) >= 1 && Number(parts[1]) <= 65535
  }

  function runAdb(args, successKey, failureKey) {
    if (adbAction.running) return
    pendingSuccessKey = successKey
    pendingFailureKey = failureKey
    statusKey = "checking"
    statusDetail = ""
    adbAction.command = ["adb"].concat(args)
    adbAction.running = true
  }

  function pairWireless() {
    var endpoint = endpointField.text.trim()
    var code = pairingCodeField.text.trim()
    if (!endpointIsValid(endpoint)) {
      statusKey = "invalidEndpoint"
      statusDetail = ""
      return
    }
    if (!/^[0-9]{6}$/.test(code)) {
      statusKey = "invalidPairCode"
      statusDetail = ""
      return
    }
    runAdb(["pair", endpoint, code], "paired", "pairFailed")
  }

  function connectWireless() {
    var endpoint = endpointField.text.trim()
    if (!endpointIsValid(endpoint)) {
      statusKey = "invalidEndpoint"
      statusDetail = ""
      return
    }
    runAdb(["connect", endpoint], "connected", "connectFailed")
  }

  function disconnectWireless(serial) {
    if (!/^[A-Za-z0-9._:-]{1,128}$/.test(serial)) return
    runAdb(["disconnect", serial], "disconnected", "disconnectFailed")
  }

  function launchScrcpy(serial) {
    if (!/^[A-Za-z0-9._:-]{1,128}$/.test(serial)) return
    if (scrcpyProcess.running) {
      statusKey = "scrcpyBusy"
      statusDetail = ""
      return
    }
    statusKey = "launching"
    statusDetail = ""
    var command = ["scrcpy", "--serial", serial]
    if (maxSize !== "0") command.push("--max-size", maxSize)
    command.push("--video-bit-rate", videoBitRate)
    if (maxFps !== "0") command.push("--max-fps", maxFps)
    if (fullscreen) command.push("--fullscreen")
    if (stayAwake) command.push("--stay-awake")
    if (!audioEnabled) command.push("--no-audio")
    scrcpyProcess.command = command
    scrcpyProcess.running = true
  }

  function deviceStateText(state) {
    if (state === "device") return strings.t("device")
    if (state === "unauthorized") return strings.t("unauthorized")
    if (state === "offline") return strings.t("offline")
    return strings.t("unknown")
  }

  Commons.Translations {
    id: strings
    directory: Qt.resolvedUrl("i18n")
  }

  property string pendingSuccessKey: ""
  property string pendingFailureKey: ""

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: ""
    labelText: "scrcpy"
    iconComponent: Component {
      Image {
        source: "file:///usr/share/icons/hicolor/256x256/apps/scrcpy.png"
        sourceSize: Qt.size(256, 256)
        fillMode: Image.PreserveAspectFit
        smooth: true
      }
    }
    tooltipText: strings.t("tooltip")
    onPressed: function(mouseButton) {
      if (mouseButton === Qt.LeftButton) {
        root.popupOpen = !root.popupOpen
        if (root.popupOpen) root.refreshDevices()
      }
    }
  }

  PopupCard {
    id: popup
    anchorItem: button
    bar: root.bar
    owner: root
    open: root.popupOpen
    contentWidth: popup.fittedContentWidth(Style.space(390))
    contentHeight: popup.fittedContentHeight(content.implicitHeight, Style.space(620))

    Column {
      id: content
      width: parent.width
      spacing: Style.space(10)

      Column {
        id: mainPage
        width: parent.width
        spacing: Style.space(10)
        visible: !root.settingsOpen

        Row {
          width: parent.width
          spacing: Style.space(10)

          Column {
            width: parent.width - headerActions.implicitWidth - parent.spacing
            spacing: Style.space(3)

            Text {
              width: parent.width
              text: strings.t("title")
              color: root.foreground
              font.family: root.fontFamily
              font.pixelSize: Style.font.subtitle
              font.bold: true
              textFormat: Text.PlainText
            }

            Text {
              width: parent.width
              text: strings.t("subtitle")
              color: Qt.darker(root.foreground, 1.35)
              font.family: root.fontFamily
              font.pixelSize: Style.font.caption
              wrapMode: Text.WordWrap
              textFormat: Text.PlainText
            }
          }

          Row {
            id: headerActions
            spacing: Style.space(4)

            Button {
              text: strings.t("settings")
              foreground: Commons.Color.accent
              bordered: true
              onClicked: root.openSettings()
            }

            Button {
              id: refreshButton
              text: strings.t("refresh")
              foreground: Commons.Color.accent
              bordered: true
              onClicked: root.refreshDevices()
            }
          }
        }

        Text {
          visible: root.statusKey !== ""
          width: parent.width
          text: strings.t(root.statusKey) + (root.statusDetail === "" ? "" : ": " + root.statusDetail)
          color: root.statusKey.endsWith("Failed") || root.statusKey === "deviceError"
            || root.statusKey === "invalidEndpoint" || root.statusKey === "invalidPairCode"
            ? Commons.Color.urgent : Qt.darker(root.foreground, 1.2)
          font.family: root.fontFamily
          font.pixelSize: Style.font.caption
          wrapMode: Text.WordWrap
          textFormat: Text.PlainText
        }

        PanelSeparator { foreground: root.foreground }

        Text {
          text: strings.t("devices")
          color: root.foreground
          font.family: root.fontFamily
          font.pixelSize: Style.font.body
          font.bold: true
          textFormat: Text.PlainText
        }

        Text {
          visible: root.devicesLoaded && root.devices.length === 0 && root.statusKey !== "deviceError"
          width: parent.width
          text: strings.t("noDevices")
          color: Qt.darker(root.foreground, 1.25)
          font.family: root.fontFamily
          font.pixelSize: Style.font.caption
          wrapMode: Text.WordWrap
          textFormat: Text.PlainText
        }

        ListView {
          id: deviceList
          width: parent.width
          height: Math.min(contentHeight, Style.space(210))
          implicitHeight: height
          visible: root.devices.length > 0
          clip: true
          spacing: Style.space(4)
          model: root.devices

          delegate: Rectangle {
            required property var modelData
            width: deviceList.width
            height: Style.space(72)
            radius: Style.cornerRadius
            color: Qt.alpha(root.foreground, 0.06)
            border.width: 1
            border.color: Qt.alpha(root.foreground, 0.14)

            Row {
              anchors.fill: parent
              anchors.margins: Style.space(6)
              spacing: Style.space(8)

              Column {
                anchors.verticalCenter: parent.verticalCenter
                width: parent.width - deviceActions.width - parent.spacing
                spacing: Style.space(3)

                Text {
                  width: parent.width
                  text: modelData.serial
                  color: root.foreground
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.body
                  elide: Text.ElideRight
                  textFormat: Text.PlainText
                }

                Text {
                  width: parent.width
                  text: root.deviceStateText(modelData.state)
                  color: modelData.state === "device"
                    ? Commons.Color.accent : Commons.Color.urgent
                  font.family: root.fontFamily
                  font.pixelSize: Style.font.caption
                  elide: Text.ElideRight
                  textFormat: Text.PlainText
                }
              }

              Column {
                id: deviceActions
                anchors.verticalCenter: parent.verticalCenter
                width: Math.max(deviceAction.implicitWidth, tcpipButton.implicitWidth)
                spacing: Style.space(2)

                Button {
                  id: deviceAction
                  width: parent.width
                  visible: modelData.state === "device"
                  text: modelData.serial.indexOf(":") >= 0
                    ? strings.t("disconnect") : strings.t("launch")
                  foreground: Commons.Color.accent
                  selected: true
                  bordered: true
                  onClicked: {
                    if (modelData.serial.indexOf(":") >= 0)
                      root.disconnectWireless(modelData.serial)
                    else
                      root.launchScrcpy(modelData.serial)
                  }
                }

                Button {
                  id: tcpipButton
                  width: parent.width
                  visible: modelData.state === "device" && modelData.serial.indexOf(":") < 0
                  text: strings.t("enableTcpip")
                  foreground: Commons.Color.accent
                  bordered: true
                  onClicked: root.runAdb(
                    ["-s", modelData.serial, "tcpip", "5555"],
                    "tcpipEnabled",
                    "tcpipFailed"
                  )
                }
              }
            }
          }
        }

        PanelSeparator { foreground: root.foreground }

        Text {
          text: strings.t("wirelessTitle")
          color: root.foreground
          font.family: root.fontFamily
          font.pixelSize: Style.font.body
          font.bold: true
          textFormat: Text.PlainText
        }

        Text {
          width: parent.width
          text: strings.t("wirelessHint")
          color: Qt.darker(root.foreground, 1.25)
          font.family: root.fontFamily
          font.pixelSize: Style.font.caption
          wrapMode: Text.WordWrap
          textFormat: Text.PlainText
        }

        TextField {
          id: endpointField
          width: parent.width
          placeholderText: strings.t("endpointPlaceholder")
          activeFocusOnPress: true
          selectByMouse: true
          inputMethodHints: Qt.ImhPreferNumbers
        }

        Row {
          width: parent.width
          spacing: Style.space(8)

          TextField {
            id: pairingCodeField
            width: parent.width - pairButton.implicitWidth - parent.spacing
            placeholderText: strings.t("pairCodePlaceholder")
            activeFocusOnPress: true
            selectByMouse: true
            inputMethodHints: Qt.ImhDigitsOnly
            maximumLength: 6
          }

          Button {
            id: pairButton
            text: strings.t("pair")
            foreground: Commons.Color.accent
            selected: true
            bordered: true
            onClicked: root.pairWireless()
          }
        }

        Button {
          width: parent.width
          text: strings.t("connect")
          foreground: Commons.Color.accent
          selected: true
          bordered: true
          onClicked: root.connectWireless()
        }
      }

      Column {
        id: settingsPage
        width: parent.width
        spacing: Style.space(10)
        visible: root.settingsOpen

        Row {
          width: parent.width
          spacing: Style.space(8)

          Button {
            text: strings.t("back")
            foreground: Commons.Color.accent
            bordered: true
            onClicked: root.settingsOpen = false
          }

          Text {
            anchors.verticalCenter: parent.verticalCenter
            text: strings.t("settingsTitle")
            color: root.foreground
            font.family: root.fontFamily
            font.pixelSize: Style.font.subtitle
            font.bold: true
            textFormat: Text.PlainText
          }
        }

        Text {
          width: parent.width
          text: strings.t("settingsHint")
          color: Qt.darker(root.foreground, 1.25)
          font.family: root.fontFamily
          font.pixelSize: Style.font.caption
          wrapMode: Text.WordWrap
          textFormat: Text.PlainText
        }

        Row {
          width: parent.width
          spacing: Style.space(8)

          Button {
            width: parent.width - detectButton.implicitWidth - parent.spacing
            text: root.selectedDeviceSerial || strings.t("noDeviceSelected")
            foreground: Commons.Color.accent
            bordered: true
            onClicked: root.cycleDevice()
          }

          Button {
            id: detectButton
            text: strings.t("detect")
            foreground: Commons.Color.accent
            selected: true
            bordered: true
            enabled: root.selectedDeviceSerial !== ""
            onClicked: root.detectScreen()
          }
        }

        Text {
          visible: root.detectedSerial === root.selectedDeviceSerial && root.detectedWidth > 0
          width: parent.width
          text: strings.t("screenDetected")
            .arg(strings.t(root.detectedFormFactor === "tablet" ? "tablet" : "phone"))
            .arg(root.detectedWidth)
            .arg(root.detectedHeight)
            .arg(root.detectedSmallestWidthDp)
          color: root.foreground
          font.family: root.fontFamily
          font.pixelSize: Style.font.caption
          wrapMode: Text.WordWrap
          textFormat: Text.PlainText
        }

        Text {
          visible: root.screenInfoKey !== ""
          width: parent.width
          text: strings.t(root.screenInfoKey)
            + (root.screenInfoDetail === "" ? "" : ": " + root.screenInfoDetail)
          color: root.screenInfoKey === "detectFailed"
            ? Commons.Color.urgent : Qt.darker(root.foreground, 1.2)
          font.family: root.fontFamily
          font.pixelSize: Style.font.caption
          wrapMode: Text.WordWrap
          textFormat: Text.PlainText
        }

        Button {
          visible: root.detectedSerial === root.selectedDeviceSerial && root.detectedWidth > 0
          width: parent.width
          text: strings.t("useRecommended")
            .arg(root.recommendedMaxSize === "0"
              ? strings.t("original") : root.recommendedMaxSize + "p")
          foreground: Commons.Color.accent
          selected: true
          bordered: true
          onClicked: root.applyScreenRecommendation()
        }

        Row {
          width: parent.width
          spacing: Style.space(8)

          Text {
            width: parent.width - resolutionButton.implicitWidth - parent.spacing
            anchors.verticalCenter: parent.verticalCenter
            text: strings.t("resolution")
            color: root.foreground
            font.family: root.fontFamily
            font.pixelSize: Style.font.body
            textFormat: Text.PlainText
          }

          Button {
            id: resolutionButton
            text: root.maxSize === "0" ? strings.t("original") : root.maxSize + "p"
            foreground: Commons.Color.accent
            selected: true
            bordered: true
            onClicked: root.cycleSetting("maxSize", ["0", "720", "1080", "1440"], root.maxSize)
          }
        }

        Row {
          width: parent.width
          spacing: Style.space(8)

          Text {
            width: parent.width - bitrateButton.implicitWidth - parent.spacing
            anchors.verticalCenter: parent.verticalCenter
            text: strings.t("bitrate")
            color: root.foreground
            font.family: root.fontFamily
            font.pixelSize: Style.font.body
            textFormat: Text.PlainText
          }

          Button {
            id: bitrateButton
            text: root.videoBitRate
            foreground: Commons.Color.accent
            selected: true
            bordered: true
            onClicked: root.cycleSetting("videoBitRate", ["4M", "8M", "16M", "32M"], root.videoBitRate)
          }
        }

        Row {
          width: parent.width
          spacing: Style.space(8)

          Text {
            width: parent.width - fpsButton.implicitWidth - parent.spacing
            anchors.verticalCenter: parent.verticalCenter
            text: strings.t("frameRate")
            color: root.foreground
            font.family: root.fontFamily
            font.pixelSize: Style.font.body
            textFormat: Text.PlainText
          }

          Button {
            id: fpsButton
            text: root.maxFps === "0" ? strings.t("automatic") : root.maxFps
            foreground: Commons.Color.accent
            selected: true
            bordered: true
            onClicked: root.cycleSetting("maxFps", ["0", "30", "60", "90", "120"], root.maxFps)
          }
        }

        Button {
          width: parent.width
          text: strings.t("fullscreen") + ": " + strings.t(root.fullscreen ? "on" : "off")
          foreground: root.fullscreen ? Commons.Color.accent : root.foreground
          selected: root.fullscreen
          bordered: true
          onClicked: root.saveSetting("fullscreen", !root.fullscreen)
        }

        Button {
          width: parent.width
          text: strings.t("stayAwake") + ": " + strings.t(root.stayAwake ? "on" : "off")
          foreground: root.stayAwake ? Commons.Color.accent : root.foreground
          selected: root.stayAwake
          bordered: true
          onClicked: root.saveSetting("stayAwake", !root.stayAwake)
        }

        Button {
          width: parent.width
          text: strings.t("audio") + ": " + strings.t(root.audioEnabled ? "on" : "off")
          foreground: root.audioEnabled ? Commons.Color.accent : root.foreground
          selected: root.audioEnabled
          bordered: true
          onClicked: root.saveSetting("audioEnabled", !root.audioEnabled)
        }
      }
    }
  }

  Process {
    id: deviceProbe
    command: ["adb", "devices", "-l"]
    stdout: StdioCollector { id: deviceOutput; waitForEnd: true }
    stderr: StdioCollector { id: deviceErrors; waitForEnd: true }
    onExited: function(exitCode) {
      root.devicesLoaded = true
      if (exitCode !== 0 || deviceOutput.text.length > 16000) {
        root.devices = []
        root.statusKey = "deviceError"
        root.statusDetail = deviceErrors.text.trim().slice(0, 160)
        return
      }

      var lines = deviceOutput.text.split("\n")
      var found = []
      for (var i = 1; i < lines.length && found.length < 20; i++) {
        var fields = lines[i].trim().split(/\s+/)
        if (fields.length < 2 || !/^[A-Za-z0-9._:-]{1,128}$/.test(fields[0])) continue
        found.push({ serial: fields[0], state: fields[1] })
      }
      root.devices = found
      root.statusKey = ""
      root.statusDetail = ""
      var selectedAvailable = found.some(function(device) {
        return device.serial === root.selectedDeviceSerial && device.state === "device"
      })
      if (!selectedAvailable) root.selectedDeviceSerial = ""
      if (root.selectedDeviceSerial === "") {
        for (var j = 0; j < found.length; j++) {
          if (found[j].state === "device") {
            root.selectedDeviceSerial = found[j].serial
            break
          }
        }
      }
      if (root.settingsOpen && root.selectedDeviceSerial !== "") root.detectScreen()
    }
  }

  Process {
    id: screenSizeProbe
    command: ["adb"]
    stdout: StdioCollector { id: screenSizeOutput; waitForEnd: true }
    stderr: StdioCollector { id: screenSizeErrors; waitForEnd: true }
    onExited: function(exitCode) {
      if (root.probingSerial !== root.selectedDeviceSerial) {
        root.detectScreen()
        return
      }
      if (exitCode !== 0) {
        root.failScreenDetection(screenSizeErrors.text)
        return
      }
      var size = root.parseScreenSize(screenSizeOutput.text)
      if (!size) {
        root.failScreenDetection("")
        return
      }
      root.detectedWidth = size.width
      root.detectedHeight = size.height
      screenDensityProbe.command = ["adb", "-s", root.probingSerial, "shell", "wm", "density"]
      screenDensityProbe.running = true
    }
  }

  Process {
    id: screenDensityProbe
    command: ["adb"]
    stdout: StdioCollector { id: screenDensityOutput; waitForEnd: true }
    stderr: StdioCollector { id: screenDensityErrors; waitForEnd: true }
    onExited: function(exitCode) {
      if (root.probingSerial !== root.selectedDeviceSerial) {
        root.detectScreen()
        return
      }
      if (exitCode !== 0) {
        root.failScreenDetection(screenDensityErrors.text)
        return
      }
      var density = root.parseScreenDensity(screenDensityOutput.text)
      if (density === 0) {
        root.failScreenDetection("")
        return
      }

      var smallestDp = Math.round(Math.min(root.detectedWidth, root.detectedHeight) * 160 / density)
      var tablet = smallestDp >= 600
      var targetSize = tablet ? 1440 : 1080
      var deviceLongEdge = Math.max(root.detectedWidth, root.detectedHeight)
      var recommendation = "0"
      var choices = [720, 1080, 1440]
      for (var i = 0; i < choices.length; i++) {
        if (choices[i] <= targetSize && choices[i] <= deviceLongEdge)
          recommendation = String(choices[i])
      }

      root.detectedSerial = root.probingSerial
      root.detectedSmallestWidthDp = smallestDp
      root.detectedFormFactor = tablet ? "tablet" : "phone"
      root.recommendedMaxSize = recommendation
      root.screenInfoKey = ""
      root.screenInfoDetail = ""
    }
  }

  Process {
    id: adbAction
    command: ["adb"]
    stdout: StdioCollector { id: actionOutput; waitForEnd: true }
    stderr: StdioCollector { id: actionErrors; waitForEnd: true }
    onExited: function(exitCode) {
      root.statusKey = exitCode === 0 ? root.pendingSuccessKey : root.pendingFailureKey
      root.statusDetail = exitCode === 0 ? "" : actionErrors.text.trim().slice(0, 160)
      deviceRefreshTimer.restart()
    }
  }

  Process {
    id: scrcpyProcess
    command: ["scrcpy"]
    stderr: StdioCollector { id: scrcpyErrors; waitForEnd: true }
    onExited: function(exitCode) {
      if (exitCode === 0) {
        root.statusKey = ""
        root.statusDetail = ""
      } else {
        root.statusKey = "scrcpyFailed"
        root.statusDetail = scrcpyErrors.text.trim().slice(0, 160)
      }
    }
  }

  Timer {
    id: deviceRefreshTimer
    interval: 900
    repeat: false
    onTriggered: root.refreshDevices()
  }
}
