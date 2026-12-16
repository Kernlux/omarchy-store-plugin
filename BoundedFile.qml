import QtQuick
import Quickshell.Io
import "Model.js" as Model

// Reads one file that does not belong to this plugin, with a hard size limit that applies BEFORE any of it enters
// the shell: a small fixed command checks that it is a regular file within the limit for its kind and passes on at
// most that many bytes. Anything else (missing, not a regular file, too large) arrives as failed().
Item {
  id: file

  property string path: ""
  property string kind: ""

  signal loaded(string text)
  signal failed()

  visible: false

  Process {
    id: boundedReadProcess
    command: ["bash", "-c", Model.boundedReadScript(), "omarchy-store", file.path, String(Model.readLimit(file.kind) + 1)]
    running: file.path !== "" && Model.readLimit(file.kind) > 0
    stdout: StdioCollector {
      onStreamFinished: {
        if (text.length > 0 && text.length <= Model.readLimit(file.kind)) file.loaded(text)
        else file.failed()
      }
    }
  }
}
