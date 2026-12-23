import QtQuick

// choose one of a few options in place (Top | Bottom, 24 h | 12 h…): the chosen one is filled with the primary.
// options: [{ value: "top", label: "Arriba" }, …] · current: the chosen value · chosen(value) when another is clicked
Row {
    id: seg
    property var options: []
    property var current
    signal chosen(var value)
    spacing: Theme.gapSmall
    Repeater {
        model: seg.options
        Button {
            required property var modelData
            text: modelData.label
            active: modelData.value === seg.current
            onClicked: if (modelData.value !== seg.current) seg.chosen(modelData.value)
        }
    }
}
