import QtQuick
import qs.Commons as Commons
import qs.Ui as Ui

// Shared by the catalog and local builds. See tools/bar-dist.py in Snapboot.
Ui.BarWidget {
  id: root
  // Catalog integration
  moduleName: "io.github.frandevel.snapboot-bar"

  // Existing local installs already provide the button, even before 0.3.0.
  readonly property bool suppressed: {
    const layout = bar && bar.layoutConfig
    if (!layout) return false
    return Object.keys(layout).some(section => Array.isArray(layout[section]) &&
      layout[section].some(entry => entry === "snapboot.menu" || (entry && entry.id === "snapboot.menu")))
  }

  // Resolve from the loaded widget, independent of PATH and the working directory.
  readonly property string executable: decodeURIComponent(Qt.resolvedUrl("bin/snapboot").toString().replace(/^file:\/\//, ""))
  readonly property string menuCommand: Commons.Util.shellQuote(executable) + " menu --gui"

  // Shared button
  implicitWidth: suppressed ? 0 : button.implicitWidth
  implicitHeight: suppressed ? 0 : button.implicitHeight
  Ui.BarIconButton {
    visible: !root.suppressed
    id: button
    anchors.fill: parent
    bar: root.bar
    text: "\u{f056e}"
    slotSize: Commons.Style.bar.statusSlot
    tooltipText: "Snapboot"

    onPressed: function(mouseButton) {
      if (!root.suppressed && root.bar && mouseButton === Qt.LeftButton)
        root.bar.run(root.menuCommand)
    }
  }
}
