import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Services.UPower
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// Hardware controls for Lenovo Legion / LOQ laptops, using the kernel's
// lenovo-wmi-gamezone, lenovo-wmi-other and ideapad_laptop drivers:
// performance mode (Fn+Q), custom-mode power and thermal limits, battery
// charge type, Fn Lock, USB charging while off, and a lower refresh rate
// on battery. Every hardware write goes through legion-control-helper, a
// root helper that checks the value against the firmware's own limits.
Panel {
  id: root
  moduleName: "ivancorrea.legion-control"
  ipcTarget: "ivancorrea.legion-control"

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  readonly property string helperPath: "/usr/local/bin/legion-control-helper"

  // Discovered once by discover.sh
  property string profileDir: ""
  property string attrsDir: ""
  property string ideapadDir: ""
  property string batteryDir: ""
  property bool helperInstalled: false
  property bool helperOutdated: false
  property bool discovered: false

  // State read from sysfs
  property string profile: ""
  property var profileChoices: []
  property var attrs: ({})
  property int fnLock: -1
  property int usbCharging: -1
  property string chargeType: ""
  property var chargeTypes: []

  property string lastError: ""
  readonly property bool supported: profileDir !== ""
  readonly property bool canWrite: helperInstalled && !actionProc.running
  readonly property bool lowRefreshOnBattery: setting("lowRefreshOnBattery", false) === true

  // Fn+Q modes, in the order the firmware lists them, mapped to Omarchy's
  // power profiles where one exists so its AC/battery memory stays in sync.
  readonly property var modes: [
    { id: "low-power", ppd: "power-saver", key: "modeQuiet", glyph: "\uf06c" },
    { id: "balanced", ppd: "balanced", key: "modeBalanced", glyph: "\uf24e" },
    { id: "performance", ppd: "performance", key: "modePerformance", glyph: "\uf0e7" },
    { id: "max-power", ppd: "", key: "modeMax", glyph: "\uf06d" },
    { id: "custom", ppd: "", key: "modeCustom", glyph: "\uf1de" }
  ]
  readonly property var availableModes: modes.filter(function(m) { return profileChoices.indexOf(m.id) >= 0 })

  readonly property var tunables: [
    { name: "ppt_pl1_spl", key: "cpuSustained", unit: "W" },
    { name: "ppt_pl2_sppt", key: "cpuBoost", unit: "W" },
    { name: "cpu_temp", key: "cpuTempLimit", unit: "°C" },
    { name: "gpu_nv_ctgp", key: "gpuPower", unit: "W" },
    { name: "gpu_nv_ac_offset", key: "gpuBoost", unit: "W" },
    { name: "gpu_temp", key: "gpuTempLimit", unit: "°C" }
  ]

  function modeColor(id) {
    switch (id) {
      case "low-power": return "#4f9dff"
      case "performance": return "#ff5c5c"
      case "max-power": return "#ff2e4d"
      case "custom": return "#b67cff"
    }
    return root.bar ? root.bar.foreground : Commons.Color.foreground
  }

  function modeLabel(id) {
    for (var i = 0; i < modes.length; i++) if (modes[i].id === id) return strings.t(modes[i].key)
    return id
  }

  function parseDiscovery(raw) {
    var lines = String(raw).split("\n")
    for (var i = 0; i < lines.length; i++) {
      var m = lines[i].match(/^([a-z_]+)=(\/sys\/[A-Za-z0-9_.:\/-]+|yes|outdated)$/)
      if (!m) continue
      if (m[1] === "profile_dir") profileDir = m[2]
      else if (m[1] === "attrs_dir") attrsDir = m[2]
      else if (m[1] === "ideapad_dir") ideapadDir = m[2]
      else if (m[1] === "battery_dir") batteryDir = m[2]
      else if (m[1] === "helper") { helperInstalled = m[2] === "yes"; helperOutdated = m[2] === "outdated" }
    }
    discovered = true
    refresh()
    applyRefreshRate()
  }

  function parseAttrs(raw) {
    var next = {}
    var lines = String(raw).split("\n")
    for (var i = 0; i < lines.length; i++) {
      var m = lines[i].match(/^([a-z0-9_]+) (\d+) (\d+) (\d+)$/)
      if (m) next[m[1]] = { value: +m[2], min: +m[3], max: +m[4] }
    }
    attrs = next
  }

  function refresh() {
    if (!supported) return
    profileFile.reload()
    choicesFile.reload()
    if (ideapadDir !== "") { fnLockFile.reload(); usbFile.reload() }
    if (batteryDir !== "") chargeFile.reload()
    if (attrsDir !== "" && !attrsProc.running) attrsProc.running = true
  }

  function runHelper(args) {
    if (!canWrite) return
    lastError = ""
    actionProc.command = ["/usr/bin/pkexec", helperPath].concat(args)
    actionProc.running = true
  }

  function setMode(mode) {
    if (!canWrite || mode.id === profile) return
    lastError = ""
    // Standard modes also go through Omarchy so it remembers them per power source.
    var script = mode.ppd !== ""
      ? "/usr/bin/omarchy-powerprofiles-set autodetect \"$1\" >/dev/null 2>&1; exec /usr/bin/pkexec \"$2\" profile \"$3\""
      : "exec /usr/bin/pkexec \"$2\" profile \"$3\""
    actionProc.command = ["/usr/bin/bash", "-c", script, "legion-control", mode.ppd, helperPath, mode.id]
    actionProc.running = true
  }

  function setAttr(name, value) {
    var a = attrs[name]
    if (!a || Math.round(value) === a.value) return
    runHelper(["attr", name, String(Math.round(value))])
  }

  function setLowRefreshOnBattery(enabled) {
    root.settings = Object.assign({}, root.settings, { lowRefreshOnBattery: enabled })
    if (root.bar && root.bar.shell) root.bar.shell.updateEntryInline(root.moduleName, root.settings)
    Qt.callLater(applyRefreshRate)
  }

  function applyRefreshRate() {
    if (!discovered || !supported) return
    var want = lowRefreshOnBattery && UPower.onBattery ? "low" : "high"
    // Only touch the panel when the option is on, or to restore it after turning it off.
    if (!lowRefreshOnBattery && !rateLowered) return
    rateLowered = want === "low"
    rateProc.command = ["/usr/bin/bash", Qt.resolvedUrl("refresh-rate.sh").toString().replace("file://", ""), want]
    if (!rateProc.running) rateProc.running = true
  }
  property bool rateLowered: false

  function num(v) { return Commons.I18n.formatNumber(v, 0) }

  onOpenedChanged: if (opened) refresh()
  onLowRefreshOnBatteryChanged: applyRefreshRate()

  Connections {
    target: UPower
    function onOnBatteryChanged() {
      root.applyRefreshRate()
      refreshAfterPowerChange.restart()
    }
  }

  // Omarchy re-applies its saved power profile when the power source changes.
  Timer { id: refreshAfterPowerChange; interval: 1500; onTriggered: root.refresh() }

  // A monitor change (hotplug, config reload, resume) can reset the panel's mode.
  Connections {
    target: Quickshell
    function onScreensChanged() { rateDebounce.restart() }
  }
  Timer { id: rateDebounce; interval: 2000; onTriggered: { root.rateLowered = root.rateLowered || root.lowRefreshOnBattery; root.applyRefreshRate() } }

  Timer { interval: 2000; running: root.opened; repeat: true; onTriggered: root.refresh() }

  // The bar icon follows Fn+Q changes made on the keyboard.
  Timer { interval: 5000; running: root.supported && !root.opened; repeat: true; onTriggered: profileFile.reload() }

  Process {
    id: discoverProc
    running: true
    command: ["/usr/bin/bash", Qt.resolvedUrl("discover.sh").toString().replace("file://", "")]
    stdout: StdioCollector { waitForEnd: true; onStreamFinished: root.parseDiscovery(text) }
  }

  Process {
    id: attrsProc
    command: ["/usr/bin/bash", "-c", "cd \"$1\" && for a in */; do a=${a%/}; [[ -r $a/current_value ]] && echo \"$a $(<$a/current_value) $(<$a/min_value) $(<$a/max_value)\"; done", "attrs", root.attrsDir]
    stdout: StdioCollector { waitForEnd: true; onStreamFinished: root.parseAttrs(text) }
  }

  Process {
    id: actionProc
    stderr: StdioCollector { id: actionErr; waitForEnd: true }
    onExited: function(code) {
      if (code === 126 || code === 127) root.lastError = strings.t("errorDenied")
      else if (code !== 0) root.lastError = String(actionErr.text || "").trim().slice(0, 200) || strings.t("errorFailed")
      root.refresh()
    }
  }

  Process { id: rateProc }

  FileView { id: profileFile; path: root.profileDir !== "" ? root.profileDir + "/profile" : ""; printErrors: false; onLoaded: root.profile = text().trim() }
  FileView { id: choicesFile; path: root.profileDir !== "" ? root.profileDir + "/choices" : ""; printErrors: false; onLoaded: root.profileChoices = text().trim().split(/\s+/) }
  FileView { id: fnLockFile; path: root.ideapadDir !== "" ? root.ideapadDir + "/fn_lock" : ""; printErrors: false; onLoaded: root.fnLock = parseInt(text(), 10) }
  FileView { id: usbFile; path: root.ideapadDir !== "" ? root.ideapadDir + "/usb_charging" : ""; printErrors: false; onLoaded: root.usbCharging = parseInt(text(), 10) }
  FileView {
    id: chargeFile
    path: root.batteryDir !== "" ? root.batteryDir + "/charge_types" : ""
    printErrors: false
    onLoaded: {
      var words = text().trim().split(/\s+/)
      var list = [], current = ""
      for (var i = 0; i < words.length; i++) {
        var m = words[i].match(/^\[(.+)\]$/)
        if (m) { current = m[1]; list.push(m[1]) } else if (words[i] !== "") list.push(words[i])
      }
      root.chargeTypes = list
      root.chargeType = current
    }
  }

  visible: supported
  implicitWidth: supported ? button.implicitWidth : 0
  implicitHeight: supported ? button.implicitHeight : 0

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    tooltipText: ""
    iconComponent: Component {
      Item {
        LegionMark {
          x: (parent.width - width) / 2
          y: (parent.height - height) / 2
          iconSize: button.iconSize * 0.9
          color: root.modeColor(root.profile)
        }
      }
    }
    onPressed: function(b) { root.toggle() }
  }

  KeyboardPanel {
    id: panel
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.opened && root.supported
    focusTarget: panel.loadedContent
    contentWidth: panel.fittedContentWidth(Style.space(420))
    contentHeight: panel.fittedContentHeight(panel.loadedContentHeight)

    content: PanelKeyCatcher {
      anchors.fill: parent
      implicitHeight: column.implicitHeight
      onCloseRequested: root.close()
      onTabRequested: function(direction) { root.switchPanel(direction) }

      Column {
        id: column
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        spacing: Style.space(14)

        // ---------- Hero ----------
        Item {
          width: parent.width
          implicitHeight: Math.max(heroMark.height, heroLabels.implicitHeight)

          LegionMark {
            id: heroMark
            iconSize: Style.font.display
            color: root.modeColor(root.profile)
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
            Behavior on color { ColorAnimation { duration: Style.duration(200) } }
          }

          Column {
            id: heroLabels
            anchors.left: heroMark.right
            anchors.leftMargin: Style.space(14)
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: Style.space(2)

            Text {
              textFormat: Text.PlainText
              text: strings.t("title")
              color: root.bar.foreground
              font.family: root.bar.fontFamily
              font.pixelSize: Style.font.title
              font.bold: true
              elide: Text.ElideRight
              width: parent.width
            }
            Text {
              textFormat: Text.PlainText
              text: root.modeLabel(root.profile).toUpperCase()
              color: root.modeColor(root.profile)
              font.family: root.bar.fontFamily
              font.pixelSize: Style.font.caption
              font.bold: true
              font.letterSpacing: 1.2
              elide: Text.ElideRight
              width: parent.width
            }
          }
        }

        // ---------- Setup notice ----------
        Text {
          visible: root.discovered && !root.helperInstalled
          width: parent.width
          wrapMode: Text.Wrap
          textFormat: Text.PlainText
          text: root.helperOutdated ? strings.t("helperOutdated") : strings.t("helperMissing")
          color: root.bar.urgent
          font.family: root.bar.fontFamily
          font.pixelSize: Style.font.bodySmall
        }

        Text {
          visible: root.lastError !== ""
          width: parent.width
          wrapMode: Text.Wrap
          textFormat: Text.PlainText
          text: root.lastError
          color: root.bar.urgent
          font.family: root.bar.fontFamily
          font.pixelSize: Style.font.bodySmall
        }

        // ---------- Performance mode ----------
        PanelSeparator { foreground: root.bar.foreground }
        Column {
          width: parent.width
          spacing: Style.space(10)

          PanelSectionHeader { text: strings.t("performanceMode"); foreground: root.bar.foreground; fontFamily: root.bar.fontFamily }

          Flow {
            id: modeFlow
            width: parent.width
            spacing: Style.space(6)
            // Two buttons on the first row, the rest share the second.
            readonly property int firstRow: Math.min(2, root.availableModes.length)
            readonly property int secondRow: Math.max(1, root.availableModes.length - firstRow)
            function cellWidth(index) {
              var n = index < firstRow ? firstRow : secondRow
              return Math.floor((width - spacing * (n - 1)) / n)
            }

            Repeater {
              model: root.availableModes
              Button {
                required property var modelData
                required property int index
                width: modeFlow.cellWidth(index)
                iconText: modelData.glyph
                iconSize: Style.font.title
                text: strings.t(modelData.key)
                fontSize: Style.font.bodySmall
                foreground: root.bar.foreground
                fontFamily: root.bar.fontFamily
                horizontalPadding: Style.spacing.controlPaddingX
                verticalPadding: Style.spacing.controlPaddingY + Style.space(2)
                bordered: true
                active: root.profile === modelData.id
                enabled: root.canWrite
                opacity: root.helperInstalled ? 1 : 0.5
                onClicked: root.setMode(modelData)
              }
            }
          }
        }

        // ---------- Custom mode limits ----------
        Column {
          visible: root.profile === "custom" && root.attrsDir !== ""
          width: parent.width
          spacing: Style.space(10)

          PanelSectionHeader { text: strings.t("customLimits"); foreground: root.bar.foreground; fontFamily: root.bar.fontFamily }

          Text {
            width: parent.width
            wrapMode: Text.Wrap
            textFormat: Text.PlainText
            text: strings.t("customHint")
            color: root.bar.foreground
            opacity: 0.6
            font.family: root.bar.fontFamily
            font.pixelSize: Style.font.bodySmall
          }

          Repeater {
            model: root.tunables
            Column {
              required property var modelData
              readonly property var attr: root.attrs[modelData.name]
              visible: attr !== undefined
              width: parent.width
              spacing: Style.space(4)

              Row {
                width: parent.width
                Text {
                  id: tLabel
                  textFormat: Text.PlainText
                  text: strings.t(modelData.key)
                  color: root.bar.foreground
                  opacity: 0.6
                  font.family: root.bar.fontFamily
                  font.pixelSize: Style.font.bodySmall
                }
                Item { width: Math.max(0, parent.width - tLabel.implicitWidth - tValue.implicitWidth); height: 1 }
                Text {
                  id: tValue
                  textFormat: Text.PlainText
                  text: parent.parent.attr ? root.num(Math.round(slider.liveValue)) + " " + modelData.unit : "—"
                  color: root.bar.foreground
                  font.family: root.bar.fontFamily
                  font.pixelSize: Style.font.bodySmall
                }
              }

              PanelSlider {
                id: slider
                width: parent.width
                bar: root.bar
                enabled: root.canWrite
                minimum: parent.attr ? parent.attr.min : 0
                maximum: parent.attr ? parent.attr.max : 1
                value: parent.attr ? parent.attr.value : 0
                step: 1
                integer: true
                onReleased: function(v) { root.setAttr(modelData.name, v) }
              }
            }
          }
        }

        // ---------- Battery ----------
        PanelSeparator { visible: root.chargeTypes.length > 0; foreground: root.bar.foreground }
        Column {
          visible: root.chargeTypes.length > 0
          width: parent.width
          spacing: Style.space(10)

          PanelSectionHeader { text: strings.t("batteryCharging"); foreground: root.bar.foreground; fontFamily: root.bar.fontFamily }

          Row {
            id: chargeRow
            width: parent.width
            spacing: Style.space(6)
            readonly property real cellWidth: root.chargeTypes.length > 0 ? (width - spacing * (root.chargeTypes.length - 1)) / root.chargeTypes.length : 0

            Repeater {
              model: root.chargeTypes
              Button {
                required property string modelData
                width: chargeRow.cellWidth
                text: strings.t("charge_" + modelData)
                fontSize: Style.font.bodySmall
                foreground: root.bar.foreground
                fontFamily: root.bar.fontFamily
                horizontalPadding: Style.spacing.controlPaddingX
                verticalPadding: Style.spacing.controlPaddingY + Style.space(2)
                bordered: true
                active: root.chargeType === modelData
                enabled: root.canWrite
                opacity: root.helperInstalled ? 1 : 0.5
                onClicked: if (root.chargeType !== modelData) root.runHelper(["chargetype", modelData])
              }
            }
          }

          Text {
            width: parent.width
            wrapMode: Text.Wrap
            textFormat: Text.PlainText
            text: strings.t("chargeHint_" + root.chargeType)
            visible: text !== "" && text !== "chargeHint_" + root.chargeType
            color: root.bar.foreground
            opacity: 0.6
            font.family: root.bar.fontFamily
            font.pixelSize: Style.font.bodySmall
          }
        }

        // ---------- Toggles ----------
        PanelSeparator { foreground: root.bar.foreground }
        Column {
          width: parent.width
          spacing: Style.space(10)

          PanelSectionHeader { text: strings.t("system"); foreground: root.bar.foreground; fontFamily: root.bar.fontFamily }

          ToggleRow {
            visible: root.fnLock >= 0
            label: strings.t("fnLock")
            checked: root.fnLock === 1
            interactive: root.canWrite
            onToggled: root.runHelper(["fnlock", root.fnLock === 1 ? "0" : "1"])
          }
          ToggleRow {
            visible: root.usbCharging >= 0
            label: strings.t("usbCharging")
            checked: root.usbCharging === 1
            interactive: root.canWrite
            onToggled: root.runHelper(["usbcharging", root.usbCharging === 1 ? "0" : "1"])
          }
          ToggleRow {
            label: strings.t("lowRefresh")
            checked: root.lowRefreshOnBattery
            interactive: true
            onToggled: root.setLowRefreshOnBattery(!root.lowRefreshOnBattery)
          }
        }
      }
    }
  }

  component ToggleRow: Item {
    property string label: ""
    property bool checked: false
    property bool interactive: true
    signal toggled()

    width: parent ? parent.width : 0
    implicitHeight: Math.max(rowLabel.implicitHeight, toggle.implicitHeight)

    Text {
      id: rowLabel
      anchors.left: parent.left
      anchors.right: toggle.left
      anchors.rightMargin: Style.space(10)
      anchors.verticalCenter: parent.verticalCenter
      wrapMode: Text.Wrap
      textFormat: Text.PlainText
      text: parent.label
      color: root.bar.foreground
      font.family: root.bar.fontFamily
      font.pixelSize: Style.font.bodySmall
    }

    ToggleSwitch {
      id: toggle
      anchors.right: parent.right
      anchors.verticalCenter: parent.verticalCenter
      checked: parent.checked
      interactive: parent.interactive
      foreground: root.bar.foreground
      onToggled: parent.toggled()
    }
  }
}
