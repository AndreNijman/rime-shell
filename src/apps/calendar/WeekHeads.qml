import QtQuick
import "../kit"
import "../../"
import "../../mobile"
import "calendar.js" as Cal

// Mon to Sun, over the dates.
Row {
    id: root
    property int lit: -1                // the weekday in ink
    height: Phone.theme.px(30)
    Repeater {
        model: Cal.DAYS
        Line {
            required property string modelData
            required property int index
            width: root.width / 7; horizontalAlignment: Text.AlignHCenter
            text: modelData; size: PhoneLook.text.label; weight: 500; color: index === root.lit ? PhoneLook.pageInk : PhoneLook.pageSecond
        }
    }
}
