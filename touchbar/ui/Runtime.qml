import QtQuick
import "Model.js" as M
Strip {
    id: bar
    cfg: M.factory()
    stateData: ({})
    property int pinned:-1
    property int baseIndex:M.baseProfile(cfg)
    property int contextIndex:baseIndex
    property string manualWindow:""
    readonly property string windowKey:[stateData.address,stateData.app,stateData.appId].join("|")
    onWindowKeyChanged:manualWindow=""
    property bool wake:false
    profileIndex:pinned>=0?pinned:contextIndex
    readonly property double started: Date.now()
    property double activity: Date.now()
    property double now: Date.now()
    property bool closed:false
    property bool ignored:false
    property var contacts:[]
    property var idlePlan:M.power(cfg,Math.max(0,(now-activity)/1000),samples.ac!==0,closed||!!stateData.blocked,stateData.lux,wake?0:cfg.mode)
    mode:idlePlan.mode
    sleeping:idlePlan.sleep
    property int outputLevel:idlePlan.level
    Behavior on outputLevel {enabled:!bar.sleeping;NumberAnimation{duration:480;easing.type:Easing.InOutSine}}
    onOutputLevelChanged: dirty()
    onSleepingChanged:{closeLayer();dirty()}
    onShiftChanged:dirty()
    function activityNow(){
        if(mode===2)wake=true
        now=activity=Date.now()
    }
    Timer{
        interval:1000;repeat:true;running:true
        onTriggered:{
            bar.now=Date.now()
            if(!bar.sleeping)bar.shift=[0,1,2,1,0,-1,-2,-1][Math.floor((bar.now-bar.started)/17000)%8]
        }
    }
    Behavior on accent {ColorAnimation{duration:240}}
    Timer {id:focus;interval:180;onTriggered:bar.contextIndex=bar.manualWindow===bar.windowKey?bar.baseIndex:M.matchProfile(bar.cfg,bar.stateData,bar.baseIndex)}
    Timer {id:unpin;interval:300000;onTriggered:bar.pinned=-1}
    property string identity:[stateData.app,stateData.appId,stateData.title,stateData.address].join("|")
    onIdentityChanged:{cancel();focus.restart()}
    accent: cfg.accent || ("#"+(themeColors.primary||"c2c1ff"))
    property var themeColors:bridge.colours()
    function load(){
        for(let kind of ["current","backup"]){
            try {
                let s=bridge.load(kind)
                if(!s)continue
                const c=M.migrate(JSON.parse(s))
                M.validate(c); pinned=-1;unpin.stop();manualWindow="";wake=false
                baseIndex=M.baseProfile(c);contextIndex=M.matchProfile(c,stateData,baseIndex);cfg=c;return
            } catch(e){bridge.report(e.toString())}
        }
    }
    Component.onCompleted:{load();bridge.context(profileIndex,mode)}
    onAction:a=>{
        if(a==="wake"){wake=true;return}
        if(a==="pin"||a==="profile"||a.startsWith("profile:")){
            if(a==="pin"){
                pinned=pinned>=0?-1:profileIndex
                if(pinned>=0)unpin.restart()
                else unpin.stop()
                return
            }
            const n=a==="profile"?M.nextProfile(cfg,profileIndex):cfg.profiles.findIndex(p=>p.enabled&&p.name===a.slice(8))
            if(n>=0){
                unpin.stop();pinned=-1;manualWindow=windowKey
                baseIndex=n;contextIndex=n
            }
            return
        }
        let cmd=/^command:[0-9]+$/.test(a)?cfg.commands[Number(a.slice(8))]||"":""
        if(!bridge.act(M.resolve(a,profile),stateData.address||"",cmd))bridge.report("Action unavailable · "+(a.startsWith("key:")||/^F[0-9]+$/.test(a)?"shortcut":M.names.includes(a)?a:"custom"))
    }
    onDirty:bridge.requestFrame(outputLevel)
    onProfileIndexChanged:bridge.context(profileIndex,mode)
    onModeChanged:bridge.context(profileIndex,mode)
    Connections {
        target:bridge
        function onReload(){bar.load()}
        function onUpdated(values){
            const resumed=bar.stateData.blocked&&!values.blocked
            if(resumed||values.idle===0||values.idle!==bar.stateData.idle)bar.activity=Date.now()
            bar.stateData=values
        }
        function onThemeChanged(){bar.themeColors=bridge.colours()}
        function onInput(line){
            let t=line.split(" ")
            if(t[0]==="RESET"){bar.cancel();bar.ignored=true;bar.contacts=[]}
            if(t[0]==="L"){bar.closed=t[1]==="1";bar.activity=Date.now();bar.cancel()}
            if(t[0]==="A"||t[0]==="K")bar.activityNow()
            if(t[0]==="K"){
                if(bar.fnPolicy==="toggle"&&t[1]==="1"&&!bar.fnHeld)bar.fnToggle=!bar.fnToggle
                bar.fnHeld=t[1]==="1"
            }
            if(t[0]==="T"){
                if(t[2]==="down"){
                    bar.contacts=bar.contacts.concat([t[1]])
                    bar.ignored=bar.sleeping||bar.ambientOn||bar.contacts.length!==1||bar.pointer!==null||focus.running
                    if(bar.ignored)bar.cancel()
                    bar.activityNow()
                }
                if(t[2]==="cancel"){bar.cancel();bar.ignored=true}
                if(!bar.ignored&&!bar.closed&&!bar.stateData.blocked&&bar.contacts[0]===t[1])bar.touch(t[2],Number(t[3]),Number(t[4]))
                if(t[2]==="up"||t[2]==="cancel")bar.contacts=bar.contacts.filter(s=>s!==t[1])
            }
        }
    }
}
