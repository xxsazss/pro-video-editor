import 'package:flutter/material.dart';

class InbuiltModelSpec {
  final String feature;
  final String modelName;
  final double sizeMb;

  const InbuiltModelSpec(this.feature, this.modelName, this.sizeMb);
}

const List<InbuiltModelSpec> inbuiltModels = [
  InbuiltModelSpec('Image-to-Motion', 'MediaPipe-FacePose-Lite (TFLite)', 8.0),
  InbuiltModelSpec('Smart Roto', 'MODNet-INT8 (ONNX)', 6.5),
  InbuiltModelSpec('AI Voice & Dub', 'DeepFilterNet2 + Wav2Lip-Q', 38.0),
  InbuiltModelSpec('AI Foley', 'MobileNetV3 + Opus Pack', 20.0),
  InbuiltModelSpec('Outpaint', 'OpticalFlow EdgeFill (C++)', 5.5),
];

void showAiModelsSheet(BuildContext context) {
  final total = inbuiltModels.fold<double>(0.0, (sum, m) => sum + m.sizeMb);
  showModalBottomSheet(
    context: context,
    backgroundColor: const Color(0xFF161820),
    builder: (_) => Padding(
      padding: const EdgeInsets.all(16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text('Inbuilt AI Models (${total.toStringAsFixed(0)} MB)',
                  style: const TextStyle(fontSize: 15, fontWeight: FontWeight.bold)),
              TextButton(
                onPressed: () => Navigator.pop(context),
                child: const Text('Close'),
              ),
            ],
          ),
          const SizedBox(height: 6),
          const Text(
            'Coming soon: no AI models are bundled or downloaded yet. This list is a roadmap, not installed features.',
            style: TextStyle(fontSize: 11, color: Colors.amberAccent),
          ),
          const SizedBox(height: 6),
          ...inbuiltModels.map((m) => Padding(
            padding: const EdgeInsets.symmetric(vertical: 3),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Flexible(child: Text('${m.feature}: ${m.modelName}', style: const TextStyle(fontSize: 12))),
                Text('${m.sizeMb} MB', style: const TextStyle(fontSize: 12, color: Color(0xFF00E5FF))),
              ],
            ),
          )),
        ],
      ),
    ),
  );
}
