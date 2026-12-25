from dataclasses import dataclass
from typing import Dict

MODEL_BUDGET_MB = 85.0


@dataclass(frozen=True)
class OnDeviceModel:
    feature: str
    model_name: str
    runtime: str
    size_mb: float


ON_DEVICE_MODELS: Dict[str, OnDeviceModel] = {
    "Image-to-Motion": OnDeviceModel("Image-to-Motion", "MediaPipe-FacePose-Lite", "TFLite", 8.0),
    "Smart Roto": OnDeviceModel("Smart Roto", "MODNet-INT8", "ONNX", 6.5),
    "AI Voice & Dub": OnDeviceModel("AI Voice & Dub", "DeepFilterNet2+Wav2Lip-Q", "ONNX", 38.0),
    "AI Foley": OnDeviceModel("AI Foley", "MobileNetV3-Foley+Opus", "TFLite", 20.0),
    "Outpaint": OnDeviceModel("Outpaint", "OpticalFlow-EdgeFill", "C++/OpenCV", 5.5),
}


def total_model_footprint_mb() -> float:
    return sum(m.size_mb for m in ON_DEVICE_MODELS.values())


def validate_inference_job(feature: str, duration_sec: float) -> OnDeviceModel:
    if feature not in ON_DEVICE_MODELS:
        raise ValueError(f"Unsupported feature: {feature}")
    # NaN compares false against everything, so the range check below would
    # let it through; reject it explicitly.
    if duration_sec != duration_sec or not (0.5 <= duration_sec <= 5.0):
        raise ValueError("On-device AI sirf 0.5s-5.0s selection clip par chalega")
    return ON_DEVICE_MODELS[feature]
