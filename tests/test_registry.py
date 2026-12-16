import pytest
from ai_models.registry import ON_DEVICE_MODELS, total_model_footprint_mb, validate_inference_job

def test_all_five_lightweight_models_present():
    assert len(ON_DEVICE_MODELS) == 5

def test_total_footprint_under_85mb():
    assert total_model_footprint_mb() <= 85.0

def test_selection_only_inference_guard():
    m = validate_inference_job("Smart Roto", 3.0)
    assert m.model_name == "MODNet-INT8"
    with pytest.raises(ValueError):
        validate_inference_job("Smart Roto", 15.0)
