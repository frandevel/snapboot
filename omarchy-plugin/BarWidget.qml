import QtQuick
import qs.Commons
import qs.Ui

// Snapboot bar icon: a click opens the Snapboot menu (no terminal).
// "@SNAPBOOT@" is replaced by the full path of snapboot when "snapboot install --bar" copies this file.
BarWidget {
  id: root
  moduleName: "snapboot.menu"
  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: "\u{f056e}"
    slotSize: Style.bar.statusSlot
    tooltipText: "Snapboot"

    onPressed: function(b) {
      root.bar.run(Util.shellQuote("@SNAPBOOT@") + " menu --gui")
    }
  }
}
