function copy(o) { return JSON.parse(JSON.stringify(o)) }
const groups = {
    System:"clock layout profile fn escape lock capture",
    Workspaces:"desks previousDesk nextDesk",
    Applications:"app windows terminal browser editor",
    Media:"art track artist progress previous play next volume mute seekBack seekAhead",
    Performance:"cpu efficiency performance gpu ram zram swap soc nand batteryTemp radioTemp chargerTemp fan power network ssd",
    Connectivity:"wifi bluetooth",
    Display:"retina keyboard night autoLight",
    Power:"battery charging powerMode",
    Productivity:"back forward reload newTab closeTab prevTab nextTab search fullscreen tab interrupt clear history save palette console git debug stop edit move rotate scale tools view undo redo",
    Ambient:"spectrum waves",
    Custom:"action separator space"
}
const icons = {
    capture:"screenshot_monitor",clock:"schedule",layout:"language",profile:"layers",fn:"keyboard",escape:"keyboard_return",lock:"lock",
    desks:"",previousDesk:"chevron_left",nextDesk:"chevron_right",app:"apps",windows:"select_window",terminal:"terminal",browser:"public",editor:"code",
    art:"album",track:"music_note",artist:"person",progress:"linear_scale",previous:"skip_previous",play:"play_arrow",next:"skip_next",volume:"volume_up",mute:"volume_off",seekBack:"replay_10",seekAhead:"forward_10",
    cpu:"memory",gpu:"developer_board",ram:"memory_alt",battery:"battery_full",fan:"toys",power:"bolt",wifi:"wifi",bluetooth:"bluetooth",retina:"brightness_6",keyboard:"keyboard",night:"bedtime",autoLight:"brightness_auto",charging:"battery_charging_full",powerMode:"speed",back:"arrow_back",forward:"arrow_forward",reload:"refresh",newTab:"add",closeTab:"close",prevTab:"chevron_left",nextTab:"chevron_right",search:"search",fullscreen:"fullscreen",save:"save",palette:"terminal",git:"commit",debug:"bug_report",stop:"stop",undo:"undo",redo:"redo",spectrum:"graphic_eq",waves:"waves",action:"bolt",separator:"",space:"",expand:"unfold_more"
}
const names = Object.values(groups).join(" ").split(" ")
const modes = ["Caelestia Dynamic","System Monitor","Ambient OLED"]
const effects = ["Dynamic Gradient","Music Visualizer","Spectrum","Minimal Clock","Ambient Waves","System Ambient","Pure Black"]
function widget(id) {
    const wide = ["desks","track","app","progress","artist","spectrum","waves","space"].includes(id)
    const metric = groups.Performance.split(" ").includes(id)
    const size = id==="capture"?68:["clock","volume","retina","battery","keyboard","charging"].includes(id)?126:id==="separator"?12:wide?240:metric?166:icons[id]?88:132
    return {id:id,width:size,min:id==="separator"?8:id==="desks"?220:56,max:wide?900:380,stretch:wide||metric,
            align:"center",icon:icons[id]||"",label:"",color:"",tap:id,hold:"",doubleTap:"",swipe:"",when:"always",group:"",format:"auto"}
}
function row(s) {return s?s.split(" ").map(widget):[]}
function profile(name,match,center) {
    return {enabled:true,name:name,match:match,title:"",appId:"",priority:10,fn:"inherit",
        left:row("profile"),center:row(center),strip:row("capture retina volume mute"),
        expanded:row("keyboard previous play next wifi bluetooth night autoLight powerMode lock fn")}
}
const regions=["left","center","strip","expanded"]
function viewer(name, keys, library=false) {
    const p=profile(name,"caelestia-photos","")
    p.title=library?"Caelestia Media":"— "+name
    p.priority=library?25:35
    p.center=keys.map(([icon,key])=>{
        const w=widget(!key?"track":key==="space"?"play":"action")
        Object.assign(w,{icon:icon,width:!key?290:key==="space"?88:104,tap:key?"key:"+key:"track"})
        return w
    })
    return p
}
function factory() {
    return {version:4,language:'auto',returnSelected:true,mode:0,ambient:0,selected:0,fallback:0,automatic:true,fn:"hold",brightness:42,ambientLevel:18,autoBrightness:false,minimum:4,maximum:70,sensitivity:1,
        dim:15,ambientAfter:30,off:120,batteryDim:15,batteryAmbient:30,batteryOff:120,
        interval:2,units:"C",speed:1,intensity:0.65,gain:1,fps:20,radius:20,fontSize:23,iconSize:29,glow:0.3,opacity:0.9,accent:"",black:true,
        holdMs:500,doubleMs:280,swipePx:90,slop:15,swipeAction:"desks",commands:[],profiles:[
        profile("Default","","desks app previous play next track battery clock"),
        profile("Browser","firefox|chrome|chromium|brave","app back forward reload newTab closeTab prevTab nextTab search fullscreen"),
        profile("Terminal","foot|kitty|alacritty|wezterm","app tab interrupt clear history newTab closeTab action"),
        profile("VS Code / Codex","code|codex|vscodium","app save search palette console git back forward debug stop action"),
        profile("Blender","blender","app edit move rotate scale tools view undo redo action"),
        profile("Music","spotify|lollypop|rhythmbox","art track artist progress previous play next spectrum"),
        profile("Media","mpv|celluloid|vlc","track seekBack play seekAhead progress fullscreen"),
        profile("System Monitor","","cpu ram fan power network battery"),
        profile("Productivity","","desks app browser editor terminal layout clock"),
        profile("Developer","","desks terminal git debug cpu ram"),
        profile("Multimedia","","art track previous play next spectrum"),
        profile("Minimal","","space clock space"),
        profile("macOS-inspired","","retina keyboard previous play next space"),
        profile("Hyprland Command Center","","desks windows terminal browser editor layout lock"),
        viewer("Caelestia Photos",[["chevron_left","CTRL+Left"],["chevron_right","CTRL+Right"],["view_carousel","F2"],["zoom_out","F9"],["fit_screen","0"],["zoom_in","F10"],["rotate_right","F4"],["fullscreen","F11"]]),
        viewer("Caelestia Media",[["chevron_left","CTRL+Left"],["replay","Left"],["play_arrow","space"],["fast_forward","Right"],["chevron_right","CTRL+Right"],["movie"],["subtitles","F3"],["speed","F7"],["queue_music","F2"],["fullscreen","F11"]]),
        viewer("Caelestia Library",[["arrow_back","ALT+Left"],["arrow_forward","ALT+Right"],["arrow_upward","ALT+Up"],["search","CTRL+f"],["apps","F4"],["photo_library","F5"],["movie","F6"],["music_note","F7"],["view_list","F2"],["folder_open","Return"]],true)
    ]}
}
const profileNames=factory().profiles.map(p=>p.name)
function migrate(c) {
    if(c.version===1) { c=Object.assign(factory(),c); c.version=2 }
    if(c.version===2){
        const defaultCount=factory().profiles.length
        const original=row("retina volume mute")
        for(const [i,p] of c.profiles.entries()){
            // Only extend unmodified factory strips. Keep all custom placements and actions.
            if(i>=defaultCount||p.strip.length!==original.length||
               !original.every((w,j)=>Object.keys(w).every(k=>p.strip[j][k]===w[k]))||
               regions.some(z=>p[z].some(w=>w.id==="capture")))continue
            const next=Object.assign({},p,{strip:[widget("capture"),...p.strip]})
            try {layout(next,false);layout(next,true)}catch(e){continue}
            p.strip=next.strip
        }
        c.version=3
    }
    if(c.version===3){
        c.profiles.forEach(p=>p.enabled=true)
        c.returnSelected=c.fallback===0||c.fallback===c.selected
        c.language="auto"
        c.version=4
    }
    if(c.version===4 && c.profiles.length>=14){
        const builtins=factory().profiles.slice(14)
        const selected=c.profiles[c.selected], fallback=c.profiles[c.fallback]
        for(let i=0;i<builtins.length;i++){
            const j=c.profiles.findIndex(p=>p.name===builtins[i].name)
            const p=j<0?builtins[i]:c.profiles.splice(j,1)[0]
            c.profiles.splice(14+i,0,p)
        }
        c.selected=c.profiles.indexOf(selected)
        c.fallback=c.profiles.indexOf(fallback)
    }
    return c
}
function layout(p,open,data) {
    let list=[],x=5,room=1998
    for(const z of open?["expanded","strip"]:regions.slice(0,3)){
        if(z==="strip") list.push({w:widget("expand"),zone:"toggle",index:-1,size:64})
        p[z].forEach((w,i)=>{
            if(data && ((w.when==="media"&&!data.track)||(w.when==="battery"&&data.ac)))return
            list.push({w:w,zone:z,index:i,size:w.width})
        })
    }
    for(let i=0;i<list.length;i++){
        let e=list[i]
        e.gap=i===0?0:e.w.group&&list[i-1].w.group===e.w.group?2:8
        room-=e.size+e.gap
    }
    if(room<0) throw Error("Over by "+(-room)+" px. Reduce width or remove a widget.")
    for(let round=0;room>0&&round<list.length;round++){
        let flex=list.filter(e=>e.w.stretch&&e.size<e.w.max)
        if(!flex.length)break
        for(let e of flex){let d=Math.min(e.w.max-e.size,Math.ceil(room/flex.length));e.size+=d;room-=d}
    }
    for(let e of list){
        if(e.zone==="toggle"){x+=room;room=0}
        x+=e.gap;e.x=x;x+=e.size
    }
    return list
}
function validate(c) {
    const base=factory()
    function ok(b,s){if(!b)throw Error("Invalid "+s)}
    function shape(o,b){
        ok(o && Object.keys(o).every(k=>Object.prototype.hasOwnProperty.call(b,k)),"unknown fields")
        for(let k of Object.keys(b))ok(Object.prototype.hasOwnProperty.call(o,k)&&typeof o[k]===typeof b[k]&&
            (typeof b[k]!=="string"||o[k].length<=512)&&(!Array.isArray(b[k])||Array.isArray(o[k])),k)
    }
    shape(c,base)
    ok(["hold","toggle","always"].includes(c.fn)&&["desks","seek","none"].includes(c.swipeAction)&&["C","F"].includes(c.units),"interaction mode")
    ok(['auto','ru','en'].includes(c.language)&&c.profiles.some(p=>p.enabled),'language or enabled profiles')
    ok(c.version===4&&c.profiles.length>=base.profiles.length&&c.profiles.length<=64,"version or profile count")
    for(let [k,min,max] of [["mode",0,2],["ambient",0,6],["interval",1,60],["fps",1,30],["holdMs",200,2000],["doubleMs",100,600],["swipePx",24,600],["slop",2,60],["radius",0,28],["fontSize",14,36],["iconSize",16,42],["selected",0,c.profiles.length-1],["fallback",0,c.profiles.length-1]]){
        ok(Number.isInteger(c[k])&&c[k]>=min&&c[k]<=max,k)
    }
    for(let k of ["dim","batteryDim","ambientAfter","batteryAmbient","off","batteryOff"])ok(c[k]>=1&&c[k]<=3600,k)
    ok(c.dim<c.ambientAfter&&c.ambientAfter<c.off&&c.batteryDim<c.batteryAmbient&&c.batteryAmbient<c.batteryOff,"idle intervals (dim < ambient < off)")
    for(let k of ["minimum","maximum","brightness","ambientLevel"])ok(c[k]>=0&&c[k]<=100,k)
    ok(c.minimum<=c.maximum&&c.slop<c.swipePx,"limits")
    for(let k of ["speed","sensitivity","gain","glow","intensity","opacity"])ok(c[k]>=0&&c[k]<=4,k)
    const color=s=>!s||/^#[a-fA-F0-9]{6}$/.test(s)
    ok(color(c.accent),"accent")
    ok(c.commands.length<=64,"commands")
    for(let s of c.commands)ok(typeof s==="string"&&s.length<=512&&!/[\x00-\x1f]/.test(s),"command")
    let seen=[]
    for(let [i,p] of c.profiles.entries()){
        ok(i>=base.profiles.length||p.name===base.profiles[i].name,"missing factory profile")
        ok(["inherit","hold","toggle","always"].includes(p.fn)&&Number.isSafeInteger(p.priority),"profile rule")
        shape(p,base.profiles[0]);ok(p.name.trim()&&!seen.includes(p.name),"profile name"); seen.push(p.name)
        for(let z of regions){
            ok(p[z].length<=40,z)
            for(let w of p[z]){
                shape(w,widget("clock"))
                for(let a of [w.tap,w.doubleTap,w.hold,w.swipe]){
                    ok(!/[\x00-\x1f]/.test(a),"action")
                    if(a.startsWith("command:"))ok(/^command:[0-9]+$/.test(a)&&Number(a.slice(8))<c.commands.length,"command reference")
                }
                ok(["left","center","right"].includes(w.align)&&["auto","bar","number","ring"].includes(w.format)&&["always","media","battery"].includes(w.when),"widget mode")
                ok(names.includes(w.id)&&color(w.color)&&[w.width,w.min,w.max].every(Number.isInteger)&&w.min>=(w.id==="separator"?6:44)&&(w.id!=="desks"||w.width>=220)&&w.min<=w.width&&w.width<=w.max&&w.max<=1998,w.id+" width or colour")
            }
        }
        layout(p,false);layout(p,true)
    }
    return true
}

function enabledIndex(c,preferred){
    return c.profiles[preferred]?.enabled?preferred:c.profiles.findIndex(p=>p.enabled)
}
function nextProfile(c,index){
    for(let i=1;i<=c.profiles.length;i++){
        const next=(index+i)%c.profiles.length
        if(c.profiles[next].enabled)return next
    }
    return index
}
function baseProfile(c){
    if(c.mode===1&&c.profiles[7].enabled)return 7
    return enabledIndex(c,c.automatic&&!c.returnSelected?c.fallback:c.selected)
}
function removeProfile(c,index){
    if(index<factory().profiles.length||!c.profiles[index])return
    c.profiles.splice(index,1)
    for(const key of ["selected","fallback"]){
        if(c[key]===index)c[key]=enabledIndex(c,0)
        else if(c[key]>index)c[key]--
    }
}
function matchProfile(c,data,base=baseProfile(c)) {
    if(!c.automatic)return enabledIndex(c,base)
    let best=enabledIndex(c,base), score=-Infinity
    function match(rule,value) {
        return !rule||rule.toLowerCase().split("|").filter(s=>s.trim()).some(s=>String(value||"").toLowerCase().includes(s.trim()))
    }
    c.profiles.forEach((p,i)=>{
        if(p.enabled&&(p.match||p.appId||p.title)&&p.priority>score&&match(p.match,data.app)&&match(p.appId,data.appId)&&match(p.title,data.title)){
            best=i;score=p.priority
        }
    })
    return best
}
function resolve(a,profile) {
    const keys={escape:"Escape",tab:"Tab",interrupt:"CTRL+c",clear:"CTRL+l",history:"Up",back:"ALT+Left",forward:"ALT+Right",reload:"CTRL+r",
        newTab:"CTRL+t",closeTab:"CTRL+w",prevTab:"CTRL+SHIFT+Tab",nextTab:"CTRL+Tab",search:"CTRL+f",fullscreen:"F11",
        save:"CTRL+s",palette:"CTRL+SHIFT+p",console:"CTRL+grave",git:"CTRL+SHIFT+g",debug:"F5",stop:"SHIFT+F5",
        edit:"Tab",move:"g",rotate:"r",scale:"s",tools:"t",view:"KP_1",undo:"CTRL+z",redo:"CTRL+SHIFT+z"}
    if(profile.name==="Terminal"){keys.newTab="CTRL+SHIFT+t";keys.closeTab="CTRL+SHIFT+w"}
    if(/^F([1-9]|1[0-2])$/.test(a))return "key:"+a
    return Object.prototype.hasOwnProperty.call(keys,a)?"key:"+keys[a]:a
}

function describe(w){
    const labels={clock:"Local time",layout:"Next input language",profile:"Cycle profiles · hold to pin",fn:"Toggle the F1–F12 row",escape:"Optional Escape key",desks:"Switch Hyprland workspaces",app:"Focused application",windows:"Focus next window",art:"Local album artwork",progress:"Playback position",volume:"Hold to adjust the output",retina:"Hold to adjust the display",autoLight:"Caelestia adaptive brightness",keyboard:"Keyboard lighting · decrease or increase",capture:"Screenshot or record · screen or region",night:"Night Shift",action:"Assign your own action",separator:"Separate adjacent controls",space:"Flexible blank space",spectrum:"Output monitor · 32 bins",waves:"Animated palette lines",wifi:"Toggle wireless",powerMode:"Balanced / Power saver"}
    if(labels[w.id])return labels[w.id]
    if(groups.Performance.split(" ").includes(w.id))return "Live metric · "+w.width+" px"
    const key=resolve(w.id,{name:""})
    return key.startsWith("key:")?key.slice(4):"Panel action · "+w.width+" px"
}

function power(c,seconds,ac,locked,lux,selectedMode) {
    const dim=ac?c.dim:c.batteryDim, ambient=ac?c.ambientAfter:c.batteryAmbient, off=ac?c.off:c.batteryOff
    const mode=seconds>=ambient?2:selectedMode
    const asleep=locked||seconds>=off
    let level=c.brightness
    if(c.autoBrightness&&typeof lux==="number"&&isFinite(lux)&&lux>=0){
        let t=Math.min(1,Math.log(1+lux*c.sensitivity)/Math.log(4001))
        level=c.minimum+t*(c.maximum-c.minimum)
    }
    level=Math.min(c.maximum,Math.max(c.minimum,level))
    if(mode===2)level=Math.min(level,c.ambientLevel)
    else if(seconds>=dim)level*=.45
    if(!ac)level*=.78
    if(asleep||(mode===2&&c.ambient===6))level=0
    return {mode:mode,sleep:asleep,level:Math.round(level*2.55)}
}

function bindings(c,strip) {
    const lines=c.commands.map((v,i)=>"command:"+i+"   "+v)
    for(let p of c.profiles)for(let z of regions)for(let w of p[z])
        for(let event of ["tap","doubleTap","hold","swipe"]){
            const a=w[event]
            if(!a.startsWith("command:")&&!a.startsWith("key:"))continue
            lines.push(p.name+" · "+z+" · "+w.id+" "+event+" → "+a)
            if(strip)w[event]=""
        }
    if(strip)c.commands=[]
    return lines.join("\n")
}
