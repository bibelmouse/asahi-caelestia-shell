import QtQuick
import "Model.js" as M
import "Locale.js" as L

Rectangle {
    id: bar
    width: 2008; height: 60
    color: cfg.black ? "#000000" : "#101015"
    clip: true
    required property var cfg
    required property var stateData
    required property color accent
    required property int profileIndex
    property int mode: cfg.mode
    property bool expanded: false
    property bool editing: false
    property bool fnHeld: false
    property bool fnToggle: false
    property int simulatedDesk:0
    readonly property int desk: simulatedDesk || stateData.desk || 1
    readonly property int firstDesk: 1+Math.floor((Math.max(1,desk)-1)/5)*5
    readonly property bool mediaAvailable: !!stateData.track
    readonly property bool externalPower: !!samples.ac
    property real shift: 0
    property string error: ""
    property var profile: cfg.profiles[profileIndex]
    property var selected: ({})
    property string fnPolicy: profile.fn==="inherit"?cfg.fn:profile.fn
    property bool functions: !editing && (fnPolicy==="always" || (fnHeld&&fnPolicy==="hold") || fnToggle)
    readonly property bool ru:cfg.language==="ru"||(cfg.language==="auto"&&typeof bridge!=="undefined"&&bridge.russian())
    property string overlayMode:""
    property bool region:false
    property string destination:"file"
    property var previewState:({})
    readonly property bool recording: !!value("recording")
    readonly property real keyboardLevel: value("keyboard")??-1
    function value(k){return previewState[k]??stateData[k]}
    function simulate(k,v){
        const next=Object.assign({},previewState)
        next[k]=v
        previewState=next
    }
    function iconFor(w){
        if(["waves","spectrum","desks"].includes(w.id))return ""
        if(w.id==="recordNow")return recording?"stop":"fiber_manual_record"
        if(w.icon!==M.icons[w.id])return w.icon
        switch(w.id){
        case "expand":return expanded?"unfold_less":w.icon
        case "capture":return recording?"stop_circle":w.icon
        case "play":return value("playing")?"pause":w.icon
        case "mute":return value("mute")?"volume_off":"volume_up"
        case "volume":return value("mute")?"volume_off":stateData.volume===0?"volume_mute":stateData.volume<.5?"volume_down":w.icon
        case "bluetooth":return value("bluetooth")?w.icon:"bluetooth_disabled"
        case "wifi":return value("wifi")?w.icon:"wifi_off"
        case "night":return value("night")?w.icon:"light_mode"
        case "autoLight":return value("autoLight")?w.icon:"brightness_manual"
        default:return w.icon
        }
    }
    readonly property bool timeline:overlayMode==="timeline"
    readonly property bool seekable:!!stateData.canSeek&&stateData.duration>0
    readonly property int mediaSerial:stateData.mediaSerial||0
    property real scrub:-1
    property int dragSlot:-1
    readonly property real playhead:scrub>=0?scrub:Math.max(0,Math.min(1,value("progress")||0))
    function stamp(seconds){
        const n=Math.max(0,Math.floor(seconds||0))
        const mm=Math.floor(n/60)%60
        return (n>=3600?Math.floor(n/3600)+":"+String(mm).padStart(2,"0"):mm)+":"+String(n%60).padStart(2,"0")
    }
    function mediaTouch(type,x,y){
        const slot=x<120?0:x<248?1:2
        if(type==="down"){
            dragSlot=slot
            layerTimer.stop()
        }
        if(dragSlot===-1)return
        if(dragSlot===2&&seekable)scrub=Math.max(0,Math.min(1,(x-410)/1420))
        if(type==="up"){
            const start=dragSlot
            dragSlot=-1
            layerTimer.restart()
            if(y>=0&&y<60){
                if(start===0&&slot===0)closeLayer()
                else if(start===1&&slot===1){
                    if(typeof physical==="undefined"||!physical)simulate("playing",!value("playing"))
                    action("play")
                }else if(start===2&&seekable&&scrub>=0){
                    if(typeof physical==="undefined"||!physical)simulate("progress",scrub)
                    action("seekTo:"+mediaSerial+":"+Math.round(scrub*100000))
                }
            }
            scrub=-1
        }
        dirty()
    }
    onMediaSerialChanged:{
        if(timeline)closeLayer()
        if(previewState.progress!==undefined)simulate("progress",undefined)
    }
    Item {
        visible:bar.timeline&&!bar.sleeping
        anchors.fill:parent
        Repeater{
            model:["close",bar.value("playing")?"pause":"play_arrow"]
            delegate:Rectangle{
                required property int index
                required property string modelData
                x:5+index*120;y:4;width:110;height:52;radius:bar.cfg.radius
                color:bar.dragSlot===index?bar.accent:Qt.alpha(bar.accent,.18)
                Text{anchors.centerIn:parent;font.family:"Material Symbols Rounded";font.pixelSize:30;color:bar.dragSlot===parent.index?"#101015":bar.accent;text:parent.modelData}
            }
        }
        Text{
            visible:!bar.seekable;anchors.centerIn:parent; font.family:"Rubik";font.pixelSize:24;color:bar.accent
            text:bar.ru?"Перемотка недоступна":"Seeking unavailable"
        }
        Item{
            visible:bar.seekable
            anchors.fill:parent
            Text{x:252;width:140;anchors.verticalCenter:parent.verticalCenter;horizontalAlignment:Text.AlignHCenter;color:bar.accent;font.pixelSize:25;font.family:"Rubik";text:bar.stamp(bar.stateData.duration*bar.playhead)}
            Rectangle{
                x:410;anchors.verticalCenter:parent.verticalCenter;width:1420;height:bar.scrub>=0?16:10;radius:8;color:Qt.alpha(bar.accent,.25)
                Rectangle{width:parent.width*bar.playhead;height:parent.height;radius:8;color:bar.accent}
                Rectangle{x:parent.width*bar.playhead-width/2;anchors.verticalCenter:parent.verticalCenter;width:bar.scrub>=0?13:9;height:bar.scrub>=0?46:34;radius:6;color:"#ffffff"}
            }
            Text{x:1844;width:150;anchors.verticalCenter:parent.verticalCenter;horizontalAlignment:Text.AlignHCenter;color:bar.accent;font.pixelSize:25;font.family:"Rubik";text:"−"+bar.stamp(bar.stateData.duration*(1-bar.playhead))}
        }
    }
    function layerCells(){
        let x=5
        const options=overlayMode==="capture"?
            [["dismiss","close","",110],["screen","fullscreen","Full screen",286],["region","screenshot_region","Region",258],
             ["file","save","Save to disk",292],["clipboard","content_copy","Clipboard",286],
             ["shotNow","photo_camera","Screenshot",340],["recordNow","fiber_manual_record","Record",338]]:
            [["dismiss","close","",128],["keyboardDown","remove","",246],["keyboardLevel","keyboard","",1354],["keyboardUp","add","",246]]
        return options.map(([id,icon,label,size],i)=>{
            const cell={zone:"overlayMode",index:i,x:x,size:size,w:Object.assign(M.widget("action"),{id,icon,label,tap:id})}
            x+=size+8
            return cell
        })
    }
    function checked(id){
        if(id==="screen")return !region
        if(id==="region")return region
        if(id==="file"||id==="clipboard")return destination===id||destination==="both"
        return id==="recordNow"&&recording
    }
    function closeLayer(){overlayMode="";layerTimer.stop();cancel();dirty()}
    Timer{id:layerTimer;interval:15000;onTriggered:bar.closeLayer()}
    onOverlayModeChanged: {cancel();dirty()}
    onEditingChanged:closeLayer()
    onAmbientOnChanged:if(ambientOn)closeLayer()
    onVisibleChanged:if(!visible)closeLayer()
    onRecordingChanged:if(overlayMode==="capture")cancel()
    function layerTap(a){
        if(a==="dismiss"){closeLayer();return}
        layerTimer.restart()
        if(a==="screen"||a==="region")region=a==="region"
        if(a==="file"||a==="clipboard"){
            if(destination!==a)destination=destination==="both"?(a==="file"?"clipboard":"file"):"both"
        }
        if(a==="keyboardDown"||a==="keyboardUp"){
            if(typeof physical==="undefined"||!physical)simulate("keyboard",Math.min(1,Math.max(0,Math.max(0,keyboardLevel)+(a==="keyboardUp"?.1:-.1))))
            action(a)
        }
        if(a==="shotNow"||a==="recordNow"){
            if(stateData.captureBusy)return
            const stop=a==="recordNow"&&recording
            const cmd=stop?"capture:stop":"capture:"+(a==="shotNow"?"screenshot":"record")+":"+(region?"region":"screen")+":"+destination
            closeLayer()
            if(a==="recordNow"&&(typeof physical==="undefined"||!physical))simulate("recording",!stop)
            action(cmd)
        }
        dirty()
    }
    property var cells: {
        if(timeline)return []
        if(overlayMode&&!functions&&!editing)return layerCells()
        if(functions){
            const back=fnToggle&&fnPolicy!=="always"
            const width=back?158:167
            const row=Array.from({length:12},(_,i)=>({x:6+i*width,size:width-8,zone:"fn",index:i,w:Object.assign(M.widget("action"),{label:"F"+(i+1),icon:"",tap:"F"+(i+1)})}))
            if(back)row.push({x:1902,size:100,zone:"fn",index:12,w:Object.assign(M.widget("action"),{icon:"keyboard_return",tap:"return"})})
            return row
        }
        try { const l=M.layout(profile,expanded,editing?null:{track:mediaAvailable,ac:externalPower}); return l } catch(e){ return [] }
    }
    signal action(string value)
    signal select(string zone,int index)
    signal reorder(string fromZone,int fromIndex,string toZone,int toIndex)
    signal dirty()
    property var samples: ({})
    property var history: ({})
    property bool details:false
    property bool detailed:details||(ambientOn?cfg.ambient===5:cells.some(e=>M.groups.Performance.split(" ").includes(e.w.id)))
    property string visualState:JSON.stringify([stateData.keyboard,stateData.recording,stateData.captureBusy,stateData.captureMic,stateData.desk,stateData.used,stateData.app,stateData.layout,stateData.track,stateData.art,stateData.artist,stateData.playing,stateData.volume,stateData.retina,stateData.mute,stateData.wifi,stateData.bluetooth,stateData.night,stateData.autoLight,stateData.powerMode,stateData.duration,stateData.canSeek,timeline||cells.some(e=>e.w.id==="progress")?stateData.progress:0])
    onVisualStateChanged:if(!ambientOn&&!sleeping)dirty()
    function sample(){
        const next=bridge.sample(detailed)
        if(!detailed&&samples.clock===next.clock&&samples.battery===next.battery&&samples.ac===next.ac&&samples.charging===next.charging)return
        const h=Object.assign({},history)
        for(let id of Object.keys(next))if(typeof next[id]==="number")h[id]=(h[id]||[]).slice(-23).concat([next[id]])
        history=h; samples=next;dirty()
    }
    Timer { interval:bar.detailed?bar.cfg.interval*1000:5000;running:typeof bridge!=="undefined"&&!bar.sleeping;repeat:true;triggeredOnStart:true;onTriggered:bar.sample() }
    property bool sleeping:false
    function metric(id) {
        const labels={cpu:"CPU",ram:"RAM",performance:"P",efficiency:"E",gpu:"GPU",zram:"ZRAM",soc:"SoC",ssd:"SSD",network:"Net",nand:"NAND",batteryTemp:"Cell",radioTemp:"RF",chargerTemp:"Chg"}
        const name=labels[id]||id
        let n=samples[id]
        if(n===undefined)return name+" —"
        if(id==="fan")return n+" rpm"
        if(id==="power")return n.toFixed(1)+" W"
        if(id==="ssd"||id==="network")return name+" "+(n/1048576).toFixed(1)+" MB/s"
        if(id==="zram")return "Z "+Math.round(n)+" MiB"
        if(["nand","soc","batteryTemp","radioTemp","chargerTemp"].includes(id))return name+" "+Math.round(cfg.units==="F"?n*1.8+32:n)+"°"+cfg.units
        return name+" "+n+"%"
    }
    function textFor(w) {
        if(w.id==="recordNow")return stateData.captureBusy?"Working…":recording?"Stop recording":stateData.captureMic?"Record + mic":"Record"
        if(w.id==="keyboardLevel")return L.translate("Keyboard lighting",ru)+"    "+(keyboardLevel<0?"—":Math.round(keyboardLevel*100)+"%")
        if(w.label)return w.label
        if(M.groups.Performance.split(" ").includes(w.id))return metric(w.id)
        if(w.id==="clock")return samples.clock||""
        if(w.id==="powerMode")return ["Eco","Bal","Max"][stateData.powerMode]||"—"
        if(w.id==="charging")return ru?({"Charging":"Зарядка","Discharging":"Разряд","Full":"Заряжено","Not charging":"От сети"})[samples.charging]||"—":samples.charging||"—"
        if(w.id==="app")return stateData.app||"Desktop"
        if(w.id==="track")return stateData.track||"No media"
        if(w.id==="artist")return stateData.artist||""
        if(w.id==="volume"||w.id==="retina")return typeof stateData[w.id]==="number"?Math.round(100*stateData[w.id])+"%":""
        if(w.id==="profile")return ""
        if(w.id==="layout")return stateData.layout||"—"
        if(w.id==="battery")return samples.battery===undefined?"—":samples.battery+"%"
        if(w.id==="escape")return "Esc"
        if(w.id==="fn")return "Fn"
        if(["space","separator","desks","progress","waves","spectrum"].includes(w.id))return ""
        return w.icon?"":w.id
    }
    function hit(x){
        return cells.find(e=>e.x<=x&&x<e.x+e.size)
    }
    function fire(a){
        if(overlayMode){layerTap(a);return}
        if(a==="track"||a==="progress"){overlayMode="timeline";layerTimer.restart();return}
        if(a==="capture"||a==="keyboard"){
            overlayMode=a;layerTimer.restart();return
        }
        if(typeof physical==="undefined"||!physical){
            const k=a==="play"?"playing":a
            if(["playing","mute","wifi","bluetooth","autoLight","night"].includes(k))simulate(k,!value(k))
        }
        if(a==="expand")expanded=!expanded
        else if(a==="return")fnToggle=false
        else if(a==="fn")fnToggle=!fnToggle
        else action(a)
        dirty()
    }
    property var pointer: null
    property string slider:""
    property real fraction:0
    property string pendingTap:""
    property string pendingKey:""
    function cancel(){
        if(timeline){layerTimer.restart();dirty()}
        scrub=-1;dragSlot=-1
        pointer=null; pendingTap=""; pendingKey=""; waitTap.stop(); longPress.stop();slider=""
    }
    Timer {
        id:waitTap;interval:bar.cfg.doubleMs
        onTriggered:{const a=bar.pendingTap;bar.pendingTap="";bar.pendingKey="";if(a)bar.fire(a)}
    }
    Timer {
        id:longPress;interval:bar.cfg.holdMs
        onTriggered:{
            const p=bar.pointer
            if(!p||!p.cell||bar.editing||Math.abs(p.x-p.start)>bar.cfg.slop)return
            const w=p.cell.w
            bar.pointer=Object.assign({},p,{held:true})
            if(w.hold)bar.fire(w.hold)
            else if(["volume","retina"].includes(w.id)){
                bar.slider=w.id;bar.fraction=bar.stateData[w.id]||0; bar.pointer.initial=bar.fraction
            }else if(w.id==="profile")bar.fire("pin")
            bar.dirty()
        }
    }
    Rectangle {
        visible:bar.slider!==""
        z:5;anchors.fill:parent;color:"#09090d"
        Rectangle {x:8;y:9;height:42;radius:21;width:(parent.width-16)*bar.fraction;color:bar.accent}
        Text {anchors.centerIn:parent;font.pixelSize:26;color:bar.fraction>.53?"black":"white";text:L.translate(bar.slider,bar.ru)+"   "+Math.round(bar.fraction*100)+"%"}
    }
    function touch(type,x,y){
        if(ambientOn){if(type==="down")action("wake");return}
        if(timeline){mediaTouch(type,x,y);return}
        if(type==="down"){
            let e=hit(x)
            pointer={start:x,x:x,y:y,time:Date.now(),cell:e,held:false,address:stateData.address}
            if(!overlayMode)longPress.restart()
            if(editing&&e&&e.zone!=="toggle")select(e.zone,e.index)
        }else if(pointer){
            let p=pointer,e=p.cell
            if(type==="up"){
                longPress.stop(); pointer=null
                if(!e||p.held||p.address!==stateData.address||y<0||y>=60){slider="";dirty();return}
                const delta=x-p.start
                if(!editing&&!overlayMode&&Math.abs(delta)>=cfg.swipePx){
                    const a=e.w.swipe||(["track","progress"].includes(e.w.id)?"seek":cfg.swipeAction)
                    if(a==="desks")fire(delta>0?"nextDesk":"previousDesk")
                    else if(a==="seek")fire(delta>0?"seekAhead":"seekBack")
                    else if(a&&a!=="none")fire(a)
                    return
                }
                const dest=hit(x)
                if(editing&&e.zone!=="toggle"){
                    if(dest&&dest!==e&&dest.zone!=="toggle"&&Math.abs(x-p.start)>cfg.slop)reorder(e.zone,e.index,dest.zone,dest.index)
                }else if(dest&&dest.zone===e.zone&&dest.index===e.index&&Math.abs(x-p.start)<cfg.slop){
                    if(e.w.id==="desks") {
                        const next=firstDesk+Math.max(0,Math.min(4,Math.floor((x-e.x)*5/e.size)))
                        if(typeof physical==="undefined"||!physical)simulatedDesk=next
                        fire("desk:"+next)
                    }else if(e.w.doubleTap){
                        const key=e.zone+e.index
                        if(waitTap.running&&pendingKey===key){waitTap.stop();pendingTap="";pendingKey="";fire(e.w.doubleTap)}
                        else {pendingTap=e.w.tap;pendingKey=key;waitTap.restart()}
                    }else fire(e.w.tap)
                }
            }else {
                if(slider){
                    fraction=Math.max(0,Math.min(1,p.initial+(x-p.start)/580))
                    if(!p.last||Date.now()-p.last>45){fire(slider+":"+fraction);p.last=Date.now()}
                }
                pointer=Object.assign({},p,{x:x,y:y})
            }
        }
        dirty()
    }
    onProfileIndexChanged: {expanded=false; closeLayer(); fade.restart();dirty()}
    onCfgChanged: {closeLayer();dirty()}

    onAccentChanged: dirty()
    onFunctionsChanged: {closeLayer();dirty()}
    onExpandedChanged: dirty()
    onModeChanged: dirty()
    property bool ambientOn:mode===2&&!editing&&!functions&&!sleeping
    property bool listening:visible&&!sleeping && (ambientOn?[1,2].includes(cfg.ambient):cells.some(e=>e.w.id==="spectrum"))
    property var bins:[]
    onListeningChanged:{
        bins=[]
        if(typeof bridge!=="undefined")bridge.audio(listening)
    }
    Timer {
        interval:Math.round(1000/bar.cfg.fps)
        running:bar.listening&&typeof bridge!=="undefined"
        repeat:true
        onTriggered:{
            const wave=bar.ambientOn&&bar.cfg.ambient===1
            const next=wave?bridge.waveform():bridge.spectrum()
            const prev=bar.bins
            // Slow release, fast attack. Avoid an idle paint loop in silence.
            if(!wave&&prev.length===32){
                const decay=Math.exp(-interval/145)
                for(let i=0;i<32;i++)next[i]=Math.max(next[i]||0,prev[i]*decay)
            }
            if(next.some(n=>n>.002))bar.bins=next
            else if(prev.length)bar.bins=[]
        }
    }
    Timer {interval:5000;running:bar.listening&&typeof bridge!=="undefined";repeat:true;onTriggered:bridge.audio(true)}
    Ambient {
        visible:bar.ambientOn; width:parent.width;height:parent.height;x:bar.shift
        cfg:bar.cfg;accent:bar.accent;values:bar.bins
        caption:effect===3?(bar.samples.clock||""):bar.metric("cpu")+"     "+bar.metric("ram")+"     "+bar.metric("power")
        onDirty:bar.dirty()
    }
    Item {
        id: row
        visible:!bar.ambientOn&&!bar.sleeping
        x:bar.shift
        width:parent.width; height:60
        NumberAnimation { id:fade; target:row; property:"opacity"; from:.25;to:1;duration:180 }
        onOpacityChanged: bar.dirty()
        Repeater {
            model:bar.cells
            delegate: Rectangle {
                id: tile
                required property var modelData
                property var w:modelData.w
                property color ink:w.id==="recordNow"||w.id==="capture"&&bar.recording?"#ffabb2":w.color||bar.accent
                property bool checked:modelData.zone==="overlayMode"&&bar.checked(w.id)
                property bool active:bar.pointer?.cell?.zone===modelData.zone&&bar.pointer?.cell?.index===modelData.index&&
                    (bar.pointer.held||(!w.stretch&&!["desks","track","progress","battery","keyboardLevel"].includes(w.id)))
                property bool selected:bar.editing&&bar.selected.zone===modelData.zone&&bar.selected.index===modelData.index
                x:modelData.x; y:4; width:modelData.size; height:52
                radius:bar.cfg.radius
                clip:true
                color:w.id==="space"?"transparent":w.id==="separator"?Qt.alpha(ink,.3):active||selected||checked?ink:Qt.alpha(ink,bar.cfg.opacity*(modelData.zone==="strip"?.23:.12))
                border.width:selected?2:0
                border.color:"#ffffff"
                property color fg:active||selected||checked?"#111117":ink
                Rectangle {
                    visible:tile.w.id==="keyboardLevel"&&bar.keyboardLevel>=0||tile.w.id==="progress"||["wifi","bluetooth","autoLight","night","mute"].includes(tile.w.id)&&!!bar.value(tile.w.id)
                    anchors.bottom:parent.bottom; anchors.horizontalCenter:parent.horizontalCenter
                    width:tile.w.id==="keyboardLevel"?parent.width*Math.max(0,bar.keyboardLevel):tile.w.id==="progress"?parent.width*(bar.stateData.progress||0):22
                    height:4;radius:2;color:tile.fg
                }
                Loader {
                    anchors.fill:parent
                    active:tile.w.id==="waves"||tile.w.id==="spectrum"
                    sourceComponent:Ambient {
                        cfg:bar.cfg;accent:tile.ink;values:bar.bins;caption:"";effect:tile.w.id==="waves"?4:2
                        onDirty:bar.dirty()
                    }
                }
                Canvas {
                    anchors.fill:parent
                    property var readings:bar.history[tile.w.id]||[]
                    visible:readings.length>0&&tile.w.format!=="number"&&M.groups.Performance.split(" ").includes(tile.w.id)
                    onReadingsChanged:requestPaint()
                    onPaint:{
                        const g=getContext("2d");g.reset()
                        let limit=Math.max(1,...readings)
                        if(["cpu","efficiency","performance","ram","battery","swap"].includes(tile.w.id))limit=100
                        const fraction=readings[readings.length-1]/limit
                        g.strokeStyle=tile.ink;g.lineWidth=3;g.globalAlpha=.72
                        g.beginPath()
                        if(tile.w.format==="ring")g.arc(width-18,26,13,-Math.PI/2,Math.PI*(2*fraction-.5))
                        else if(tile.w.format==="bar") {g.moveTo(6,47);g.lineTo(6+(width-12)*fraction,47)}
                        else readings.forEach((v,i)=>g.lineTo(5+(width-10)*i/Math.max(1,readings.length-1),49-13*v/limit))
                        g.stroke()
                    }
                }
                Image {
                    visible:tile.w.id==="art"&&source!==""
                    anchors.fill:parent;fillMode:Image.PreserveAspectCrop
                    source:tile.w.id==="art"&&String(bar.stateData.art||"").startsWith("file:///")?bar.stateData.art:""
                    sourceSize.width:120;asynchronous:true
                    onStatusChanged:bar.dirty()
                }
                Loader {
                    anchors.fill:parent
                    active:tile.w.id==="battery"
                    sourceComponent:Battery {
                        level:bar.samples.battery??-1
                        charging:bar.samples.charging==="Charging"
                        plugged:bar.externalPower
                        cfg:bar.cfg;widget:tile.w;ink:tile.fg
                    }
                }
                Row {
                    visible:tile.w.id!=="battery"
                    anchors.verticalCenter:parent.verticalCenter
                    x:tile.w.align==="left"?8:tile.w.align==="right"?parent.width-width-8:(parent.width-width)/2
                    spacing:6
                    Text {
                        visible:text!==""
                        id:glyph
                        text:bar.iconFor(tile.w)
                        property bool ready:false
                        Component.onCompleted:ready=true
                        onTextChanged:if(ready&&visible&&bar.cfg.speed>0)pop.restart()
                        onScaleChanged:if(visible)bar.dirty()
                        SequentialAnimation {
                            id:pop
                            NumberAnimation{target:glyph;property:"scale";from:.68;to:1.13;duration:110/Math.max(.25,bar.cfg.speed);easing.type:Easing.OutCubic}
                            NumberAnimation{target:glyph;property:"scale";to:1;duration:100/Math.max(.25,bar.cfg.speed)}
                        }
                        font.family:"Material Symbols Rounded"; font.pixelSize:bar.cfg.iconSize
                        color:tile.fg; anchors.verticalCenter:parent.verticalCenter
                    }
                    Text {
                        text:tile.w.label&&tile.modelData.zone!=="overlayMode"?tile.w.label:L.translate(bar.textFor(tile.w),bar.ru); visible:text!==""
                        width:Math.max(0,Math.min(implicitWidth,tile.width-(tile.w.icon?bar.cfg.iconSize+16:10)))
                        elide:Text.ElideRight; font.family:"Rubik"; font.pixelSize:bar.cfg.fontSize
                        color:tile.fg; anchors.verticalCenter:parent.verticalCenter
                    }
                }
                Rectangle {
                    visible:tile.w.id==="desks"&&!tile.active
                    x:(bar.desk-bar.firstDesk)*tile.width/5+4
                    y:4;width:tile.width/5-8;height:44;radius:bar.cfg.radius
                    color:tile.ink
                    Behavior on x{enabled:visible&&bar.cfg.speed>0;NumberAnimation{duration:195/Math.max(.25,bar.cfg.speed);easing.type:Easing.OutCubic}}
                    onXChanged:if(visible)bar.dirty()
                }
                Repeater {
                    model:tile.w.id==="desks"?5:0
                    delegate:Rectangle {
                        required property int index
                        x:index*tile.width/5+4;y:4;width:tile.width/5-8;height:44;radius:bar.cfg.radius
                        readonly property int number:bar.firstDesk+index
                        color:"transparent"
                        Text { anchors.centerIn:parent; text:parent.number; font.pixelSize:22; color:bar.desk===parent.number?"#12121a":tile.fg }
                        Rectangle {anchors.horizontalCenter:parent.horizontalCenter;y:37;width:5;height:5;radius:3;color:bar.desk===parent.number?"black":tile.fg;visible:(bar.stateData.used||[]).includes(parent.number)}
                    }
                }
            }
        }
    }
    MouseArea {
        anchors.fill:parent
        onPressed:m=>bar.touch("down",m.x,m.y)
        onPositionChanged:m=>bar.touch("move",m.x,m.y)
        onReleased:m=>bar.touch("up",m.x,m.y)
        onCanceled:bar.cancel()
    }
}
