import QtQuick

Item {
    id: cell
    required property int level
    required property bool charging
    required property bool plugged
    required property color ink
    required property var cfg
    required property var widget
    readonly property real ratio: Math.max(0,Math.min(1,level/100))
    readonly property bool filled: widget.format==="bar"
    readonly property bool ring: widget.format==="ring"
    readonly property color tone: charging?"#94e6bb":level>=0&&level<=15?"#ffafa7":ink
    component Content: Item {
        required property color tint
        width:cell.width;height:cell.height
        Row {
            anchors.verticalCenter:parent.verticalCenter
            x:cell.widget.align==="left"?7:cell.widget.align==="right"?parent.width-width-7:(parent.width-width)/2
            spacing:7
            Item {
                visible:cell.widget.format!=="number"
                width:cell.cfg.iconSize;height:width
                anchors.verticalCenter:parent.verticalCenter
                Rectangle {
                    visible:!cell.ring&&cell.widget.icon==="battery_full"
                    anchors.centerIn:parent;width:parent.width*.59;height:parent.height*.84
                    radius:3;border.width:2;border.color:tint;color:"transparent"
                    Rectangle{x:parent.width*.28;y:-3;width:parent.width*.44;height:3;radius:1;color:tint}
                    Rectangle {
                        x:3;width:parent.width-6;radius:1;color:tint
                        height:(parent.height-6)*cell.ratio;y:parent.height-height-3
                    }
                }
                Canvas {
                    anchors.fill:parent;visible:cell.ring
                    property real fraction:cell.ratio
                    property color pen:tint
                    onFractionChanged:requestPaint()
                    onPenChanged:requestPaint()
                    onPaint:{
                        const g=getContext("2d");g.reset();g.lineWidth=3;g.strokeStyle=pen
                        g.beginPath();g.arc(width/2,height/2,width/2-2,-Math.PI/2,2*Math.PI*fraction-Math.PI/2);g.stroke()
                    }
                }
                Text {
                    anchors.centerIn:parent
                    font.family:"Material Symbols Rounded";font.pixelSize:parent.width
                    text:cell.widget.icon==="battery_full"||cell.ring?"":cell.widget.icon
                    color:tint
                }
            }
            Text {
                visible:cell.charging||cell.plugged
                anchors.verticalCenter:parent.verticalCenter
                font.family:"Material Symbols Rounded";font.pixelSize:21;color:tint
                text:cell.charging?"bolt":"power"
            }
            Text {
                text:cell.widget.label||(cell.level<0?"—":cell.level+"%")
                color:tint;font.family:"Rubik";font.pixelSize:cell.cfg.fontSize;fontSizeMode:Text.HorizontalFit;minimumPixelSize:15
                width:Math.max(0,Math.min(implicitWidth,cell.width-cell.cfg.iconSize-(cell.charging||cell.plugged?38:16)))
                elide:Text.ElideRight;anchors.verticalCenter:parent.verticalCenter
            }
        }
    }
    Content {tint:cell.tone}
    Item {
        visible:cell.filled;clip:true;width:cell.width*cell.ratio;height:cell.height
        Rectangle{width:cell.width;height:cell.height;radius:cell.cfg.radius;color:Qt.alpha(cell.tone,.36)}
        Content {tint:"#ffffff"}
    }
}
