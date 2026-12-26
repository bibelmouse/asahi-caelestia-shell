import QtQuick
import Caelestia.Touch 1.0

Item {
    id: ambient
    required property var cfg
    required property color accent
    required property var values
    required property string caption
    property int effect: cfg.ambient
    property real phase: 0
    signal dirty()
    function repaint(){
        if(!visible||!ink.visible)return
        ink.frame(effect,phase,accent,cfg.intensity,cfg.glow,cfg.gain,cfg.speed,values)
        dirty()
    }
    Timer {
        interval:Math.round(1000/ambient.cfg.fps)
        repeat:true
        running:ambient.visible&&[0,4].includes(ambient.effect)&&ambient.cfg.speed>0
        onTriggered:{
            ambient.phase+=ambient.cfg.speed*interval*.001
            ambient.repaint()
        }
    }
    onValuesChanged:if(visible&&[1,2].includes(effect)){
        phase+=cfg.speed/cfg.fps
        repaint()
    }
    onEffectChanged:Qt.callLater(repaint)
    onAccentChanged:Qt.callLater(repaint)
    onCfgChanged:Qt.callLater(repaint)
    onVisibleChanged:if(visible)Qt.callLater(repaint)
    Component.onCompleted:repaint()
    AmbientInk {
        id:ink
        anchors.fill:parent
        visible:[0,1,2,4].includes(ambient.effect)
    }
    Text {
        visible:[3,5].includes(ambient.effect)
        anchors.centerIn:parent
        font.family:"Rubik";font.pixelSize:30; font.letterSpacing:2
        text:ambient.caption
        color:ambient.accent
    }
}
