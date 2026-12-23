import QtQuick
import QtQuick.Layouts

// section subtitle inside a panel: bold and in the theme color (no italics: small, it reads badly; no
// underline: it looks like a link)
Label { strong: true; color: Theme.c.primary; Layout.topMargin: Theme.gapSmall }
