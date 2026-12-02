import QtQuick

// The dev/test/debug pages' button: PillButton at front2's 2x text scale
// (DevScaffold._textScale), so a 48 px label with 48/32 padding instead of
// the 24 px label the product pages use.
PillButton {
    labelFont: theme.type.devLabel
    scale: 2
}
