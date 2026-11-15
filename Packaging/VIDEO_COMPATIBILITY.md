# Extended video decoder packaging

The native path accepts any file whose real video frames AVFoundation can decode. When native inspection fails, AVAssetExportSession attempts an MP4 playback copy and validates it. It cannot decode formats unavailable to the OS.

The optional fallback executable is Contents/MacOS/AetherVideoConverter. Its command line is FFmpeg-compatible and restricts protocols to local file/pipe, selects the first video track, drops audio/subtitles/data, encodes H.264 with VideoToolbox, and writes a validated MP4. It must be bundled before signing, Apple Silicon-compatible, sandbox compatible, and included in license notices with matching source/build/relink material as required by the selected decoder distribution. The app never searches PATH or downloads executable code.

No extended decoder binary is bundled in this change. Do not advertise universal codec support until the decoder is integrated and the compatibility matrix passes. Encrypted/DRM, corrupt streams and unsupported future codecs can still fail. Existing wallpapers remain active when import/conversion fails.
