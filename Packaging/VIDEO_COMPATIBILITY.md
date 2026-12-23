# Video compatibility

The native path accepts any file whose real video frames AVFoundation can decode. When native inspection fails, AVAssetExportSession attempts an MP4 playback copy and validates it. It cannot decode formats unavailable to the OS.

Until 0.65.5 the code could start an external decoder (`AetherVideoConverter`), which was never bundled. 0.65.6 removed that path: Aether starts no other program ([ADR 0016](../Docs/decisions/0016-release-0.65.6-security.md)).

Do not advertise universal codec support. Encrypted/DRM, corrupt streams and unsupported codecs fail with a clear message. Existing wallpapers remain active when import/conversion fails.
