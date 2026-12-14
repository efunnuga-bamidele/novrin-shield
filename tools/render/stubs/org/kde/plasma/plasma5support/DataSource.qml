// Stand-in for Plasma5Support's DataSource with the executable engine: nothing is run. Each
// connected source (a command line, `'novrin-shield-net' 'score' #3`) is answered by MockCli.js for the
// state given to the grabber (--state), a moment later, as the real engine does; a command the
// state holds back is never answered, as one still running.
import QtQuick
import "MockCli.js" as MockCli

Item {
    id: source
    property string engine
    property var connectedSources: []
    property var queue: []
    signal newData(string sourceName, var data)

    readonly property string mockState: {
        const args = Qt.application.arguments;
        const i = args.indexOf("--state");
        if (i >= 0 && i + 1 < args.length) return args[i + 1];
        const eq = args.find(a => a.startsWith("--state="));
        return eq ? eq.slice(8) : "idle";
    }

    function connectSource(name) {
        connectedSources = connectedSources.concat([name]);
        queue.push(name);
        answer.start();
    }
    function disconnectSource(name) {
        connectedSources = connectedSources.filter(s => s !== name);
    }

    Timer {
        id: answer
        interval: 10
        onTriggered: {
            const pending = source.queue;
            source.queue = [];
            // null: the command is still running (the running state holds some answers back).
            pending.forEach(name => {
                const data = MockCli.answer(source.mockState, name);
                if (data !== null) source.newData(name, data);
            });
        }
    }
}
