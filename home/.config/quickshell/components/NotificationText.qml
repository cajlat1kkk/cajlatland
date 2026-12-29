import QtQuick

import "../theme"

// Keep emphasis and line breaks, using the design system's primary text token.
Text {
    property string bodyMarkup: ""
    color: Theme.text
    linkColor: Theme.accent
    textFormat: Text.PlainText
    text: bodyMarkup.replace(/<\/?(?:font|span)\b[^>]*>/gi, "")
}
