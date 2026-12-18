cmake_minimum_required(VERSION 3.16)
project(violoop_edge_kiosk_qt LANGUAGES CXX)

set(CMAKE_CXX_STANDARD 17)
set(CMAKE_AUTOMOC ON)

find_package(Qt6 REQUIRED COMPONENTS Core Gui Qml Quick Network Quick3D Test)

qt_add_executable(violoop_edge_kiosk_qt
    main.cpp
    src/ActionCatalog.cpp src/ActionCatalog.h
    src/ClipPlayer.cpp src/ClipPlayer.h
    src/CommitmentStore.cpp src/CommitmentStore.h
    src/HomeFeedStore.cpp src/HomeFeedStore.h
    src/HomeStore.cpp src/HomeStore.h
    src/JournalLog.cpp src/JournalLog.h
    src/LocaleStore.cpp src/LocaleStore.h
    src/MascotDirector.cpp src/MascotDirector.h
    src/MascotInputs.cpp src/MascotInputs.h
    src/NavController.cpp src/NavController.h
    src/RestClient.cpp src/RestClient.h
    src/ScreenOverlay.cpp src/ScreenOverlay.h
    src/Screenshot.cpp src/Screenshot.h
    src/SseClient.cpp src/SseClient.h
    src/StatusStore.cpp src/StatusStore.h
    src/StressStore.cpp src/StressStore.h
    src/TestVerdictStore.cpp src/TestVerdictStore.h
    src/StateDir.cpp src/StateDir.h
    src/SystemStats.cpp src/SystemStats.h
    src/TaskSessionStore.cpp src/TaskSessionStore.h
    src/PerfRecorder.cpp src/PerfRecorder.h
    src/PromptStore.cpp src/PromptStore.h
    src/UnixSignalWatcher.cpp src/UnixSignalWatcher.h
    src/UpgradeStore.cpp src/UpgradeStore.h
    src/ListeningWaveItem.cpp src/ListeningWaveItem.h
    src/VoiceCallStore.cpp src/VoiceCallStore.h
    src/WallPhoneCordItem.cpp src/WallPhoneCordItem.h
)

qt_add_qml_module(violoop_edge_kiosk_qt
    URI EdgeFrontQt
    VERSION 1.0
    QML_FILES
        qml/AppShell.qml
        qml/DesignTokens.qml
        qml/L10n.qml
        qml/AppHeader.qml
        qml/BackArrowButton.qml
        qml/DevPage.qml
        qml/DevButton.qml
        qml/DevSlider.qml
        qml/NavCard.qml
        qml/StatusPill.qml
        qml/StatusGlyph.qml
        qml/DevicePill.qml
        qml/PillButton.qml
        qml/GlowTab.qml
        qml/CornerTag.qml
        qml/DatePill.qml
        qml/TaskCard.qml
        qml/AgentTaskCard.qml
        qml/SignalGlyph.qml
        qml/TaskStagePage.qml
        qml/CommitmentPage.qml
        qml/HiddenTapTarget.qml
        qml/ArcGlowBackdrop.qml
        qml/StatusDot.qml
        qml/TestPageFrame.qml
        qml/ActionCard.qml
        qml/WifiScanList.qml
        qml/HomePage.qml
        qml/ScheduleNoticeOverlay.qml
        qml/MascotScene.qml
        qml/WallPhoneMotion.qml
        qml/PerfOverlay.qml
        qml/DevMenuPage.qml
        qml/DevDesignPage.qml
        qml/PromptLayer.qml
        qml/AuthorizationDrawer.qml
        qml/PromptDrawer.qml
        qml/PromptPreviewPage.qml
        qml/PromptAttachments.qml
        qml/PromptAttachmentCard.qml
        qml/PromptSummaryPill.qml
        qml/PromptActionButton.qml
        qml/PromptGlyph.qml
        qml/TestLandingPage.qml
        qml/TestDefinitions.js
        qml/TestDeviceInfoPage.qml
        qml/TestMemoryInfoPage.qml
        qml/TestSnInfoPage.qml
        qml/TestDisplayPage.qml
        qml/TestTouchPage.qml
        qml/TestBacklightPage.qml
        qml/TestFanPage.qml
        qml/TestLightPage.qml
        qml/TestAudioPage.qml
        qml/TestAudioEchoPage.qml
        qml/TestMcuPingPage.qml
        qml/TestButtonPage.qml
        qml/TestWifiPage.qml
        qml/TestBluetoothPage.qml
        qml/TestPowerPage.qml
        qml/TestUsbInputPage.qml
        qml/TestHdmiPage.qml
        qml/TestComputeCardPage.qml
        qml/TestLlmModelPage.qml
        qml/TestStressPage.qml
        qml/DebugPage.qml
        qml/DebugTouchPage.qml
        qml/DebugWifiPage.qml
        qml/VersionPage.qml
    RESOURCES
        # What the mascot model's clips are for, read by main.cpp for
        # src/MascotDirector (format: src/ActionCatalog.h).
        assets/away/actions.json
        # The designer's scene resources for qml/HomePage.qml, as shipped
        # in their package's qt/ folder: the environment light probe, the
        # face's own probe, the panorama the visor glass reflects, and the
        # glass shader, and the shader pair that draws the floor.
        assets/away/visor-studio.hdr
        assets/away/display-studio.hdr
        assets/away/optical-studio.hdr
        assets/away/canopy.frag
        assets/away/ground.vert
        assets/away/ground.frag
)

# The mascot model is deliberately NOT in RESOURCES above: it is BvioTech's
# proprietary asset, not under this program's GPL license (see
# packaging/debian/copyright), so it stays a file of its own that the
# program reads at run time instead of becoming part of the executable.
# main.cpp looks for it at assets/away/ beside the executable; this puts a
# copy there in the build directory, and scripts/build-deb.sh installs it
# the same way. Tracked via git-lfs (see .gitattributes).
# A git-lfs checkout without the LFS content leaves a small text pointer
# in the model's place. Copied as it is, that builds and starts fine and
# only shows as a mascot that fails to load, so stop here instead: a
# binary glTF file starts with the four bytes "glTF".
file(READ assets/away/VIO_DesktopPet.glb MASCOT_MODEL_MAGIC LIMIT 4 HEX)
if(NOT MASCOT_MODEL_MAGIC STREQUAL "676c5446")
    message(FATAL_ERROR
        "assets/away/VIO_DesktopPet.glb is not a binary glTF file - "
        "git-lfs content not fetched? (try `git lfs pull`)")
endif()
configure_file(assets/away/VIO_DesktopPet.glb assets/away/VIO_DesktopPet.glb COPYONLY)

# The home carousel artwork is BvioTech's proprietary design asset, so it
# is kept out of the GPL binary for the same reason as the mascot model:
# copied beside the binary for development builds, and installed beside it
# by scripts/build-deb.sh for the package. main.cpp passes the file URLs
# to QML.
file(COPY ${CMAKE_CURRENT_SOURCE_DIR}/assets/home
     DESTINATION ${CMAKE_CURRENT_BINARY_DIR}/assets)

# The global prompt artwork (two hero images and the peeking mascot) is the
# same kind of proprietary design asset, so it follows the same rule: beside
# the binary, never inside the GPL executable.
file(COPY ${CMAKE_CURRENT_SOURCE_DIR}/assets/prompt
     DESTINATION ${CMAKE_CURRENT_BINARY_DIR}/assets)

# Full-screen wall-phone call assets (base plate and 3D detachable receiver):
# proprietary BvioTech assets, kept beside the binary. configure_file tracks
# input changes across incremental builds.
file(READ assets/call/wall-phone-receiver.glb WALL_RECEIVER_MAGIC LIMIT 4 HEX)
if(NOT WALL_RECEIVER_MAGIC STREQUAL "676c5446")
    message(FATAL_ERROR "assets/call/wall-phone-receiver.glb is not a binary glTF file")
endif()
configure_file(assets/call/wall-visortech-base.png assets/call/wall-visortech-base.png COPYONLY)
configure_file(assets/call/wall-phone-shortcut.png assets/call/wall-phone-shortcut.png COPYONLY)
configure_file(assets/call/wall-phone-shortcut-active.png assets/call/wall-phone-shortcut-active.png COPYONLY)
configure_file(assets/call/wall-phone-receiver.glb assets/call/wall-phone-receiver.glb COPYONLY)

target_link_libraries(violoop_edge_kiosk_qt PRIVATE
    Qt6::Core Qt6::Gui Qt6::Qml Qt6::Quick Qt6::Network Qt6::Quick3D
)

# Unit tests: `ctest --test-dir build`. Only what needs neither a screen
# nor Quick3D is tested this way; the pages are covered by the offscreen
# smoke test (README.md).
enable_testing()
qt_add_executable(test_mascot_director
    tests/test_mascot_director.cpp
    src/ActionCatalog.cpp src/ActionCatalog.h
    src/MascotDirector.cpp src/MascotDirector.h
)
target_link_libraries(test_mascot_director PRIVATE Qt6::Core Qt6::Test)
add_test(NAME mascot_director COMMAND test_mascot_director)

qt_add_executable(test_mascot_inputs
    tests/test_mascot_inputs.cpp
    src/ActionCatalog.cpp src/ActionCatalog.h
    src/MascotDirector.cpp src/MascotDirector.h
    src/MascotInputs.cpp src/MascotInputs.h
)
target_link_libraries(test_mascot_inputs PRIVATE Qt6::Core Qt6::Test)
add_test(NAME mascot_inputs COMMAND test_mascot_inputs)

qt_add_executable(test_prompt_store
    tests/test_prompt_store.cpp
    src/PromptStore.cpp src/PromptStore.h
)
target_link_libraries(test_prompt_store PRIVATE Qt6::Core Qt6::Test)
add_test(NAME prompt_store COMMAND test_prompt_store)

qt_add_executable(test_voice_call_store
    tests/test_voice_call_store.cpp
    src/VoiceCallStore.cpp src/VoiceCallStore.h
)
target_link_libraries(test_voice_call_store PRIVATE Qt6::Core Qt6::Test)
add_test(NAME voice_call_store COMMAND test_voice_call_store)

qt_add_executable(test_locale_store
    tests/test_locale_store.cpp
    src/LocaleStore.cpp src/LocaleStore.h
)
target_link_libraries(test_locale_store PRIVATE Qt6::Core Qt6::Test)
add_test(NAME locale_store COMMAND test_locale_store)

qt_add_executable(test_stress_store
    tests/test_stress_store.cpp
    src/StressStore.cpp src/StressStore.h
)
target_link_libraries(test_stress_store PRIVATE Qt6::Core Qt6::Test)
add_test(NAME stress_store COMMAND test_stress_store)

qt_add_executable(test_task_session_store
    tests/test_task_session_store.cpp
    src/TaskSessionStore.cpp src/TaskSessionStore.h
)
target_link_libraries(test_task_session_store PRIVATE Qt6::Core Qt6::Test)
add_test(NAME task_session_store COMMAND test_task_session_store)

qt_add_executable(test_commitment_store
    tests/test_commitment_store.cpp
    src/CommitmentStore.cpp src/CommitmentStore.h
)
target_link_libraries(test_commitment_store PRIVATE Qt6::Core Qt6::Test)
add_test(NAME commitment_store COMMAND test_commitment_store)

qt_add_executable(test_home_feed_store
    tests/test_home_feed_store.cpp
    src/HomeFeedStore.cpp src/HomeFeedStore.h
)
target_link_libraries(test_home_feed_store PRIVATE Qt6::Core Qt6::Test)
add_test(NAME home_feed_store COMMAND test_home_feed_store)
