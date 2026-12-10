#include "api/audio/audio_device.h"
#include "api/environment/environment.h"
#include "sdk/objc/native/api/audio_device_module.h"

namespace webrtc {

// Defined in tgcalls/tgcalls/platform/darwin/iOS/tgcalls_audio_device_module_ios.mm.
scoped_refptr<AudioDeviceModule> CreateAudioDeviceModule(bool bypass_voice_processing);

// RTCPeerConnectionFactory, compiled by the Nicegram Calls block of third-party/webrtc/BUILD for NGUtils'
// WebRtcBridge, asks the SDK for its default audio device module. At M123 the SDK asked for the one-argument
// CreateAudioDeviceModule above, so the bridge ran on tgcalls' module; M159 asks for this form, which nothing
// defines.
scoped_refptr<AudioDeviceModule> CreateAudioDeviceModule(const Environment&, bool bypass_voice_processing) {
    return CreateAudioDeviceModule(bypass_voice_processing);
}

}  // namespace webrtc
