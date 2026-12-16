import QtQuick

// Keep emphasis and line breaks, but don't let a sender or wallpaper tint the text.
Text {
    property string bodyMarkup: ""
    color: "#ffffff"
    linkColor: "#ffffff"
    textFormat: Text.PlainText
    text: bodyMarkup.replace(/<\/?(?:font|span)\b[^>]*>/gi, "")
}
