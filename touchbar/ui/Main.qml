import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import "Model.js" as M
import "Locale.js" as L

Rectangle {
    id: root
    width:1100; height:720
    color:bg
    readonly property int factoryCount:M.factory().profiles.length
    readonly property bool ru:cfg.language==="ru"||(cfg.language==="auto"&&bridge.russian())
    function tr(key){return L.translate(key,ru)}
    function profileTitle(name){return M.profileNames.includes(name)?tr(name):name}
    property var theme:bridge.colours()
    function shade(k,d){return theme[k]?"#"+theme[k]:d}
    property color bg:shade("surfaceContainerLowest","#111119")
    property color panel:shade("surfaceContainer","#20202b")
    property color raised:shade("surfaceContainerHigh","#30303d")
    property color ink:shade("onSurface","#efefff")
    property color muted:shade("onSurfaceVariant","#c2bfd0")
    property color accent:shade("primary","#c5c0ff")
    property color onAccent:shade("onPrimary","#201a41")
    Behavior on accent {ColorAnimation{duration:280}}
    palette.window:panel;palette.windowText:ink;palette.text:ink;palette.buttonText:ink
    palette.button:raised;palette.base:bg;palette.highlight:accent;palette.highlightedText:onAccent
    property var pages:["Overview","Layout Editor","Widgets","Profiles","Gestures","Appearance","Ambient OLED","Brightness & Power","Advanced","Diagnostics"]
    property var symbols:["dashboard","view_quilt","widgets","layers","swipe","palette","waves","brightness_medium","tune","monitor_heart"]
    property int page:0
    property var cfg:M.factory()
    property var saved:M.factory()
    property var stateData:({})
    property var past:[]
    property var future:[]
    property string zone:"center"
    property int index:0
    property string category:"System"
    property string notice:""
    property string problem:""
    property var incoming:null
    property bool changed:JSON.stringify(cfg)!==JSON.stringify(saved)
    property var profile:cfg.profiles[cfg.selected]
    property var item:profile[zone][index]||null
    property bool live:false
    property bool diagnostics:false
    property string picture:""
    property var points:({})
    onLiveChanged:{if(!live)picture="";bridge.observe(live||diagnostics,diagnostics)}
    onDiagnosticsChanged:{points={};bridge.observe(live||diagnostics,diagnostics)}
    function notify(t){notice=t; messageTimer.restart()}
    Timer{id:messageTimer;interval:5000;onTriggered:root.notice=""}
    function load(){
        for(let kind of ["current","backup"]){
            try{
                const raw=bridge.load(kind)
                if(!raw)continue
                let obj=M.migrate(JSON.parse(raw));M.validate(obj);cfg=obj;saved=M.copy(obj)
                if(kind==="backup")notify("Recovered the last valid configuration")
                return
            }catch(e){notify(String(e))}
        }
    }
    function edit(fn){
        try {
            let c=M.copy(cfg); fn(c,c.profiles[c.selected])
            M.validate(c)
            past=past.slice(-63).concat([cfg]);future=[]
            cfg=c;problem=""
        }catch(e){problem=e.toString()}
    }
    function undo(){
        if(!past.length)return
        future=future.concat([cfg]);cfg=past[past.length-1];past=past.slice(0,-1);problem=""
    }
    function redo(){
        if(!future.length)return
        past=past.concat([cfg]);cfg=future[future.length-1];future=future.slice(0,-1);problem=""
    }
    function set(k,v){edit(c=>c[k]=v)}
    function patch(k,v){edit((c,p)=>p[zone][index][k]=v)}
    function apply(){
        try{
            M.validate(cfg)
            if(!bridge.save(JSON.stringify(cfg),JSON.stringify(saved),false))throw Error("Save failed. Check whether another window changed the configuration.")
            saved=M.copy(cfg);notify(stateData.live?"Applied to runtime":"Saved for caelestia-bar")
        }catch(e){problem=String(e)}
    }
    function importFile(){
        try{
            const input=M.migrate(JSON.parse(bridge.load("import")));M.validate(input)
            incoming=input
            review.open()
        }catch(e){problem="Import failed · "+e}
    }
    function acceptImport(){
        if(!incoming)return
        edit(c=>Object.assign(c,M.copy(incoming)));incoming=null;review.close()
    }
    function select(z,i){zone=z;index=i}
    onProfileChanged:Qt.callLater(()=>{
        index=Math.max(0,Math.min(index,profile[zone].length-1))
        if(page===1)strip.expanded=zone==="expanded"
    })
    function add(id){
        const n=profile[zone].length
        edit((c,p)=>p[zone].push(M.widget(id)))
        if(!problem){index=n;page=1}
    }
    function move(a,i,b,j){
        edit((c,p)=>{const w=p[a].splice(i,1)[0];p[b].splice(j,0,w)})
        if(!problem)select(b,j)
    }
    Component.onCompleted:load()
    Connections {
        target:bridge
        function onUpdated(values){root.stateData=values;if(!values.live){root.live=false;root.diagnostics=false}}
        function onPreview(image){if(root.live)root.picture=image}
        function onInput(line){
            if(!root.diagnostics)return
            const t=line.split(" "), next=Object.assign({},root.points)
            if(t[2]==="up")delete next[t[1]]
            else next[t[1]]={x:Number(t[3]),y:Number(t[4])}
            root.points=next
        }
        function onThemeChanged(){root.theme=bridge.colours()}
    }
    Shortcut {sequences:[StandardKey.Undo];onActivated:root.undo()}
    Shortcut {sequences:[StandardKey.Redo];onActivated:root.redo()}
    Shortcut {sequences:[StandardKey.Save];onActivated:root.apply()}
    component T: Text {
        color:root.ink;font.family:"Rubik";font.pixelSize:15
        elide:Text.ElideRight;verticalAlignment:Text.AlignVCenter
    }
    component Icon: T {font.family:"Material Symbols Rounded";font.pixelSize:23;color:root.accent}
    component B: Button {
        id:b
        Accessible.name:text||symbol.replace(/_/g," ")
        property bool picked:false
        property string symbol:""
        leftPadding:12;rightPadding:12
        implicitHeight:39
        implicitWidth:Math.max(40,contentItem.implicitWidth+26)
        opacity:enabled?1:.4
        background:Rectangle{
            radius:18;color:b.picked?root.accent:b.hovered?Qt.alpha(root.accent,.24):root.raised
            scale:b.down?.96:1
            Behavior on color {ColorAnimation{duration:145}}
        }
        contentItem:Row{
            spacing:6
            Icon {visible:!!b.symbol;text:b.symbol;color:b.picked?root.onAccent:root.accent;anchors.verticalCenter:parent.verticalCenter}
            T {visible:!!b.text;text:root.tr(b.text);font.pixelSize:14;color:b.picked?root.onAccent:root.ink;anchors.verticalCenter:parent.verticalCenter}
        }
    }
    component Card: Rectangle {
        id:card
        default property alias body:box.data
        color:root.panel;radius:22
        Layout.fillWidth:true
        implicitHeight:box.implicitHeight+32
        ColumnLayout{id:box;anchors{left:parent.left;right:parent.right;top:parent.top;margins:16} spacing:10}
    }
    component Field: TextField {
        id:f
        property string hint:""
        Layout.fillWidth:true
        font.family:"Rubik";font.pixelSize:15;color:root.ink
        implicitHeight:40;leftPadding:12;placeholderText:root.tr(hint);placeholderTextColor:root.muted
        background:Rectangle{color:root.bg;radius:12;border.color:f.activeFocus?root.accent:"transparent"}
        selectByMouse:true
    }
    component Pick: ComboBox {
        id:pick
        implicitHeight:40;implicitWidth:186
        font.family:"Rubik";font.pixelSize:14
        background:Rectangle{radius:14;color:root.raised}
        delegate:ItemDelegate{required property string modelData; width:pick.width;text:root.tr(modelData);font:pick.font}
        contentItem:T {text:root.tr(pick.currentText);leftPadding:8;rightPadding:20;font.pixelSize:14}
        popup.background:Rectangle{color:root.panel;radius:12;border.color:root.raised}
    }
    component Adjust: RowLayout {
        id:adj
        required property string label
        required property string field
        property real low:0
        property real high:100
        property real step:1
        property string unit:""
        Layout.fillWidth:true
        T{text:root.tr(adj.label);Layout.preferredWidth:195}
        Slider{
            id:v;Layout.fillWidth:true;from:adj.low;to:adj.high;stepSize:adj.step
            value:root.cfg[adj.field]
            onPressedChanged:if(!pressed&&Math.abs(value-root.cfg[adj.field])>.0001)root.set(adj.field,Math.round(value*100)/100)
        }
        T{Layout.preferredWidth:72;text:Math.round(v.value*100)/100+root.tr(adj.unit);color:root.accent;horizontalAlignment:Text.AlignRight}
    }
    component Toggle: Switch {
        id:toggle
        implicitWidth:52;implicitHeight:34
        opacity:enabled?1:.5
        indicator:Rectangle {
            anchors.centerIn:parent
            width:46;height:26;radius:13;color:toggle.checked?root.accent:root.raised
            border.width:toggle.checked?0:1;border.color:root.muted
            Rectangle{
                x:toggle.checked?23:4;y:4;width:19;height:18;radius:9
                color:toggle.checked?root.onAccent:root.muted
                Behavior on x{NumberAnimation{duration:140;easing.type:Easing.OutCubic}}
            }
        }
    }
    component Setting: RowLayout {
        required property string label
        required property string field
        Layout.fillWidth:true
        T{Layout.fillWidth:true;text:root.tr(parent.label)}
        Toggle{checked:root.cfg[parent.field];onToggled:root.set(parent.field,checked)}
    }
    component Heading: T {font.pixelSize:19;font.weight:Font.Medium;Layout.fillWidth:true}
    Rectangle{
        id:rail
        width:218;anchors{left:parent.left;top:parent.top;bottom:parent.bottom;margins:12}
        radius:26;color:root.panel
        Column{
            anchors{top:parent.top;left:parent.left;right:parent.right;margins:12}
            spacing:4
            Item{
                width:parent.width;height:64
                Row{
                    anchors.verticalCenter:parent.verticalCenter;spacing:10
                    Image {width:42;height:42;source:"caelestia-touch.svg"}
                    Column{
                        T{text:"Caelestia";font.pixelSize:15;color:root.muted}
                        T{text:"Touch";font.pixelSize:21;font.weight:Font.Medium}
                    }
                }
            }
            Repeater{
                model:root.pages
                delegate:Rectangle{
                    required property int index
                    required property string modelData
                    property bool chosen:index===root.page
                    activeFocusOnTab:true
                    Accessible.role:Accessible.Button
                    Accessible.name:root.tr(modelData)
                    Accessible.onPressAction:root.page=index
                    Keys.onReturnPressed:root.page=index
                    Keys.onSpacePressed:root.page=index
                    border.color:root.accent;border.width:activeFocus?1:0
                    width:parent.width;height:Math.max(34,Math.min(46,(rail.height-182)/10))
                    radius:18;color:chosen?Qt.alpha(root.accent,.25):nav.containsMouse?root.raised:"transparent"
                    Behavior on color{ColorAnimation{duration:170}}
                    Icon{x:12;anchors.verticalCenter:parent.verticalCenter;text:root.symbols[parent.index];color:parent.chosen?root.accent:root.muted}
                    T{x:45;anchors.verticalCenter:parent.verticalCenter;text:root.tr(parent.modelData);font.pixelSize:14;color:parent.chosen?root.accent:root.ink}
                    MouseArea{id:nav;anchors.fill:parent;hoverEnabled:true;cursorShape:Qt.PointingHandCursor;onClicked:root.page=parent.index}
                }
            }
        }
        T{anchors{bottom:parent.bottom;horizontalCenter:parent.horizontalCenter;bottomMargin:20} color:root.muted;text:"J293    ·    2008 × 60";font.pixelSize:13}
    }
    ColumnLayout{
        anchors{top:parent.top;bottom:parent.bottom;left:rail.right;right:parent.right;margins:22}
        spacing:14
        RowLayout{
            Layout.fillWidth:true
            Heading{text:root.tr(root.pages[root.page]);font.pixelSize:28}
            B{symbol:"undo";enabled:root.past.length>0;onClicked:root.undo();Accessible.name:root.tr("Undo")}
            B{symbol:"redo";enabled:root.future.length>0;onClicked:root.redo();Accessible.name:root.tr("Redo")}
            B{text:"Revert";enabled:root.changed;onClicked:root.edit(c=>Object.assign(c,M.copy(root.saved)))}
            B{text:"Apply";symbol:"check";picked:true;enabled:root.changed;onClicked:root.apply()}
        }
        Card{
            RowLayout{
                Layout.fillWidth:true
                Icon{text:"visibility"}
                T{text:root.tr(root.live?"Live":"Preview");font.weight:Font.Medium}
                T{Layout.fillWidth:true;color:root.muted;text:root.tr(root.page===1?"Select or drag a widget":root.live?"Applied configuration":"Actions stay in preview")}
                Pick{
                    model:root.cfg.profiles.map(p=>p.name)
                    currentIndex:root.cfg.selected
                    onActivated:i=>{root.set("selected",i);root.select("center",0)}
                }
                B{visible:root.stateData.live===true;text:root.live?"Preview":"Live";onClicked:root.live=!root.live}
            }
            Rectangle {
                color:"#000";radius:16
                Layout.fillWidth:true
                implicitHeight:76
                clip:true
                Strip{
                    id:strip
                    details:root.page===9
                    visible:!root.live&&!root.diagnostics
                    x:10;y:(parent.height-60*scale)/2
                    transformOrigin:Item.TopLeft;scale:(parent.width-20)/2008
                    cfg:root.live?root.saved:root.cfg;stateData:root.stateData
                    accent:cfg.accent||root.accent
                    mode:root.live?(root.stateData.runtime?.mode??cfg.mode):root.page===6?2:cfg.mode
                    profileIndex:root.live?Math.min(cfg.profiles.length-1,root.stateData.runtime?.profile??cfg.selected):!editing&&mode===1?Math.max(0,cfg.profiles.findIndex(p=>p.name==="System Monitor")):cfg.selected
                    editing:root.page===1&&!root.live
                    selected:({zone:root.zone,index:root.index})
                    onSelect:(z,i)=>root.select(z,i)
                    onReorder:(a,i,b,j)=>root.move(a,i,b,j)
                    onAction:a=>{
                        if(a==="profile")root.set("selected",M.nextProfile(root.cfg,root.cfg.selected))
                        else if(a==="wake"){root.page=0;root.set("mode",0)}
                        else root.notify(root.tr("Preview")+"   ·   "+root.tr(M.resolve(a,root.profile)))
                    }
                }
                Image{
                    anchors.centerIn:parent;width:parent.width-20;height:width*60/2008
                    visible:root.live;source:root.picture;cache:false
                }
                Repeater{
                    model:Object.values(root.points)
                    delegate:Rectangle{
                        required property var modelData
                        visible:root.diagnostics
                        width:19;height:19;radius:10;color:root.accent
                        x:10+(parent.width-20)*modelData.x/2008-9.5;y:parent.height/2+(modelData.y-30)*strip.scale-9.5
                    }
                }
            }
        }
        RowLayout{
            visible:!!root.notice||!!root.problem
            T{Layout.fillWidth:true;text:root.tr(root.problem||root.notice);color:root.problem?root.shade("error","#ffb5ab"):root.accent}
            B{symbol:"close";onClicked:{root.problem="";root.notice=""}}
        }
        Flickable{
            id:scroll
            Layout.fillWidth:true;Layout.fillHeight:true
            clip:true;contentWidth:width;contentHeight:body.implicitHeight+12
            boundsBehavior:Flickable.StopAtBounds
            ScrollBar.vertical:ScrollBar{}
            ColumnLayout{
                id:body
                width:scroll.width-8;spacing:14
                Card{
                    visible:root.page===0
                    Heading{text:root.tr("Display mode")}
                    RowLayout{
                        Repeater{
                            model:M.modes
                            delegate:B{
                                required property int index
                                required property string modelData
                                Layout.fillWidth:true;implicitHeight:55
                                symbol:["dynamic_feed","monitor_heart","waves"][index]
                                text:modelData;picked:root.cfg.mode===index
                                onClicked:root.set("mode",index)
                            }
                        }
                    }
                    Adjust{label:"OLED brightness";field:"brightness";unit:"%"}
                }
                Card{
                    visible:root.page===0
                    RowLayout{
                        Icon{text:"layers"}
                        Heading{text:root.profileTitle(root.stateData.live?root.cfg.profiles[root.stateData.runtime?.profile??0]?.name||"—":root.profile.name)}
                        B{text:"Edit layout";symbol:"edit";onClicked:root.page=1}
                    }
                    T{color:root.muted;text:root.tr(root.stateData.connected?"OLED detected":"OLED unavailable")+"    ·    "+(root.stateData.backend||root.tr("Checking backend"))+"    ·    "+root.tr(root.cfg.automatic?"Automatic profiles":"Manual profiles")}
                    T{color:root.muted;text:root.tr(root.stateData.live?"Applied settings follow your session":root.stateData.installed?"Choose caelestia-bar in Nexus to use this layout on the Touch Bar.":"Preview is available. The system service hasn’t been installed.");wrapMode:Text.Wrap;Layout.fillWidth:true}
                }
                Card{
                    visible:root.page===1||root.page===2
                    RowLayout{
                        Repeater{
                            model:["Left","Center","Control Strip","Expanded"]
                            delegate:B{
                                required property int index
                                required property string modelData
                                picked:root.zone===M.regions[index];text:modelData
                                onClicked:{root.select(M.regions[index],0);strip.expanded=index===3}
                            }
                        }
                        Item{Layout.fillWidth:true}
                        B{symbol:"restart_alt";Accessible.name:root.tr("Reset row");enabled:root.cfg.selected<14;onClicked:root.edit((c,p)=>p[root.zone]=M.factory().profiles[c.selected][root.zone])}
                        B{text:"Library";symbol:"add";onClicked:root.page=2}
                    }
                    Flow{
                        visible:root.page===1
                        Layout.fillWidth:true;spacing:6
                        Repeater{
                            model:root.profile[root.zone]
                            delegate:B{
                                required property int index
                                required property var modelData
                                text:modelData.label||root.tr(modelData.id)
                                picked:root.index===index
                                onClicked:root.index=index
                            }
                        }
                    }
                }
                Card{
                    visible:root.page===1&&root.item!==null
                    RowLayout{
                        Heading{text:root.tr(root.item?.id||"")}
                        B{symbol:"arrow_back";enabled:root.index>0;onClicked:root.move(root.zone,root.index,root.zone,root.index-1)}
                        B{symbol:"arrow_forward";enabled:root.index<root.profile[root.zone].length-1;onClicked:root.move(root.zone,root.index,root.zone,root.index+1)}
                        B{symbol:"content_copy";onClicked:root.edit((c,p)=>p[root.zone].splice(root.index,0,M.copy(root.item)))}
                        B{symbol:"delete";onClicked:{root.edit((c,p)=>p[root.zone].splice(root.index,1));root.index=Math.max(0,root.index-1)}}

                    }
                    RowLayout{
                        Repeater{
                            model:["min","width","max"]
                            delegate:RowLayout{
                                required property string modelData
                                T{text:root.tr(parent.modelData)}
                                SpinBox{
                                    from:6;to:1998;editable:true
                                    value:root.item?.[parent.modelData]||56
                                    onValueModified:root.patch(parent.modelData,value)
                                }
                            }
                        }
                        CheckBox{text:root.tr("Fill");checked:root.item?.stretch||false;onClicked:root.patch("stretch",checked)}
                    }
                    RowLayout{
                        Repeater{
                            model:[["align","left","center","right"],["when","always","media","battery"],["format","auto","ring","bar","number"]]
                            delegate:Pick{
                                required property var modelData
                                Layout.fillWidth:true
                                model:modelData.slice(1)
                                currentIndex:model.indexOf(root.item?.[modelData[0]])
                                onActivated:i=>root.patch(modelData[0],model[i])
                            }
                        }
                    }
                    GridLayout{
                        columns:2;Layout.fillWidth:true
                        Repeater{
                            model:["label","color","icon","group","tap","hold","doubleTap","swipe"]
                            delegate:RowLayout{
                                required property string modelData
                                Layout.fillWidth:true
                                T{text:root.tr(parent.modelData);Layout.preferredWidth:95;color:root.muted}
                                Field{
                                    text:root.item?.[parent.modelData]||""
                                    hint:({"color":"#RRGGBB","tap":"key:CTRL+s","hold":"profile:Music","swipe":"desks / seek","icon":"Material symbol","group":"Group name"})[parent.modelData]||"Default"
                                    onEditingFinished:if(root.item&&text!==root.item[parent.modelData])root.patch(parent.modelData,text)
                                }
                            }
                        }
                    }
                    T{color:root.muted;Layout.fillWidth:true;wrapMode:Text.Wrap;text:root.tr("Actions use a widget name, key:CTRL+s, desk:2, profile:Music or command:0.")}
                }
                Card{
                    visible:root.page===2
                    Flow{
                        Layout.fillWidth:true;spacing:6
                        Repeater{
                            model:Object.keys(M.groups)
                            delegate:B{
                                required property string modelData
                                text:modelData;picked:root.category===modelData
                                onClicked:root.category=modelData
                            }
                        }
                    }
                    GridLayout{
                        columns:2;Layout.fillWidth:true;columnSpacing:8;rowSpacing:8
                        Repeater{
                            model:M.groups[root.category].split(" ")
                            delegate:Rectangle{
                                id:widgetCard
                                required property string modelData
                                property var w:M.widget(modelData)
                                color:root.raised;radius:16
                                Layout.fillWidth:true;implicitHeight:84
                                RowLayout{
                                    anchors.fill:parent;anchors.margins:12
                                    Rectangle{
                                        width:76;height:40;radius:root.cfg.radius;color:root.bg
                                        Icon{anchors.centerIn:parent;text:widgetCard.w.icon||"";color:strip.accent}
                                        T{anchors.centerIn:parent;text:widgetCard.w.icon?"":widgetCard.modelData.slice(0,7);color:strip.accent}
                                    }
                                    ColumnLayout{
                                        Layout.fillWidth:true
                                        T{text:root.tr(widgetCard.modelData);Layout.fillWidth:true;font.weight:Font.Medium}
                                        T{Layout.fillWidth:true;color:root.muted;font.pixelSize:13;text:root.tr(M.describe(widgetCard.w));wrapMode:Text.Wrap;maximumLineCount:2}
                                    }
                                    B{symbol:"add";onClicked:root.add(widgetCard.modelData)}
                                }
                            }
                        }
                    }
                }
                Card{
                    visible:root.page===3
                    Heading{text:root.tr("Profiles")}
                    Setting{label:"Follow focused window";field:"automatic"}
                    Setting{visible:root.cfg.automatic;label:"Return to selected profile";field:"returnSelected"}
                    RowLayout{
                        visible:root.cfg.automatic&&!root.cfg.returnSelected
                        T{text:root.tr("Fallback")}
                        Pick{model:root.cfg.profiles.map(p=>p.name);currentIndex:root.cfg.fallback;onActivated:i=>root.set("fallback",i)}
                    }
                    RowLayout{
                        B{text:"New";symbol:"add";onClicked:root.edit(c=>{c.selected=c.profiles.length;c.profiles.push(M.profile(root.tr("Profile")+" "+(c.selected+1),"","space"))})}
                        B{text:"Duplicate";symbol:"content_copy";onClicked:root.edit((c,p)=>{let q=M.copy(p);q.name+=" "+(c.profiles.length+1);q.enabled=true;c.selected=c.profiles.length;c.profiles.push(q)})}
                    }
                    Repeater{
                        model:root.cfg.profiles.length
                        delegate:Rectangle{
                            id:entry
                            required property int index
                            property var dataRow:root.cfg.profiles[index]
                            readonly property bool userDefined:index>=root.factoryCount
                            readonly property bool current:root.cfg.selected===index
                            Layout.fillWidth:true;implicitHeight:54;radius:16
                            color:current?Qt.alpha(root.accent,.15):root.bg
                            RowLayout{
                                anchors.fill:parent;anchors.leftMargin:12;anchors.rightMargin:10;spacing:8
                                Toggle{
                                    checked:entry.dataRow?.enabled??false
                                    enabled:!checked||root.cfg.profiles.filter(p=>p.enabled).length>1
                                    Accessible.name:entry.dataRow?.name||""
                                    onClicked:root.edit(c=>c.profiles[entry.index].enabled=checked)
                                }
                                Item{
                                    Layout.fillWidth:true;Layout.fillHeight:true
                                    Column{
                                        width:parent.width;anchors.verticalCenter:parent.verticalCenter
                                        T{width:parent.width;text:root.profileTitle(entry.dataRow?.name||"");color:entry.current?root.accent:root.ink;font.weight:Font.Medium}
                                        T{width:parent.width;color:root.muted;font.pixelSize:12;text:entry.dataRow?.enabled?(entry.dataRow.match||entry.dataRow.appId||entry.dataRow.title||root.tr("Manual")):root.tr("Disabled")}
                                    }
                                    MouseArea{anchors.fill:parent;cursorShape:Qt.PointingHandCursor;onClicked:root.set("selected",entry.index)}
                                }
                                B{symbol:"edit";picked:entry.current;Accessible.name:root.tr("Edit");onClicked:{root.set("selected",entry.index);scroll.contentY=Math.min(scroll.contentHeight-scroll.height,rulesCard.y)}}
                                B{symbol:"restart_alt";text:"Reset";visible:!entry.userDefined
                                    onClicked:root.edit(c=>{const i=entry.index;const q=M.factory().profiles[i];q.enabled=c.profiles[i].enabled;c.profiles[i]=q})}
                                B{symbol:"delete";text:"Delete";visible:entry.userDefined
                                    enabled:!entry.dataRow?.enabled||root.cfg.profiles.filter(p=>p.enabled).length>1
                                    onClicked:root.edit(c=>M.removeProfile(c,entry.index))}
                            }
                        }
                    }
                }
                Card{
                    id:rulesCard
                    visible:root.page===3
                    Heading{text:root.tr("Context rules")+"   ·   "+root.profileTitle(root.profile.name)}
                    Repeater{
                        model:["name","match","appId","title","priority"]
                        delegate:RowLayout{
                            required property string modelData
                            required property int index
                            T{Layout.preferredWidth:154;text:root.tr(["Name","Window class","Initial class / app ID","Title contains","Priority"][parent.index])}
                            Field{
                                enabled:parent.index!==0||root.cfg.selected>=M.factory().profiles.length
                                hint:"Separate alternatives with |"
                                text:String(root.profile[parent.modelData])
                                onEditingFinished:{const key=parent.modelData;const v=key==="priority"?Number(text):text;if(v!==root.profile[key])root.edit((c,p)=>p[key]=v)}
                            }
                        }
                    }
                    RowLayout{
                        T{text:root.tr("Function row");Layout.fillWidth:true}
                        Pick{model:["inherit","hold","toggle","always"];currentIndex:model.indexOf(root.profile.fn);onActivated:i=>root.edit((c,p)=>p.fn=model[i])}

                    }
                }
                Card{
                    visible:root.page===4
                    Heading{text:root.tr("Touch recognition")}
                    Adjust{label:"Hold";field:"holdMs";low:200;high:1500;step:10;unit:" ms"}
                    Adjust{label:"Double tap";field:"doubleMs";low:100;high:600;step:10;unit:" ms"}
                    Adjust{label:"Minimum swipe";field:"swipePx";low:24;high:500;unit:" px"}
                    Adjust{label:"Tap tolerance";field:"slop";low:2;high:60;unit:" px"}
                    RowLayout{
                        T{text:root.tr("Horizontal swipe");Layout.fillWidth:true}
                        Pick{model:["desks","seek","none"];currentIndex:model.indexOf(root.cfg.swipeAction);onActivated:i=>root.set("swipeAction",model[i])}
                    }
                    RowLayout{
                        T{text:root.tr("Function row");Layout.fillWidth:true}
                        Pick{model:["hold","toggle","always"];currentIndex:model.indexOf(root.cfg.fn);onActivated:i=>root.set("fn",model[i])}
                        B{text:"Test F1–F12";picked:strip.fnToggle;onClicked:strip.fnToggle=!strip.fnToggle}
                    }
                }
                Card{
                    visible:root.page===5
                    Heading{text:root.tr("Panel style")}
                    RowLayout{
                        T{Layout.fillWidth:true;text:root.tr("Interface language")}
                        Pick{model:["auto","ru","en"];currentIndex:model.indexOf(root.cfg.language);onActivated:i=>root.set("language",model[i])}
                    }
                    Setting{label:"OLED black";field:"black"}
                    RowLayout{
                        T{text:root.tr("Accent");Layout.preferredWidth:192}
                        Field{hint:"Caelestia · #RRGGBB";text:root.cfg.accent;onEditingFinished:root.set("accent",text)}
                        B{text:"Follow wallpaper";onClicked:root.set("accent","")}
                    }
                    Repeater{
                        model:[["Corner radius","radius",0,28],["Icon size","iconSize",16,42],["Type size","fontSize",14,36],["Fill opacity","opacity",0,1,.05],["Glow","glow",0,1,.05]]
                        delegate:Adjust{required property var modelData;label:modelData[0];field:modelData[1];low:modelData[2];high:modelData[3];step:modelData[4]||1}
                    }
                }
                Card{
                    visible:root.page===6
                    Heading{text:root.tr("Ambient OLED")}
                    Flow{
                        Layout.fillWidth:true;spacing:8
                        Repeater{model:M.effects;delegate:B{
                            required property int index;required property string modelData
                            text:modelData;picked:root.cfg.ambient===index
                            onClicked:root.set("ambient",index)
                        }}
                    }
                    Adjust{label:"Speed";field:"speed";low:.1;high:3;step:.1}
                    Adjust{label:"Intensity";field:"intensity";high:1;step:.05}
                    Adjust{label:"Sensitivity";field:"gain";high:4;step:.1}
                    Adjust{label:"Frame limit";field:"fps";low:1;high:30;unit:" fps"}
                    Adjust{label:"Ambient brightness";field:"ambientLevel";unit:"%"}
                }
                Card{
                    visible:root.page===7
                    Heading{text:root.tr("OLED luminance")}
                    Setting{label:"Follow the shared ambient light sensor";field:"autoBrightness"}
                    Adjust{label:"Manual";field:"brightness";unit:"%"}
                    Adjust{label:"Minimum";field:"minimum";unit:"%"}
                    Adjust{label:"Maximum";field:"maximum";unit:"%"}
                    Adjust{label:"Sensitivity";field:"sensitivity";low:.1;high:3;step:.1}
                    Heading{text:root.tr("Idle protection")}
                    Repeater{
                        model:[["AC · Dim","dim"],["AC · Ambient","ambientAfter"],["AC · Off","off"],["Battery · Dim","batteryDim"],["Battery · Ambient","batteryAmbient"],["Battery · Off","batteryOff"]]
                        delegate:Adjust{required property var modelData;label:modelData[0];field:modelData[1];low:1;high:600;unit:" s"}
                    }
                }
                Card{
                    visible:root.page===8
                    Heading{text:root.tr("System Monitor")}
                    Adjust{label:"Sampling interval";field:"interval";low:1;high:60;unit:" s"}
                    Pick{model:["C","F"];currentIndex:model.indexOf(root.cfg.units);onActivated:i=>root.set("units",model[i])}
                    Heading{text:root.tr("Custom actions")}
                    T{text:root.tr("Use an absolute executable path and arguments. Assign command:0 to the first entry.");wrapMode:Text.Wrap;Layout.fillWidth:true;color:root.muted}
                    Repeater{
                        model:root.cfg.commands.length
                        delegate:RowLayout{
                            required property int index
                            T{text:"command:"+parent.index}
                            Field{text:root.cfg.commands[parent.index];onEditingFinished:{let n=parent.index;root.edit(c=>c.commands[n]=text)}}
                            B{symbol:"clear";onClicked:{const n=parent.index;root.edit(c=>c.commands[n]="")}}
                        }
                    }
                    B{text:"Add command";symbol:"add";onClicked:root.edit(c=>c.commands.push(""))}
                    Heading{text:root.tr("Configuration")}
                    T{text:bridge.folder()+"/export.json";color:root.muted;Layout.fillWidth:true}
                    RowLayout{
                        B{text:"Export";onClicked:root.notify(bridge.save(JSON.stringify(root.cfg,null,2),"",true)?"Exported":"Export failed")}
                        B{text:"Review import";onClicked:root.importFile()}
                        B{text:"Factory defaults";onClicked:root.edit(c=>Object.assign(c,M.factory()))}
                    }
                }
                Card{
                    visible:root.page===9
                    Heading{text:root.tr("Device and runtime")}
                    B{
                        text:root.diagnostics?"End touch test":"Test touch input"
                        enabled:root.stateData.live===true; picked:root.diagnostics
                        onClicked:{root.live=false;root.diagnostics=!root.diagnostics}
                    }
                    Repeater{
                        model:[
                            ["Backend",root.stateData.backend||"Unknown"],["Kernel / ADP",(root.stateData.kernel||"—")+"   ·   ADP 0.1.0 (J293 audit)"],
                            ["Display",root.stateData.connected?"DSI-1   ·   2008 × 60   ·   60 Hz   ·   XR24":"Unavailable"],
                            ["Touch",root.stateData.input?"Apple Z2 detected":"Unavailable"],
                            ["OLED level",(root.stateData.oled||"0")+" / 255"],
                            ["Light",!(root.stateData.lux>=0)?"—":root.stateData.lux+" lx"],
                            ["Active window",root.stateData.app||"Desktop"],
                            ["Frame time",root.stateData.live?(root.stateData.runtime?.renderMs||0).toFixed(2)+" ms":"—"],
                            ["Submitted frames",root.stateData.live?(root.stateData.runtime?.fps||0)+" fps":"—"],
                            ["Renderer memory",root.stateData.runtime?.rssMiB!==undefined?root.stateData.runtime.rssMiB.toFixed(1)+" MiB":"—"],
                            ["Renderer CPU",root.stateData.runtime?.runtimeCpu!==undefined?root.stateData.runtime.runtimeCpu.toFixed(2)+"%":"—"],
                            ["Last error",root.stateData.runtime?.error||"—"],
                            ["System",strip.metric("cpu")+"    ·    "+strip.metric("ram")+"    ·    "+strip.metric("power")],
                            ["Touch coordinates",Object.values(root.points).map(p=>p.x+" × "+p.y).join("   ")||"—"]
                        ]
                        delegate:RowLayout{
                            required property var modelData
                            T{text:root.tr(parent.modelData[0]);color:root.muted;Layout.fillWidth:true}
                            T{text:root.tr(parent.modelData[1])}
                        }
                    }
                    B{text:"Export diagnostics";onClicked:root.notify(bridge.exportReport()?bridge.folder()+"/diagnostics.json":"Export failed")}
                }
            }
        }
    }
    onPageChanged:{diagnostics=false;scroll.contentY=0;strip.fnToggle=false;live=false;strip.expanded=zone==="expanded"&&page===1}
    Dialog{
        id:review;modal:true;anchors.centerIn:parent;width:550
        title:root.tr("Review imported actions")
        background:Rectangle{color:root.panel;radius:20}
        ColumnLayout{
            width:parent.width
            T{text:root.tr("Review before enabling. Commands run under your account.");wrapMode:Text.Wrap;Layout.fillWidth:true}
            ScrollView{
                Layout.fillWidth:true;Layout.preferredHeight:210
                TextArea{readOnly:true;text:root.incoming?(M.bindings(root.incoming,false)||root.tr("No commands")):"";color:root.ink;wrapMode:TextEdit.Wrap}
            }
            RowLayout{
                B{text:"Cancel";onClicked:review.close()}
                B{text:"Strip commands";onClicked:{M.bindings(root.incoming,true);root.acceptImport()}}
                B{text:"Trust and import";onClicked:root.acceptImport()}
            }
        }
    }
}
