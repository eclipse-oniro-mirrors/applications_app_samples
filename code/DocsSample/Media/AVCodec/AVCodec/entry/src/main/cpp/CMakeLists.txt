# the minimum version of CMake.
cmake_minimum_required(VERSION 3.4.1)
project(videoCodecSample)

set(CMAKE_CXX_STANDARD 17)
set(NATIVERENDER_ROOT_PATH ${CMAKE_CURRENT_SOURCE_DIR})
add_definitions(-DOHOS_PLATFORM)
option(AVCODEC_SAMPLE_ENABLE_SMART_FLUENCY "Enable smart fluency video decoding" ON)
option(AVCODEC_SAMPLE_ENABLE_DECODER_RECLAIM "Register video decoder resource reclaim notifications" ON)
option(AVCODEC_SAMPLE_ENABLE_TEMPORAL_LAYER_ID "Read temporal layer ID from encoded video output" ON)

# Keep the official native-library suffix in one place without duplicating it in the list below.
string(CONCAT NATIVE_LIBRARY_SUFFIX n d k)

include_directories(${NATIVERENDER_ROOT_PATH}
                    ${NATIVERENDER_ROOT_PATH}/capabilities/include
                    ${NATIVERENDER_ROOT_PATH}/common
                    ${NATIVERENDER_ROOT_PATH}/common/dfx/error
                    ${NATIVERENDER_ROOT_PATH}/common/dfx/log
                    ${NATIVERENDER_ROOT_PATH}/render/include
                    ${NATIVERENDER_ROOT_PATH}/sample/player
                    ${NATIVERENDER_ROOT_PATH}/sample/player/core
                    ${NATIVERENDER_ROOT_PATH}/sample/player/sync
                    ${NATIVERENDER_ROOT_PATH}/sample/player/napi
)

set(BASE_LIBRARY
    libace_napi.z.so
    libEGL.so
    libGLESv3.so
    libvulkan.so
    libace_${NATIVE_LIBRARY_SUFFIX}.z.so
    libuv.so
    libhilog_${NATIVE_LIBRARY_SUFFIX}.z.so
    libnative_media_codecbase.so
    libnative_media_core.so
    libnative_media_vdec.so
    libnative_window.so
    libnative_buffer.so
    libnative_fence.so
    libnative_image.so
    libnative_media_venc.so
    libnative_media_acodec.so
    libnative_media_avdemuxer.so
    libnative_media_avsource.so
    libnative_media_avmuxer.so
    libohaudio.so
    libnative_drm.so
    libnative_media_avcencinfo.so
)
add_library(player SHARED sample/player/napi/PlayerNative.cpp
                          sample/player/napi/DeviceCodecCapabilityNative.cpp
                          sample/player/napi/PlayerAsyncSeek.cpp
                          sample/player/napi/PlayerSeekPreview.cpp
                          sample/player/napi/PlayerStartup.cpp
                          sample/player/napi/PlayerNapiParser.cpp
                          sample/player/napi/PlayerControlParser.cpp
                          sample/player/napi/PlayerNapiSerializer.cpp
                          sample/player/core/Player.cpp
                          sample/player/core/PlayerLifecycle.cpp
                          sample/player/core/PlayerRelease.cpp
                          sample/player/core/PlayerSeek.cpp
                          sample/player/sync/PlayerStateMachine.cpp
                          sample/player/sync/PlaybackClock.cpp
                          sample/player/sync/PlaybackDiagnostics.cpp
                          sample/player/sync/AvSyncController.cpp
                          sample/player/sync/SeekController.cpp
                          sample/player/output/pipeline/VideoPipeline.cpp
                          sample/player/output/audio/AudioOutputPump.cpp
                          sample/player/output/audio/PlayerAudioOutput.cpp
                          sample/player/output/video/PlayerVideoPresentation.cpp
                          sample/player/output/video/PlayerVideoOutput.cpp
                          sample/player/output/video/SeekPreviewFrame.cpp
                          sample/player/output/video/renderer/BufferRenderer.cpp
                          sample/player/output/video/renderer/HdrMetadataHelper.cpp
                          sample/player/output/video/gpu/VideoFrameConverter.cpp
                          sample/player/output/video/gpu/VideoPresentationGeometry.cpp
                          sample/player/output/video/gpu/VulkanVideoSurfaceOutput.cpp
                          sample/player/output/video/gpu/OpenGLVideoSink.cpp
                          sample/player/output/video/gpu/VulkanVideoSink.cpp
                          capabilities/demuxer.cpp
                          capabilities/AviAudioTiming.cpp
                          capabilities/ElementaryVideoStream.cpp
                          capabilities/AnnexBVideoStream.cpp
                          capabilities/Mpeg2ElementaryStream.cpp
                          capabilities/Mpeg4ElementaryStream.cpp
                          capabilities/codec_capability.cpp
                          capabilities/AvcDecoderProfile.cpp
                          capabilities/video_decoder.cpp
                          capabilities/audio_decoder.cpp
                          render/plugin_render.cpp
                          render/plugin_manager.cpp
                          common/CleanupProgressNapi.cpp
                          common/SessionReport.cpp
                          common/sample_callback.cpp
)

add_library(recorder SHARED sample/recorder/napi/RecorderNative.cpp
                            sample/recorder/napi/RecorderOptionsParser.cpp
                            sample/recorder/core/Recorder.cpp
                            sample/recorder/core/RecorderRelease.cpp
                            sample/recorder/core/RecorderVideoSession.cpp
                            sample/recorder/input/video/RecorderVideoInput.cpp
                            sample/recorder/input/video/RecorderFrameReceiver.cpp
                            sample/recorder/input/video/RecorderFrameCopy.cpp
                            sample/recorder/input/video/RecorderFrameEffects.cpp
                            sample/recorder/output/audio/RecorderAudio.cpp
                            sample/recorder/output/video/RecorderVideoOutput.cpp
                            sample/recorder/output/video/RecorderSecondaryOutput.cpp
                            sample/recorder/diagnostics/RecorderDiagnostics.cpp
                            capabilities/muxer.cpp
                            capabilities/codec_capability.cpp
                            capabilities/video_encoder.cpp
                            capabilities/audio_capturer.cpp
                            capabilities/audio_encoder.cpp
                            common/CleanupProgressNapi.cpp
                            common/SessionReport.cpp
                            common/sample_callback.cpp
)

if(AVCODEC_SAMPLE_ENABLE_SMART_FLUENCY)
    target_compile_definitions(player PRIVATE AVCODEC_SAMPLE_ENABLE_SMART_FLUENCY)
endif()

if(AVCODEC_SAMPLE_ENABLE_TEMPORAL_LAYER_ID)
    target_compile_definitions(recorder PRIVATE AVCODEC_SAMPLE_ENABLE_TEMPORAL_LAYER_ID)
endif()

if(AVCODEC_SAMPLE_ENABLE_DECODER_RECLAIM)
    target_compile_definitions(player PRIVATE AVCODEC_SAMPLE_ENABLE_DECODER_RECLAIM)
endif()

target_link_libraries(player PUBLIC ${BASE_LIBRARY})

# [Start Muxer::TargetLinkLibraries]
target_link_libraries(recorder PUBLIC libnative_media_avmuxer.so)
target_link_libraries(recorder PUBLIC libnative_media_core.so)
# [End Muxer::TargetLinkLibraries]
# [Start Demuxer::TargetLinkLibraries]
target_link_libraries(player PUBLIC libnative_media_codecbase.so)
target_link_libraries(player PUBLIC libnative_media_avdemuxer.so)
target_link_libraries(player PUBLIC libnative_media_avsource.so)
target_link_libraries(player PUBLIC libnative_media_core.so)
# [End Demuxer::TargetLinkLibraries]

target_link_libraries(recorder PUBLIC ${BASE_LIBRARY} libimage_receiver.so libohimage.so)

add_library(transcoder SHARED sample/transcoder/napi/TranscoderNative.cpp
                              sample/transcoder/core/TranscodeJob.cpp
                              sample/transcoder/core/TranscodeInitialization.cpp
                              sample/transcoder/core/TranscodeFramePipeline.cpp
                              sample/transcoder/core/TranscodeFinalization.cpp
                              sample/transcoder/core/TranscodeInspection.cpp
                              sample/transcoder/core/TranscodeTimeRange.cpp
                              sample/transcoder/core/TranscodeOperations.cpp
                              sample/transcoder/codec/TranscodeCodecCallbacks.cpp
                              sample/transcoder/codec/TranscodeCodecIO.cpp
                              sample/transcoder/process/audio/TranscodeAudioPipeline.cpp
                              sample/transcoder/process/video/TranscodeFrameProcessor.cpp
                              sample/transcoder/process/video/gpu/TranscodeGpuProcessor.cpp
                              sample/transcoder/output/TranscodeOutputValidation.cpp
                              sample/transcoder/output/TranscodeSampleValidator.cpp
                              sample/transcoder/napi/MediaInspectionNative.cpp
                              common/graphics/EglWindowContext.cpp)
target_link_libraries(transcoder PUBLIC ${BASE_LIBRARY})
