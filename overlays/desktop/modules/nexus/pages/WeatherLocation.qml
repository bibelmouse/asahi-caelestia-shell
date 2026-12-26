pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Caelestia.Config
import Caelestia.I18n
import qs.components
import qs.components.controls
import qs.modules.nexus.common
import qs.services

ColumnLayout {
    id: root

    property var places: []
    property string status
    property bool searching
    property int requestId

    spacing: Tokens.spacing.extraSmall / 2

    function search(value: string): void {
        const query = value.trim();
        if (query.length < 2)
            return;

        const request = ++requestId;
        places = [];
        status = Tr.tr("Searching…");
        searching = true;
        deadline.restart();

        Weather.searchCities(query, 5, text => {
            if (request !== root.requestId)
                return;
            deadline.stop();
            root.searching = false;
            try {
                const results = JSON.parse(text).results ?? [];
                root.places = results.filter(place => typeof place.name === "string"
                    && Weather.coordinateString(place.latitude, place.longitude) !== "");
                root.status = root.places.length ? "" : Tr.tr("No cities found");
            } catch (_) {
                root.status = Tr.tr("Location search unavailable");
            }
        }, () => {
            if (request !== root.requestId)
                return;
            deadline.stop();
            root.searching = false;
            root.status = Tr.tr("Location search unavailable");
        });
    }

    Timer {
        id: deadline
        interval: 12000
        onTriggered: {
            ++root.requestId;
            root.searching = false;
            root.status = Tr.tr("Location search timed out");
        }
    }

    InfoRow {
        first: true
        label: Tr.tr("Current location")
        value: Weather.city || GlobalConfig.services.weatherLocation || Tr.tr("Search for a city")
    }

    ConnectedRect {
        Layout.fillWidth: true
        implicitHeight: searchRow.implicitHeight + 2 * Tokens.padding.medium

        RowLayout {
            id: searchRow
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            anchors.margins: Tokens.padding.largeIncreased
            spacing: Tokens.spacing.medium

            StyledTextField {
                id: cityInput
                Layout.fillWidth: true
                placeholderText: Tr.tr("Search for a city")
                Accessible.name: placeholderText
                maximumLength: 100
                onAccepted: root.search(text)
                onTextEdited: {
                    ++root.requestId;
                    deadline.stop();
                    root.searching = false;
                    root.places = [];
                    root.status = "";
                }
            }

            TextButton {
                text: Tr.tr("Search")
                enabled: !root.searching && cityInput.text.trim().length >= 2
                onClicked: root.search(cityInput.text)
            }
        }
    }

    StyledText {
        Layout.fillWidth: true
        Layout.leftMargin: Tokens.padding.largeIncreased
        visible: root.status !== ""
        text: root.status
        wrapMode: Text.Wrap
        color: Colours.palette.m3onSurfaceVariant
    }

    Repeater {
        model: root.places

        delegate: TextButton {
            required property var modelData
            Layout.fillWidth: true
            text: [modelData.name, modelData.admin1, modelData.country].filter(Boolean).join(" · ")
                + "  (" + modelData.latitude.toFixed(2) + ", " + modelData.longitude.toFixed(2) + ")"
            label.textFormat: Text.PlainText
            label.elide: Text.ElideRight
            label.width: width - 2 * horizontalPadding
            label.horizontalAlignment: Text.AlignHCenter
            onClicked: {
                Weather.selectLocation(modelData.latitude, modelData.longitude, modelData.name);
                cityInput.clear();
                root.places = [];
                root.status = "";
            }
        }
    }

    ToggleRow {
        last: true
        text: Tr.tr("Show forecast in dashboard")
        checked: GlobalConfig.dashboard.showWeather
        onToggled: GlobalConfig.dashboard.showWeather = checked
    }
}
