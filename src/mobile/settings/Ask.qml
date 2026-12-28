import QtQuick
import Quickshell.Io

// A question to a program: run() it and `answered` has all it said, once.
Process {
    id: root
    property string _out: ""
    property int _code: 0
    property int _left: 0
    signal answered(int code, string out)
    function ask(argv) {
        if (root.running) return false
        root.command = ["sh", "-c", 'command -v "$1" >/dev/null 2>&1 || exit 127; exec "$@"', "sh"].concat(argv)
        root._left = 2
        root.running = true
        return true
    }
    // The end of the output and the end of the process come in either order.
    function _part() { root._left -= 1; if (root._left === 0) root.answered(root._code, root._out) }
    environment: ({ LC_ALL: "C" })
    stdout: StdioCollector { onStreamFinished: { root._out = this.text; root._part() } }
    onExited: code => { root._code = code; root._part() }
}
