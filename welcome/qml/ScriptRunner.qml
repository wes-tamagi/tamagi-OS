// Runs the screenshot test script (TAMAGI_WELCOME_SCRIPT, see
// src/script_qobject.rs) against a window: inert when no script is set.
import QtQuick
import org.tamagi.welcome

Timer {
    id: runner
    // The window: needs act(name, value) and its root item to search.
    required property var window
    property bool busy: false
    interval: 250
    repeat: true
    running: TestScript.active

    function find(item, name) {
        if (!item)
            return null;
        if (item.objectName === name)
            return item;
        const kids = item.children || [];
        for (let i = 0; i < kids.length; ++i) {
            const found = find(kids[i], name);
            if (found)
                return found;
        }
        return null;
    }

    onTriggered: {
        if (busy)
            return;
        const line = TestScript.nextLine();
        if (line === "") {
            running = false;
            TestScript.log("script: end");
            return;
        }
        const space = line.indexOf(" ");
        const command = space < 0 ? line : line.slice(0, space);
        const rest = space < 0 ? "" : line.slice(space + 1);
        if (command === "act") {
            const s2 = rest.indexOf(" ");
            window.act(s2 < 0 ? rest : rest.slice(0, s2), s2 < 0 ? "" : rest.slice(s2 + 1));
        } else if (command === "type") {
            const s2 = rest.indexOf(" ");
            const name = s2 < 0 ? rest : rest.slice(0, s2);
            const text = s2 < 0 ? "" : rest.slice(s2 + 1);
            const field = find(window.contentItem.parent, name);
            if (!field) {
                TestScript.log("script: no field " + name);
                return;
            }
            field.text = text;
            window.act(name, text);
        } else if (command === "click") {
            const button = find(window.contentItem.parent, rest);
            if (!button) {
                TestScript.log("script: nothing to click named " + rest);
                return;
            }
            button.click();
        } else if (command === "shot") {
            busy = true;
            const path = TestScript.shotsDir + "/" + rest + ".png";
            window.pageStack.grabToImage(function (result) {
                result.saveToFile(path);
                TestScript.log("  " + rest + ".png");
                runner.busy = false;
            });
        } else if (command === "wait") {
            busy = true;
            waiter.interval = parseInt(rest) || 500;
            waiter.start();
        } else if (command === "size") {
            const wh = rest.split(" ");
            window.width = parseInt(wh[0]);
            window.height = parseInt(wh[1]);
        } else if (command === "state") {
            TestScript.log("state " + JSON.stringify(rest === "" ? window.s : window.s[rest]));
        } else if (command === "quit") {
            Qt.quit();
        } else {
            TestScript.log("script: unknown command " + line);
        }
    }

    property Timer waiter: Timer {
        repeat: false
        onTriggered: runner.busy = false
    }
}
