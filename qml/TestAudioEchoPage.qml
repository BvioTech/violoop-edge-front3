import QtQuick
import QtQuick.Controls

// edge-front2's lib/pages/test/audio_echo_test_page.dart - two-step flow:
// POST /audio/factory-test/capture?ms=3000 (backend records mic input,
// streams back WAV bytes + X-Saved/X-Capture-Ms/X-Elapsed-Ms response
// headers - confirmed against
// ../../device/server/transports/audio_factory_test_handler.js), then
// POST /audio/factory-test/play-file with the X-Saved path to play it
// back through the speaker. This needs RestClient's response-header
// extension (see src/RestClient.h).
TestPageFrame {
    testId: "audioEcho"
    title: "录放回声测试"
    description: "录制 3 秒环境声，再回放确认麦克风和扬声器都正常。"

    property string statusText: "(未开始)"
    property string lastSavedPath: ""

    // Playback is device-side and may still be running when the operator
    // records a verdict; stop it before the footer advances, same as
    // TestAudioPage.
    onVerdictRecorded: restClient.postJson("/audio/factory-test/stop", "{}")

    Connections {
        target: restClient
        function onRequestSucceeded(path, statusCode, body, rawSize, headers) {
            if (path === "/audio/factory-test/capture?ms=3000") {
                // RestClient canonicalises the header names back to X-Saved /
                // X-Capture-Ms (rawHeaderPairs returns them lowercased).
                lastSavedPath = headers["X-Saved"] || ""
                statusText = "录音完成: " + rawSize + " 字节, 耗时 "
                             + (headers["X-Capture-Ms"] || "?") + "ms, 保存于 " + lastSavedPath
                if (lastSavedPath) {
                    statusText += "，回放中..."
                    restClient.postJson("/audio/factory-test/play-file",
                                        JSON.stringify({path: lastSavedPath}))
                } else {
                    statusText += "（未返回保存路径，无法回放）"
                }
            } else if (path === "/audio/factory-test/play-file") {
                statusText = "回放中: " + lastSavedPath
            }
        }
        function onRequestFailed(path, errorString) {
            if (path === "/audio/factory-test/capture?ms=3000")
                statusText = "录音失败: " + errorString
            else if (path === "/audio/factory-test/play-file")
                statusText = "回放失败: " + errorString
        }
    }

    Column {
        spacing: 16
        DevButton {
            text: "录音 3 秒并回放"
            onClicked: {
                statusText = "录音中..."
                // capture is POST, not GET (confirmed against the backend
                // handler's doc comment).
                restClient.postJson("/audio/factory-test/capture?ms=3000", "{}")
            }
        }
        Text { color: theme.colors.text; font.pixelSize: 32; wrapMode: Text.WordWrap; width: 500; text: statusText }
    }
}
