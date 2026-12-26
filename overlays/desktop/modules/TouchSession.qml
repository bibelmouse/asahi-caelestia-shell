import QtQuick
import Quickshell
import Quickshell.Io
import Quickshell.Bluetooth
import Quickshell.Services.UPower
import qs.services

SocketServer {
    id: server
    active: true
    path: Quickshell.env("XDG_RUNTIME_DIR") + "/caelestia-touch-shell"
    // Component completion can precede listen(). Wait for the same heartbeat
    // that the renderer needs, then notify systemd exactly once per shell.
    property bool announced: false
    readonly property Socket probe: Socket {
        path: server.path
        parser: SplitParser {
            onRead: line => {
                if (server.announced) return
                try {
                    if (typeof JSON.parse(line).blocked !== "boolean") return
                } catch (e) { return }
                server.announced = true
                server.probe.connected = false
                Quickshell.execDetached(["/usr/bin/touch", Quickshell.env("XDG_RUNTIME_DIR") + "/caelestia-touch-login"])
            }
        }
    }
    readonly property Timer startup: Timer {
        interval: 200
        running: !server.announced
        repeat: true
        property int attempts: 0
        onTriggered: {
            if (++attempts > 50) {
                stop()
                server.probe.connected = false
                console.warn("Touch Bar startup skipped after waiting for the session socket")
            } else if (server.active && !server.probe.connected) {
                server.probe.connected = true
            }
        }
    }
    handler: Component {
        Socket {
            id: peer
            readonly property bool blocked: ShellState.desktopLockActive || !PowerPolicy.controlsReady ||
                PowerPolicy.lidClosed || PowerPolicy.outputOff || PowerPolicy.blank
            readonly property var monitor: Brightness.getMonitor("@PANEL@")
            readonly property real retinaLevel: monitor?.brightness ?? -1
            readonly property bool autoLight: DisplayAdaptation.settings.automatic
            onRetinaLevelChanged: if (!panelUpdate.running) panelUpdate.start()
            onAutoLightChanged: send()
            readonly property Timer panelUpdate: Timer {
                interval: 50
                onTriggered: peer.send()
            }
            // The focused viewer owns this strip even if a browser still has
            // an older MPRIS session. Never scrub an unrelated player on load.
            readonly property var player: {
                const top = Hypr.activeToplevel
                const info = top?.lastIpcObject
                const app = top?.wayland?.appId || info?.class
                if (app !== "caelestia-photos" || !top?.title?.endsWith(" — Caelestia Media"))
                    return Players.active
                const viewers = Players.list.filter(p => p.desktopEntry === "caelestia-photos")
                const exact = viewers.find(p => p.dbusName.endsWith(".instance" + info?.pid))
                return exact ?? (viewers.length === 1 ? viewers[0] : null)
            }
            property int mediaSerial: 1
            onPlayerChanged: {mediaSerial++; send()}
            readonly property Connections mediaEvents: Connections {
                target: peer.player
                function onTrackChanged(): void {peer.mediaSerial++; peer.send()}
                function onIsPlayingChanged(): void {peer.send()}
            }
            readonly property bool muted: Audio.muted
            readonly property bool recording: Recorder.running
            readonly property bool captureBusy: Recorder.busy || screenshot.running
            readonly property Process screenshot: Process {}
            onMutedChanged: send()
            onRecordingChanged: send()
            onCaptureBusyChanged: send()
            function capture(a: string): void {
                if (blocked || captureBusy) return
                if (a === "capture:stop") {
                    if (Recorder.running) Recorder.stop()
                    return
                }
                const m = /^capture:(screenshot|record):(screen|region):(file|clipboard|both)$/.exec(a)
                if (!m) return
                const args = ["--delay", "0.35", "--destination", m[3]]
                if (m[2] === "region") args.push("--region")
                if (m[1] === "screenshot") {
                    screenshot.exec(["caelestia", "screenshot", ...args])
                } else if (!Recorder.running) {
                    const options = CaptureSettings.values
                    if (options.showSystemAudio && options.systemAudio) args.push("--sound")
                    if (options.showMicrophone && options.microphone) args.push("--mic")
                    Recorder.start(args)
                }
            }
            function send(): void {
                if (!connected) return
                const p = player
                write(JSON.stringify(blocked ? {blocked:true} : {
                    blocked:false, idle:PowerPolicy.idleSince, lux:DisplayAdaptation.touchLux, volume:Audio.volume, mute:Audio.muted,
                    recording:recording, captureBusy:captureBusy,
                    captureMic:CaptureSettings.values.showMicrophone && CaptureSettings.values.microphone,
                    retina:retinaLevel, night:DisplayAdaptation.settings.nightShift,
                    autoLight:autoLight,
                    wifi:Nmcli.wifiEnabled, bluetooth:Bluetooth.defaultAdapter?.enabled,
                    track:p?.trackTitle, artist:p?.trackArtist, art:p?.trackArtUrl,
                    mediaSerial:mediaSerial, canSeek:!!(p?.canSeek && p.positionSupported && p.lengthSupported && p.length>0),
                    duration:p?.lengthSupported ? p.length : 0,
                    progress:p?.length>0 ? Math.max(0,Math.min(1,p.position/p.length)) : 0,
                    playing:p?.isPlaying, powerMode:PowerProfiles.profile
                })+"\n")
            }
            onConnectedChanged: send()
            onBlockedChanged: send()
            Component.onCompleted: { DisplayAdaptation.touchClients++; send() }
            Component.onDestruction: DisplayAdaptation.touchClients--
            readonly property Timer heartbeat: Timer {
                interval: 1000
                running: peer.connected
                repeat: true
                onTriggered: peer.send()
            }
            parser: SplitParser {
                onRead: a => {
                    if (peer.blocked) return
                    const [key, val] = a.split(":")
                    const amount = Math.max(0,Math.min(1,Number(val)))
                    const p = peer.player
                    if (key==="capture") peer.capture(a)
                    else if (key==="volume") Audio.setVolume(isFinite(amount)?amount:Math.min(1,Audio.volume+.05))
                    else if (key==="mute" && Audio.sink?.audio) Audio.sink.audio.muted=!Audio.muted
                    else if (key==="retina") peer.monitor?.setBrightness(isFinite(amount)?amount:Math.min(1,peer.monitor.brightness+.05))
                    else if (key==="play" && p?.canTogglePlaying) p.togglePlaying()
                    else if (key==="next" && p?.canGoNext) p.next()
                    else if (key==="previous" && p?.canGoPrevious) p.previous()
                    else if (key==="seekTo" && /^seekTo:[0-9]+:[0-9]{1,6}$/.test(a) &&
                             Number(val)===peer.mediaSerial && p?.canSeek && p.positionSupported && p.lengthSupported && p.length>0) {
                        const ratio=Number(a.split(":")[2])/100000
                        if (ratio>=0 && ratio<=1) p.position=p.length*ratio
                    }
                    else if (key==="seekBack" && p?.canSeek) p.position=Math.max(0,p.position-10)
                    else if (key==="seekAhead" && p?.canSeek) p.position=Math.min(p.length,p.position+10)
                    else if (key==="wifi") Nmcli.toggleWifi()
                    else if (key==="bluetooth" && Bluetooth.defaultAdapter) Bluetooth.defaultAdapter.enabled=!Bluetooth.defaultAdapter.enabled
                    else if (key==="powerMode") PowerProfiles.profile=PowerProfiles.profile===PowerProfile.Balanced?PowerProfile.PowerSaver:PowerProfile.Balanced
                    else if (key==="autoLight") DisplayAdaptation.settings.automatic=!DisplayAdaptation.settings.automatic
                    else if (key==="night") DisplayAdaptation.settings.nightShift=!DisplayAdaptation.settings.nightShift
                    else if (key==="lock") PowerPolicy.session?.requestLock()
                    else if (["editor","browser","terminal"].includes(key)) Quickshell.execDetached(["qs","-c","caelestia","ipc","call","defaultApps","launch",key])
                    peer.send()
                }
            }
        }
    }
}
