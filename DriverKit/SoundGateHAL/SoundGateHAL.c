#include <CoreAudio/AudioServerPlugIn.h>
#include <CoreAudio/AudioHardware.h>
#include <CoreFoundation/CoreFoundation.h>
#include <mach/mach_time.h>
#include <string.h>

#define kSoundGateDeviceObjectID 2
#define kSoundGateStreamObjectID 3

/*
    This build exposes the SoundGate virtual output device only.

    Per-app routing and volume require a second layer that is not implemented here yet:
    - cache AudioServerPlugInClientInfo by client ID in AddDeviceClient()
    - expose an IPC channel from the SwiftUI app to the HAL process
    - apply per-client gain/routing during IO callbacks

    Until that exists, the app must not claim route or volume changes affect system audio.
*/

static UInt32 gRefCount = 1;
static AudioServerPlugInHostRef gHost = NULL;
static UInt64 gSampleTime = 0;
static UInt64 gHostTime = 0;
static UInt64 gSeed = 1;

static HRESULT SoundGate_QueryInterface(void* inDriver, REFIID inUUID, LPVOID* outInterface);
static ULONG SoundGate_AddRef(void* inDriver);
static ULONG SoundGate_Release(void* inDriver);
static OSStatus SoundGate_Initialize(AudioServerPlugInDriverRef inDriver, AudioServerPlugInHostRef inHost);
static OSStatus SoundGate_CreateDevice(AudioServerPlugInDriverRef inDriver, CFDictionaryRef inDescription, const AudioServerPlugInClientInfo* inClientInfo, AudioObjectID* outDeviceObjectID);
static OSStatus SoundGate_DestroyDevice(AudioServerPlugInDriverRef inDriver, AudioObjectID inDeviceObjectID);
static OSStatus SoundGate_AddDeviceClient(AudioServerPlugInDriverRef inDriver, AudioObjectID inDeviceObjectID, const AudioServerPlugInClientInfo* inClientInfo);
static OSStatus SoundGate_RemoveDeviceClient(AudioServerPlugInDriverRef inDriver, AudioObjectID inDeviceObjectID, const AudioServerPlugInClientInfo* inClientInfo);
static OSStatus SoundGate_PerformDeviceConfigurationChange(AudioServerPlugInDriverRef inDriver, AudioObjectID inDeviceObjectID, UInt64 inChangeAction, void* inChangeInfo);
static OSStatus SoundGate_AbortDeviceConfigurationChange(AudioServerPlugInDriverRef inDriver, AudioObjectID inDeviceObjectID, UInt64 inChangeAction, void* inChangeInfo);
static Boolean SoundGate_HasProperty(AudioServerPlugInDriverRef inDriver, AudioObjectID inObjectID, pid_t inClientProcessID, const AudioObjectPropertyAddress* inAddress);
static OSStatus SoundGate_IsPropertySettable(AudioServerPlugInDriverRef inDriver, AudioObjectID inObjectID, pid_t inClientProcessID, const AudioObjectPropertyAddress* inAddress, Boolean* outIsSettable);
static OSStatus SoundGate_GetPropertyDataSize(AudioServerPlugInDriverRef inDriver, AudioObjectID inObjectID, pid_t inClientProcessID, const AudioObjectPropertyAddress* inAddress, UInt32 inQualifierDataSize, const void* inQualifierData, UInt32* outDataSize);
static OSStatus SoundGate_GetPropertyData(AudioServerPlugInDriverRef inDriver, AudioObjectID inObjectID, pid_t inClientProcessID, const AudioObjectPropertyAddress* inAddress, UInt32 inQualifierDataSize, const void* inQualifierData, UInt32 inDataSize, UInt32* outDataSize, void* outData);
static OSStatus SoundGate_SetPropertyData(AudioServerPlugInDriverRef inDriver, AudioObjectID inObjectID, pid_t inClientProcessID, const AudioObjectPropertyAddress* inAddress, UInt32 inQualifierDataSize, const void* inQualifierData, UInt32 inDataSize, const void* inData);
static OSStatus SoundGate_StartIO(AudioServerPlugInDriverRef inDriver, AudioObjectID inDeviceObjectID, UInt32 inClientID);
static OSStatus SoundGate_StopIO(AudioServerPlugInDriverRef inDriver, AudioObjectID inDeviceObjectID, UInt32 inClientID);
static OSStatus SoundGate_GetZeroTimeStamp(AudioServerPlugInDriverRef inDriver, AudioObjectID inDeviceObjectID, UInt32 inClientID, Float64* outSampleTime, UInt64* outHostTime, UInt64* outSeed);
static OSStatus SoundGate_WillDoIOOperation(AudioServerPlugInDriverRef inDriver, AudioObjectID inDeviceObjectID, UInt32 inClientID, UInt32 inOperationID, Boolean* outWillDo, Boolean* outWillDoInPlace);
static OSStatus SoundGate_BeginIOOperation(AudioServerPlugInDriverRef inDriver, AudioObjectID inDeviceObjectID, UInt32 inClientID, UInt32 inOperationID, UInt32 inIOBufferFrameSize, const AudioServerPlugInIOCycleInfo* inIOCycleInfo);
static OSStatus SoundGate_DoIOOperation(AudioServerPlugInDriverRef inDriver, AudioObjectID inDeviceObjectID, AudioObjectID inStreamObjectID, UInt32 inClientID, UInt32 inOperationID, UInt32 inIOBufferFrameSize, const AudioServerPlugInIOCycleInfo* inIOCycleInfo, void* ioMainBuffer, void* ioSecondaryBuffer);
static OSStatus SoundGate_EndIOOperation(AudioServerPlugInDriverRef inDriver, AudioObjectID inDeviceObjectID, UInt32 inClientID, UInt32 inOperationID, UInt32 inIOBufferFrameSize, const AudioServerPlugInIOCycleInfo* inIOCycleInfo);

static AudioServerPlugInDriverInterface gDriverInterface = {
    NULL,
    SoundGate_QueryInterface,
    SoundGate_AddRef,
    SoundGate_Release,
    SoundGate_Initialize,
    SoundGate_CreateDevice,
    SoundGate_DestroyDevice,
    SoundGate_AddDeviceClient,
    SoundGate_RemoveDeviceClient,
    SoundGate_PerformDeviceConfigurationChange,
    SoundGate_AbortDeviceConfigurationChange,
    SoundGate_HasProperty,
    SoundGate_IsPropertySettable,
    SoundGate_GetPropertyDataSize,
    SoundGate_GetPropertyData,
    SoundGate_SetPropertyData,
    SoundGate_StartIO,
    SoundGate_StopIO,
    SoundGate_GetZeroTimeStamp,
    SoundGate_WillDoIOOperation,
    SoundGate_BeginIOOperation,
    SoundGate_DoIOOperation,
    SoundGate_EndIOOperation
};

static AudioServerPlugInDriverInterface* gDriverInterfacePtr = &gDriverInterface;
static AudioServerPlugInDriverRef gDriverRef = &gDriverInterfacePtr;

void* SoundGate_CreateAudioServerPlugIn(CFAllocatorRef allocator, CFUUIDRef requestedTypeUUID) {
    if (CFEqual(requestedTypeUUID, kAudioServerPlugInTypeUUID)) {
        SoundGate_AddRef(gDriverRef);
        return gDriverRef;
    }
    return NULL;
}

static HRESULT SoundGate_QueryInterface(void* inDriver, REFIID inUUID, LPVOID* outInterface) {
    CFUUIDRef uuid = CFUUIDCreateFromUUIDBytes(NULL, inUUID);
    Boolean isSupported = CFEqual(uuid, IUnknownUUID) || CFEqual(uuid, kAudioServerPlugInDriverInterfaceUUID);
    CFRelease(uuid);

    if (isSupported) {
        SoundGate_AddRef(inDriver);
        *outInterface = gDriverRef;
        return 0;
    }

    *outInterface = NULL;
    return E_NOINTERFACE;
}

static ULONG SoundGate_AddRef(void* inDriver) {
    return ++gRefCount;
}

static ULONG SoundGate_Release(void* inDriver) {
    if (gRefCount > 0) {
        --gRefCount;
    }
    return gRefCount;
}

static OSStatus SoundGate_Initialize(AudioServerPlugInDriverRef inDriver, AudioServerPlugInHostRef inHost) {
    gHost = inHost;
    return noErr;
}

static OSStatus SoundGate_CreateDevice(AudioServerPlugInDriverRef inDriver, CFDictionaryRef inDescription, const AudioServerPlugInClientInfo* inClientInfo, AudioObjectID* outDeviceObjectID) {
    *outDeviceObjectID = kSoundGateDeviceObjectID;
    return noErr;
}

static OSStatus SoundGate_DestroyDevice(AudioServerPlugInDriverRef inDriver, AudioObjectID inDeviceObjectID) { return noErr; }
static OSStatus SoundGate_AddDeviceClient(AudioServerPlugInDriverRef inDriver, AudioObjectID inDeviceObjectID, const AudioServerPlugInClientInfo* inClientInfo) { return noErr; }
static OSStatus SoundGate_RemoveDeviceClient(AudioServerPlugInDriverRef inDriver, AudioObjectID inDeviceObjectID, const AudioServerPlugInClientInfo* inClientInfo) { return noErr; }
static OSStatus SoundGate_PerformDeviceConfigurationChange(AudioServerPlugInDriverRef inDriver, AudioObjectID inDeviceObjectID, UInt64 inChangeAction, void* inChangeInfo) { return noErr; }
static OSStatus SoundGate_AbortDeviceConfigurationChange(AudioServerPlugInDriverRef inDriver, AudioObjectID inDeviceObjectID, UInt64 inChangeAction, void* inChangeInfo) { return noErr; }

static Boolean SoundGate_HasProperty(AudioServerPlugInDriverRef inDriver, AudioObjectID inObjectID, pid_t inClientProcessID, const AudioObjectPropertyAddress* inAddress) {
    switch (inAddress->mSelector) {
        case kAudioObjectPropertyName:
        case kAudioObjectPropertyManufacturer:
        case kAudioObjectPropertyOwnedObjects:
        case kAudioObjectPropertyClass:
        case kAudioObjectPropertyBaseClass:
        case kAudioDevicePropertyDeviceUID:
        case kAudioDevicePropertyModelUID:
        case kAudioDevicePropertyNominalSampleRate:
        case kAudioDevicePropertyAvailableNominalSampleRates:
        case kAudioDevicePropertyStreamConfiguration:
        case kAudioDevicePropertyDeviceIsAlive:
        case kAudioDevicePropertyDeviceIsRunning:
        case kAudioDevicePropertyZeroTimeStampPeriod:
        case kAudioStreamPropertyVirtualFormat:
        case kAudioStreamPropertyAvailableVirtualFormats:
            return true;
        default:
            return false;
    }
}

static OSStatus SoundGate_IsPropertySettable(AudioServerPlugInDriverRef inDriver, AudioObjectID inObjectID, pid_t inClientProcessID, const AudioObjectPropertyAddress* inAddress, Boolean* outIsSettable) {
    *outIsSettable = false;
    return noErr;
}

static OSStatus SoundGate_GetPropertyDataSize(AudioServerPlugInDriverRef inDriver, AudioObjectID inObjectID, pid_t inClientProcessID, const AudioObjectPropertyAddress* inAddress, UInt32 inQualifierDataSize, const void* inQualifierData, UInt32* outDataSize) {
    switch (inAddress->mSelector) {
        case kAudioObjectPropertyName:
        case kAudioObjectPropertyManufacturer:
        case kAudioDevicePropertyDeviceUID:
        case kAudioDevicePropertyModelUID:
            *outDataSize = sizeof(CFStringRef);
            return noErr;
        case kAudioObjectPropertyOwnedObjects:
            *outDataSize = (inObjectID == kAudioObjectPlugInObject) ? sizeof(AudioObjectID) : sizeof(AudioObjectID);
            return noErr;
        case kAudioObjectPropertyClass:
        case kAudioObjectPropertyBaseClass:
        case kAudioDevicePropertyDeviceIsAlive:
        case kAudioDevicePropertyDeviceIsRunning:
        case kAudioDevicePropertyZeroTimeStampPeriod:
            *outDataSize = sizeof(UInt32);
            return noErr;
        case kAudioDevicePropertyNominalSampleRate:
            *outDataSize = sizeof(Float64);
            return noErr;
        case kAudioDevicePropertyAvailableNominalSampleRates:
            *outDataSize = sizeof(AudioValueRange);
            return noErr;
        case kAudioDevicePropertyStreamConfiguration:
            *outDataSize = sizeof(AudioBufferList) + sizeof(AudioBuffer);
            return noErr;
        case kAudioStreamPropertyVirtualFormat:
            *outDataSize = sizeof(AudioStreamBasicDescription);
            return noErr;
        case kAudioStreamPropertyAvailableVirtualFormats:
            *outDataSize = sizeof(AudioStreamRangedDescription);
            return noErr;
        default:
            return kAudioHardwareUnknownPropertyError;
    }
}

static AudioStreamBasicDescription SoundGate_Format(void) {
    AudioStreamBasicDescription format;
    memset(&format, 0, sizeof(format));
    format.mSampleRate = 48000.0;
    format.mFormatID = kAudioFormatLinearPCM;
    format.mFormatFlags = kAudioFormatFlagIsFloat | kAudioFormatFlagIsPacked | kAudioFormatFlagsNativeEndian;
    format.mBytesPerPacket = 8;
    format.mFramesPerPacket = 1;
    format.mBytesPerFrame = 8;
    format.mChannelsPerFrame = 2;
    format.mBitsPerChannel = 32;
    return format;
}

static OSStatus SoundGate_GetPropertyData(AudioServerPlugInDriverRef inDriver, AudioObjectID inObjectID, pid_t inClientProcessID, const AudioObjectPropertyAddress* inAddress, UInt32 inQualifierDataSize, const void* inQualifierData, UInt32 inDataSize, UInt32* outDataSize, void* outData) {
    switch (inAddress->mSelector) {
        case kAudioObjectPropertyName: {
            CFStringRef value = (inObjectID == kAudioObjectPlugInObject) ? CFSTR("SoundGate HAL") : CFSTR("SoundGate Virtual Output");
            *(CFStringRef*)outData = CFRetain(value);
            *outDataSize = sizeof(CFStringRef);
            return noErr;
        }
        case kAudioObjectPropertyManufacturer: {
            *(CFStringRef*)outData = CFRetain(CFSTR("SoundGate"));
            *outDataSize = sizeof(CFStringRef);
            return noErr;
        }
        case kAudioDevicePropertyDeviceUID: {
            *(CFStringRef*)outData = CFRetain(CFSTR("com.soundgate.virtual-output"));
            *outDataSize = sizeof(CFStringRef);
            return noErr;
        }
        case kAudioDevicePropertyModelUID: {
            *(CFStringRef*)outData = CFRetain(CFSTR("com.soundgate.model.virtual-output"));
            *outDataSize = sizeof(CFStringRef);
            return noErr;
        }
        case kAudioObjectPropertyOwnedObjects: {
            AudioObjectID objectID = (inObjectID == kAudioObjectPlugInObject) ? kSoundGateDeviceObjectID : kSoundGateStreamObjectID;
            *(AudioObjectID*)outData = objectID;
            *outDataSize = sizeof(AudioObjectID);
            return noErr;
        }
        case kAudioObjectPropertyClass: {
            UInt32 value = (inObjectID == kAudioObjectPlugInObject) ? kAudioPlugInClassID : (inObjectID == kSoundGateDeviceObjectID ? kAudioDeviceClassID : kAudioStreamClassID);
            *(UInt32*)outData = value;
            *outDataSize = sizeof(UInt32);
            return noErr;
        }
        case kAudioObjectPropertyBaseClass: {
            UInt32 value = (inObjectID == kSoundGateDeviceObjectID) ? kAudioObjectClassID : kAudioObjectClassID;
            *(UInt32*)outData = value;
            *outDataSize = sizeof(UInt32);
            return noErr;
        }
        case kAudioDevicePropertyDeviceIsAlive:
        case kAudioDevicePropertyDeviceIsRunning: {
            *(UInt32*)outData = 1;
            *outDataSize = sizeof(UInt32);
            return noErr;
        }
        case kAudioDevicePropertyNominalSampleRate: {
            *(Float64*)outData = 48000.0;
            *outDataSize = sizeof(Float64);
            return noErr;
        }
        case kAudioDevicePropertyAvailableNominalSampleRates: {
            AudioValueRange range = {48000.0, 48000.0};
            *(AudioValueRange*)outData = range;
            *outDataSize = sizeof(AudioValueRange);
            return noErr;
        }
        case kAudioDevicePropertyStreamConfiguration: {
            AudioBufferList* list = (AudioBufferList*)outData;
            list->mNumberBuffers = 1;
            list->mBuffers[0].mNumberChannels = 2;
            list->mBuffers[0].mDataByteSize = 0;
            list->mBuffers[0].mData = NULL;
            *outDataSize = sizeof(AudioBufferList);
            return noErr;
        }
        case kAudioDevicePropertyZeroTimeStampPeriod: {
            *(UInt32*)outData = 48000;
            *outDataSize = sizeof(UInt32);
            return noErr;
        }
        case kAudioStreamPropertyVirtualFormat: {
            *(AudioStreamBasicDescription*)outData = SoundGate_Format();
            *outDataSize = sizeof(AudioStreamBasicDescription);
            return noErr;
        }
        case kAudioStreamPropertyAvailableVirtualFormats: {
            AudioStreamRangedDescription description;
            description.mFormat = SoundGate_Format();
            description.mSampleRateRange.mMinimum = 48000.0;
            description.mSampleRateRange.mMaximum = 48000.0;
            *(AudioStreamRangedDescription*)outData = description;
            *outDataSize = sizeof(AudioStreamRangedDescription);
            return noErr;
        }
        default:
            return kAudioHardwareUnknownPropertyError;
    }
}

static OSStatus SoundGate_SetPropertyData(AudioServerPlugInDriverRef inDriver, AudioObjectID inObjectID, pid_t inClientProcessID, const AudioObjectPropertyAddress* inAddress, UInt32 inQualifierDataSize, const void* inQualifierData, UInt32 inDataSize, const void* inData) {
    return kAudioHardwareUnsupportedOperationError;
}

static OSStatus SoundGate_StartIO(AudioServerPlugInDriverRef inDriver, AudioObjectID inDeviceObjectID, UInt32 inClientID) {
    gHostTime = mach_absolute_time();
    return noErr;
}

static OSStatus SoundGate_StopIO(AudioServerPlugInDriverRef inDriver, AudioObjectID inDeviceObjectID, UInt32 inClientID) { return noErr; }

static OSStatus SoundGate_GetZeroTimeStamp(AudioServerPlugInDriverRef inDriver, AudioObjectID inDeviceObjectID, UInt32 inClientID, Float64* outSampleTime, UInt64* outHostTime, UInt64* outSeed) {
    gSampleTime += 48000;
    gHostTime = mach_absolute_time();
    *outSampleTime = (Float64)gSampleTime;
    *outHostTime = gHostTime;
    *outSeed = gSeed;
    return noErr;
}

static OSStatus SoundGate_WillDoIOOperation(AudioServerPlugInDriverRef inDriver, AudioObjectID inDeviceObjectID, UInt32 inClientID, UInt32 inOperationID, Boolean* outWillDo, Boolean* outWillDoInPlace) {
    *outWillDo = (inOperationID == kAudioServerPlugInIOOperationWriteMix);
    *outWillDoInPlace = true;
    return noErr;
}

static OSStatus SoundGate_BeginIOOperation(AudioServerPlugInDriverRef inDriver, AudioObjectID inDeviceObjectID, UInt32 inClientID, UInt32 inOperationID, UInt32 inIOBufferFrameSize, const AudioServerPlugInIOCycleInfo* inIOCycleInfo) { return noErr; }

static OSStatus SoundGate_DoIOOperation(AudioServerPlugInDriverRef inDriver, AudioObjectID inDeviceObjectID, AudioObjectID inStreamObjectID, UInt32 inClientID, UInt32 inOperationID, UInt32 inIOBufferFrameSize, const AudioServerPlugInIOCycleInfo* inIOCycleInfo, void* ioMainBuffer, void* ioSecondaryBuffer) {
    return noErr;
}

static OSStatus SoundGate_EndIOOperation(AudioServerPlugInDriverRef inDriver, AudioObjectID inDeviceObjectID, UInt32 inClientID, UInt32 inOperationID, UInt32 inIOBufferFrameSize, const AudioServerPlugInIOCycleInfo* inIOCycleInfo) { return noErr; }
