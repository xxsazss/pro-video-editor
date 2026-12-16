class MediaClip {
  final String path;
  final double startSec;
  final double durationSec;
  final bool isVertical;

  const MediaClip({
    required this.path,
    required this.startSec,
    required this.durationSec,
    required this.isVertical,
  });
}

class RenderPipeline {
  static List<String> buildCommand({
    required MediaClip clip,
    required String activeTool,
    required String outputPath,
  }) {
    final scaleFilter = clip.isVertical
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

    return [
      '-y',
      '-ss', clip.startSec.toStringAsFixed(2),
      '-t', clip.durationSec.toStringAsFixed(2),
      '-i', clip.path,
      '-vf', vf,
      '-af', af,
      '-c:v', 'libx264',
      '-preset', 'ultrafast',
      '-c:a', 'aac',
      outputPath,
    ];
  }
}
