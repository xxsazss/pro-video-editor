class MediaClip {
  final String path;
  final double startSec;
  final double durationSec;
  final bool isVertical;
  final bool hasAudio;

  const MediaClip({
    required this.path,
    required this.startSec,
    required this.durationSec,
    required this.isVertical,
    this.hasAudio = true,
  });
}

/// Builds the FFmpeg command for the selected segment.
///
/// [encodingPreset] is `ultrafast` by default: on battery-powered phones the
/// encode speed matters more than the last few percent of bitrate, and the
/// segment rule (<= 5.0s) keeps even a slow preset cheap.
class RenderPipeline {
  static List<String> buildCommand({
    required MediaClip clip,
    required String activeTool,
    required String outputPath,
    String encodingPreset = 'ultrafast',
  }) {
    final String scaleFilter = clip.isVertical
        ? 'scale=1080:1920:force_original_aspect_ratio=decrease,pad=1080:1920:(ow-iw)/2:(oh-ih)/2'
        : 'scale=1920:1080:force_original_aspect_ratio=decrease,pad=1920:1080:(ow-iw)/2:(oh-ih)/2';

    String vf = scaleFilter;
    String af = 'anull';

    switch (activeTool) {
      case 'Outpaint':
        vf = clip.isVertical
            ? 'split[a][b];[a]scale=1080:1920,boxblur=20:1[bg];[b]scale=1080:-2[fg];[bg][fg]overlay=(W-w)/2:(H-h)/2'
            : 'split[a][b];[a]scale=1920:1080,boxblur=20:1[bg];[b]scale=-2:1080[fg];[bg][fg]overlay=(W-w)/2:(H-h)/2';
        break;
      case 'Smart Roto':
        vf = '$scaleFilter,eq=contrast=1.08:saturation=1.12';
        break;
      case 'AI Voice & Dub':
        af = 'highpass=f=80,acompressor=threshold=-18dB:ratio=3';
        break;
      case 'AI Foley':
        af = 'aecho=0.8:0.7:40:0.3';
        break;
      default:
        vf = '$scaleFilter,unsharp=5:5:0.8:5:5:0.0';
    }

    final List<String> cmd = <String>[
      '-y',
      '-ss', clip.startSec.toStringAsFixed(2),
      '-t', clip.durationSec.toStringAsFixed(2),
      '-i', clip.path,
      '-vf', vf,
    ];

    if (clip.hasAudio) {
      if (af != 'anull') cmd..add('-af')..add(af);
      cmd..add('-c:a')..add('aac');
    } else {
      // Silent source: never ask FFmpeg for an audio stream it does not have.
      cmd.add('-an');
    }

    cmd
      ..add('-c:v')..add('libx264')
      ..add('-preset')..add(encodingPreset)
      ..add('-pix_fmt')..add('yuv420p')
      ..add('-movflags')..add('+faststart')
      ..add(outputPath);

    return cmd;
  }
}
