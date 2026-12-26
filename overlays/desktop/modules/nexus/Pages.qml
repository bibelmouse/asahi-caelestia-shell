import QtQuick
import Caelestia.Config
import qs.components
import qs.modules.nexus

Item {
    id: root

    required property NexusState nState

    property int currentIndex: -1
    property int pendingIndex: -1
    property int generation: 0
    property Item currentItem
    property Item pendingItem

    function showPending(): void {
        currentItem?.destroy();
        currentItem = pendingItem;
        currentIndex = pendingIndex;
        pendingItem = null;
        currentItem.visible = true;
    }

    function loadPage(index: int): void {
        const request = ++generation;
        transition.stop();
        container.opacity = 1;
        displacement.y = 0;
        pendingItem?.destroy();
        pendingItem = null;
        if (index === currentIndex)
            return;

        const component = PageCompRegistry.pageComps[index] ?? PageCompRegistry.placeholderComp;
        const incubation = component.incubateObject(container, { nState, visible: false });
        const attach = status => {
            if (status !== Component.Ready)
                return;
            const page = incubation.object;
            if (request !== root.generation) {
                page.destroy();
                return;
            }
            page.anchors.fill = container;
            root.pendingItem = page;
            root.pendingIndex = index;
            if (root.currentItem)
                transition.start();
            else
                root.showPending();
        };
        if (incubation.status === Component.Loading)
            incubation.onStatusChanged = attach;
        else
            attach(incubation.status);
    }


    property int previousPage: -1
    property var past: []
    property var future: []
    property bool followingHistory: false

    function rememberPage(index: int): void {
        if (previousPage >= 0 && previousPage !== index && !followingHistory) {
            past = past.concat([previousPage]).slice(-64);
            future = [];
        }
        previousPage = index;
    }

    function followHistory(direction: int): void {
        if (nState.searchOpen)
            return;
        if (nState.subPageIdxStack.length) {
            if (direction < 0)
                nState.closeSubPage();
            return;
        }
        const source = direction < 0 ? past : future;
        if (!source.length)
            return;
        const dest = direction < 0 ? future : past;
        dest.push(nState.currentPageIdx);
        followingHistory = true;
        nState.currentPageIdx = source.pop();
        followingHistory = false;
    }

    SwipeNavigation {
        onNavigate: direction => root.followHistory(direction)
    }

    Component.onCompleted: {
        rememberPage(nState.currentPageIdx);
        loadPage(nState.currentPageIdx);
    }

    Connections {
        target: root.nState
        function onCurrentPageIdxChanged(): void {
            root.rememberPage(root.nState.currentPageIdx);
            root.loadPage(root.nState.currentPageIdx);
        }
    }

    Item {
        id: container

        objectName: "PageContainer"
        anchors.fill: parent

        transform: Translate { id: displacement }
    }

    SequentialAnimation {
        id: transition

        Anim {
            target: container
            property: "opacity"
            to: 0
            type: Anim.FastEffects
        }
        ScriptAction {
            script: {
                displacement.y = root.Tokens.padding.extraLarge * (root.pendingIndex > root.currentIndex ? 1 : -1);
                root.showPending();
            }
        }
        ParallelAnimation {
            Anim { target: container; property: "opacity"; from: 0; to: 1; type: Anim.DefaultEffects }
            Anim { target: displacement; property: "y"; to: 0; type: Anim.FastSpatial }
        }
    }
}
