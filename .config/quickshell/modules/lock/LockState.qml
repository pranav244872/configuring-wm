pragma Singleton
import QtQuick

// Shared session-lock flag so shell surfaces can suppress/refuse actions while locked.
QtObject {
    id: root
    property bool locked: false
}
