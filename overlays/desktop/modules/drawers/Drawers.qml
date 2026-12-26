pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import qs.services

Variants {
    id: root

    required property bool sessionLocked
    model: Screens.screens

    Scope {
        id: scope

        required property ShellScreen modelData

        Exclusions {
            screen: scope.modelData
            bar: content.bar
        }

        ContentWindow {
            id: content

            sessionLocked: root.sessionLocked
            screen: scope.modelData
        }
    }
}
